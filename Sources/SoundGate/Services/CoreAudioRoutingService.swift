import AppKit
import AudioToolbox
import CoreAudio
import Darwin
import Foundation

protocol AudioRoutingServicing {
    func discoverProcesses() -> [AudioProcess]
    func discoverDevices() -> [AudioDevice]
    func driverStatus() -> DriverStatus
}

struct CoreAudioRoutingService: AudioRoutingServicing {
    func discoverProcesses() -> [AudioProcess] {
        let runningApps = NSWorkspace.shared.runningApplications
        let runningAppsByPID = Dictionary(
            runningApps.map { ($0.processIdentifier, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        let myPID = ProcessInfo.processInfo.processIdentifier

        var processesByID: [String: AudioProcess] = [:]
        for objectID in audioProcessObjectIDs() {
            guard let pid = processPID(for: objectID), pid != myPID else { continue }
            guard processIsRunning(objectID) else { continue }

            let directApp = runningAppsByPID[pid]
            let resolvedApp = directApp?.bundleURL?.pathExtension == "app" ? directApp : responsibleApp(for: pid, runningAppsByPID: runningAppsByPID)
            let appPID = resolvedApp?.processIdentifier ?? pid
            let rawBundleID = resolvedApp?.bundleIdentifier ?? processBundleID(for: objectID) ?? "pid.\(appPID)"
            let bundleID = canonicalBundleIdentifier(rawBundleID)
            let name = canonicalAppName(resolvedApp?.localizedName ?? rawBundleID.components(separatedBy: ".").last ?? rawBundleID, bundleIdentifier: bundleID)
            guard isLikelyAudioProcess(bundleIdentifier: bundleID, appName: name) else { continue }

            if var existing = processesByID[bundleID] {
                if !existing.processObjectIDs.contains(objectID) {
                    existing.processObjectIDs.append(objectID)
                    existing.processObjectIDs.sort()
                }
                existing.processCount += 1
                existing.outputLevel = min(1, existing.outputLevel + 0.18)
                processesByID[bundleID] = existing
            } else {
                let isCallApp = isCallApp(bundleID)
                processesByID[bundleID] = AudioProcess(
                    id: bundleID,
                    pid: appPID,
                    processObjectIDs: [objectID],
                    name: name,
                    bundleIdentifier: bundleID,
                    iconName: iconName(for: bundleID, appName: name),
                    volume: 1.0,
                    isMuted: false,
                    routeDeviceID: defaultOutputDeviceUID(),
                    eqPreset: isCallApp ? .voiceBoost : .flat,
                    inputLevel: isCallApp ? 0.1 : 0.0,
                    outputLevel: 0.18,
                    isLive: true,
                    processCount: 1
                )
            }
        }

        return processesByID.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func discoverDevices() -> [AudioDevice] {
        audioDeviceIDs()
            .compactMap(audioDevice)
            .sorted { lhs, rhs in
                if lhs.isDefaultOutput { return true }
                if rhs.isDefaultOutput { return false }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    func driverStatus() -> DriverStatus {
        let processTapsAvailable = {
            guard #available(macOS 14.2, *) else { return false }
            return !audioProcessObjectIDs().isEmpty
        }()
        let installedDriverURL = URL(fileURLWithPath: "/Library/Audio/Plug-Ins/HAL/SoundGate.driver")
        let isInstalled = FileManager.default.fileExists(atPath: installedDriverURL.path)
        let isLoaded = discoverDevices().contains { device in
            device.id.localizedCaseInsensitiveContains("soundgate")
                || device.name.localizedCaseInsensitiveContains("SoundGate")
                || device.route == .virtualBus
        }

        if isInstalled {
            return DriverStatus(
                isInstalled: true,
                isRunning: isLoaded,
                supportsPerAppControl: processTapsAvailable,
                version: "0.1.0",
                message: processTapsAvailable
                    ? "CoreAudio process taps are available for per-app volume and routing."
                    : "SoundGate HAL driver is installed, but CoreAudio is not exposing app audio processes yet."
            )
        }

        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize
        )

        if status == noErr {
            return DriverStatus(
                isInstalled: false,
                isRunning: false,
                supportsPerAppControl: processTapsAvailable,
                version: nil,
                message: processTapsAvailable
                    ? "CoreAudio process taps are available for per-app volume and routing."
                    : "CoreAudio is reachable, but no app audio processes are exposed yet."
            )
        }

        return DriverStatus(
            isInstalled: false,
            isRunning: false,
            supportsPerAppControl: false,
            version: nil,
            message: "CoreAudio device discovery failed with OSStatus \(status)."
        )
    }
}

private extension CoreAudioRoutingService {
    func isLikelyAudioProcess(bundleIdentifier: String, appName: String) -> Bool {
        let bundleIdentifier = bundleIdentifier.lowercased()
        let appName = appName.lowercased()
        let knownAudioTokens = [
            "music", "spotify", "zoom", "teams", "slack", "discord", "safari",
            "chrome", "firefox", "arc", "facetime", "quicktime", "vlc", "iina",
            "logic", "garageband", "ableton", "audacity", "obs", "webex"
        ]
        return knownAudioTokens.contains(where: { bundleIdentifier.contains($0) || appName.contains($0) })
    }

    func isCallApp(_ bundleIdentifier: String) -> Bool {
        bundleIdentifier.localizedCaseInsensitiveContains("zoom")
            || bundleIdentifier.localizedCaseInsensitiveContains("teams")
            || bundleIdentifier.localizedCaseInsensitiveContains("webex")
            || bundleIdentifier.localizedCaseInsensitiveContains("facetime")
    }

    func canonicalBundleIdentifier(_ bundleIdentifier: String) -> String {
        let lowercased = bundleIdentifier.lowercased()
        if lowercased.hasPrefix("com.google.chrome") { return "com.google.Chrome" }
        if lowercased.hasPrefix("com.microsoft.edgemac") { return "com.microsoft.edgemac" }
        if lowercased.hasPrefix("company.thebrowser.browser") { return "company.thebrowser.Browser" }
        return bundleIdentifier
            .replacingOccurrences(of: ".helper", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ".Helper", with: "")
    }

    func canonicalAppName(_ appName: String, bundleIdentifier: String) -> String {
        let lowercased = "\(appName) \(bundleIdentifier)".lowercased()
        if lowercased.contains("chrome") { return "Google Chrome" }
        if lowercased.contains("edge") { return "Microsoft Edge" }
        if lowercased.contains("arc") { return "Arc" }
        return appName
            .replacingOccurrences(of: " Helper", with: "")
            .replacingOccurrences(of: " Helper (Renderer)", with: "")
    }

    func iconName(for bundleIdentifier: String, appName: String) -> String {
        let token = "\(bundleIdentifier) \(appName)".lowercased()
        if token.contains("safari") { return "safari" }
        if token.contains("terminal") { return "terminal" }
        if token.contains("zoom") || token.contains("facetime") || token.contains("teams") { return "video" }
        if token.contains("spotify") || token.contains("music") { return "music.note" }
        if token.contains("slack") || token.contains("discord") { return "bubble.left.and.bubble.right" }
        if token.contains("chrome") || token.contains("firefox") || token.contains("arc") { return "globe" }
        return "app"
    }

    func audioDeviceIDs() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var devices = Array(repeating: AudioObjectID(0), count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &devices) == noErr else {
            return []
        }
        return devices
    }

    func audioProcessObjectIDs() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var objectIDs = Array(repeating: AudioObjectID(0), count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &objectIDs) == noErr else {
            return []
        }
        return objectIDs
    }

    func processPID(for objectID: AudioObjectID) -> pid_t? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pid: pid_t = 0
        var dataSize = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, &pid) == noErr else {
            return nil
        }
        return pid
    }

    func processBundleID(for objectID: AudioObjectID) -> String? {
        stringProperty(kAudioProcessPropertyBundleID, for: objectID)
    }

    func processIsRunning(_ objectID: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunning,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var isRunning: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, &isRunning) == noErr else {
            return false
        }
        return isRunning != 0
    }

