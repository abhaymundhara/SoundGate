import AppKit
import AudioToolbox
import CoreAudio
import Foundation

protocol AudioRoutingServicing {
    func discoverProcesses() -> [AudioProcess]
    func discoverDevices() -> [AudioDevice]
    func driverStatus() -> DriverStatus
}

struct CoreAudioRoutingService: AudioRoutingServicing {
    func discoverProcesses() -> [AudioProcess] {
        let processes = NSWorkspace.shared.runningApplications
            .filter(\.isFinishedLaunching)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            .filter(isLikelyAudioApplication)
            .map(audioProcess)

        let grouped = Dictionary(grouping: processes, by: \.id)
            .compactMap { _, group -> AudioProcess? in
                guard var primary = group.sorted(by: processSort).first else { return nil }
                primary.processCount = group.count
                primary.outputLevel = min(1, group.map(\.outputLevel).reduce(0, +))
                primary.inputLevel = min(1, group.map(\.inputLevel).reduce(0, +))
                primary.isLive = group.contains(where: \.isLive)
                return primary
            }

        return grouped.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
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
        let installedDriverURL = URL(fileURLWithPath: "/Library/Audio/Plug-Ins/HAL/SoundGate.driver")
        if FileManager.default.fileExists(atPath: installedDriverURL.path) {
            let isLoaded = discoverDevices().contains { device in
                device.id.localizedCaseInsensitiveContains("soundgate")
                    || device.name.localizedCaseInsensitiveContains("SoundGate")
                    || device.route == .virtualBus
            }

            return DriverStatus(
                isInstalled: true,
                isRunning: isLoaded,
                supportsPerAppControl: false,
                version: "0.1.0",
                message: isLoaded
                    ? "SoundGate HAL driver is installed and visible to CoreAudio. Per-app routing backend is not implemented in this driver build yet."
                    : "SoundGate HAL driver is installed. Restart CoreAudio or reboot if it does not appear as an output device yet."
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
                supportsPerAppControl: false,
                version: nil,
                message: "CoreAudio is reachable. Install the SoundGate virtual driver to enable process-isolated routing."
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
    func isLikelyAudioApplication(_ app: NSRunningApplication) -> Bool {
        guard app.activationPolicy == .regular || app.activationPolicy == .accessory else { return false }

        let bundleIdentifier = app.bundleIdentifier?.lowercased() ?? ""
        let appName = app.localizedName?.lowercased() ?? ""
        let knownAudioTokens = [
            "music", "spotify", "zoom", "teams", "slack", "discord", "safari",
            "chrome", "firefox", "arc", "facetime", "quicktime", "vlc", "iina",
            "logic", "garageband", "ableton", "audacity", "obs", "webex"
        ]

        if knownAudioTokens.contains(where: { bundleIdentifier.contains($0) || appName.contains($0) }) {
            return true
        }

        return app.isActive
    }

    func audioProcess(from app: NSRunningApplication) -> AudioProcess {
        let originalBundleIdentifier = app.bundleIdentifier ?? "pid.\(app.processIdentifier)"
        let bundleIdentifier = canonicalBundleIdentifier(originalBundleIdentifier)
        let name = canonicalAppName(app.localizedName ?? originalBundleIdentifier, bundleIdentifier: bundleIdentifier)
        let isCallApp = bundleIdentifier.localizedCaseInsensitiveContains("zoom")
            || bundleIdentifier.localizedCaseInsensitiveContains("teams")
            || bundleIdentifier.localizedCaseInsensitiveContains("webex")
            || bundleIdentifier.localizedCaseInsensitiveContains("facetime")

        return AudioProcess(
            id: bundleIdentifier,
            pid: app.processIdentifier,
            name: name,
            bundleIdentifier: bundleIdentifier,
            iconName: iconName(for: bundleIdentifier, appName: name),
            volume: 1.0,
            isMuted: false,
            routeDeviceID: defaultOutputDeviceUID(),
            eqPreset: isCallApp ? .voiceBoost : .flat,
            inputLevel: isCallApp ? 0.1 : 0.0,
            outputLevel: app.isActive ? 0.35 : 0.18,
            isLive: true,
            processCount: 1
        )
    }

    func processSort(_ lhs: AudioProcess, _ rhs: AudioProcess) -> Bool {
        if lhs.name.localizedCaseInsensitiveContains("helper") { return false }
        if rhs.name.localizedCaseInsensitiveContains("helper") { return true }
        return lhs.pid < rhs.pid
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

    func audioDevice(from deviceID: AudioObjectID) -> AudioDevice? {
        guard hasOutputStreams(deviceID) else { return nil }

        let name = stringProperty(kAudioObjectPropertyName, for: deviceID) ?? "Output \(deviceID)"
        let uid = stringProperty(kAudioDevicePropertyDeviceUID, for: deviceID) ?? "\(deviceID)"
        return AudioDevice(
            id: uid,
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

    func stringProperty(_ selector: AudioObjectPropertySelector, for deviceID: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: CFString = "" as CFString
        var dataSize = UInt32(MemoryLayout<CFString>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, pointer)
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
