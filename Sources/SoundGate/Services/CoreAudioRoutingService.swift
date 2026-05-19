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
        NSWorkspace.shared.runningApplications
            .filter(\.isFinishedLaunching)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            .filter(isLikelyAudioApplication)
            .sorted { lhs, rhs in
                let lhsName = lhs.localizedName ?? lhs.bundleIdentifier ?? ""
                let rhsName = rhs.localizedName ?? rhs.bundleIdentifier ?? ""
                return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
            }
            .map(audioProcess)
    }

    func discoverDevices() -> [AudioDevice] {
        audioDeviceIDs()
            .compactMap(audioDevice)
            .sorted { lhs, rhs in
                if lhs.route == .systemDefault { return true }
                if rhs.route == .systemDefault { return false }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    func driverStatus() -> DriverStatus {
        let installedDriverURL = URL(fileURLWithPath: "/Library/Audio/Plug-Ins/HAL/SoundGate.driver")
        if FileManager.default.fileExists(atPath: installedDriverURL.path) {
            return DriverStatus(
                isInstalled: true,
                isRunning: false,
                version: "0.1.0",
                message: "SoundGate HAL driver is installed. Restart CoreAudio or reboot if it does not appear as an output device yet."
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
                version: nil,
                message: "CoreAudio is reachable. Install the SoundGate virtual driver to enable process-isolated routing."
            )
        }

        return DriverStatus(
            isInstalled: false,
            isRunning: false,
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
        let bundleIdentifier = app.bundleIdentifier ?? "pid.\(app.processIdentifier)"
        let name = app.localizedName ?? bundleIdentifier
        let isCallApp = bundleIdentifier.localizedCaseInsensitiveContains("zoom")
            || bundleIdentifier.localizedCaseInsensitiveContains("teams")
            || bundleIdentifier.localizedCaseInsensitiveContains("webex")
            || bundleIdentifier.localizedCaseInsensitiveContains("facetime")

        return AudioProcess(
            pid: app.processIdentifier,
            name: name,
            bundleIdentifier: bundleIdentifier,
            iconName: iconName(for: bundleIdentifier, appName: name),
            volume: 1.0,
            isMuted: false,
            route: .systemDefault,
            eqPreset: isCallApp ? .voiceBoost : .flat,
            inputLevel: isCallApp ? 0.1 : 0.0,
            outputLevel: app.isActive ? 0.35 : 0.18,
            isLive: true
        )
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

        let token = "\(name) \(uid)".lowercased()
        if token.contains("headphone") || token.contains("airpods") { return .headphones }
        if token.contains("bluetooth") || token.contains("speaker") { return .bluetoothSpeaker }
        if token.contains("display") || token.contains("monitor") || token.contains("hdmi") { return .monitor }
        if token.contains("soundgate") { return .virtualBus }
        return .systemDefault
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
}