    func responsibleApp(for pid: pid_t, runningAppsByPID: [pid_t: NSRunningApplication]) -> NSRunningApplication? {
        var currentPID = pid
        var visited = Set<pid_t>()

        while currentPID > 1 && !visited.contains(currentPID) {
            visited.insert(currentPID)
            if let app = runningAppsByPID[currentPID], app.bundleURL?.pathExtension == "app" {
                return app
            }

            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.size
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, currentPID]
            guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { break }
            let parentPID = info.kp_eproc.e_ppid
            if parentPID == currentPID { break }
            currentPID = parentPID
        }

        return nil
    }

    func audioDevice(from deviceID: AudioObjectID) -> AudioDevice? {
        guard hasOutputStreams(deviceID) else { return nil }

        let name = stringProperty(kAudioObjectPropertyName, for: deviceID) ?? "Output \(deviceID)"
        let uid = stringProperty(kAudioDevicePropertyDeviceUID, for: deviceID) ?? "\(deviceID)"
        return AudioDevice(
            id: uid,
            audioObjectID: deviceID,
            name: name,
            route: routeKind(for: name, uid: uid, deviceID: deviceID),
            isDefaultOutput: deviceID == defaultOutputDeviceID(),
            isConnected: true,
            latencyMilliseconds: latencyMilliseconds(for: deviceID)
        )
    }

    func hasOutputStreams(_ deviceID: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr else {
            return false
        }
        return dataSize >= MemoryLayout<AudioStreamID>.size
    }

    func stringProperty(_ selector: AudioObjectPropertySelector, for objectID: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: CFString = "" as CFString
        var dataSize = UInt32(MemoryLayout<CFString>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, pointer)
        }
        guard status == noErr else { return nil }
        return value as String
    }

    func latencyMilliseconds(for deviceID: AudioObjectID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyLatency,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var latencyFrames: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, &latencyFrames) == noErr else {
            return 0
        }
        return Int(latencyFrames / 48)
    }

    func routeKind(for name: String, uid: String, deviceID: AudioObjectID) -> RouteKind {
        if deviceID == defaultOutputDeviceID() {
            return .systemDefault
        }
        return .inferred(for: name, uid: uid)
    }

    func defaultOutputDeviceID() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioObjectID(0)
        var dataSize = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceID) == noErr else {
            return nil
        }
        return deviceID
    }

    func defaultOutputDeviceUID() -> String? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }
        return stringProperty(kAudioDevicePropertyDeviceUID, for: deviceID) ?? "\(deviceID)"
    }
}
