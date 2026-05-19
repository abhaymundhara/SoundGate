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
        [
            AudioProcess(pid: 421, name: "Safari", bundleIdentifier: "com.apple.Safari", iconName: "safari", volume: 0.64, isMuted: false, route: .systemDefault, eqPreset: .flat, inputLevel: 0.0, outputLevel: 0.42, isLive: true),
            AudioProcess(pid: 612, name: "Slack", bundleIdentifier: "com.tinyspeck.slackmacgap", iconName: "bubble.left.and.bubble.right", volume: 0.0, isMuted: true, route: .systemDefault, eqPreset: .noiseGate, inputLevel: 0.0, outputLevel: 0.08, isLive: true),
            AudioProcess(pid: 774, name: "Spotify", bundleIdentifier: "com.spotify.client", iconName: "music.note", volume: 0.80, isMuted: false, route: .bluetoothSpeaker, eqPreset: .compressor, inputLevel: 0.0, outputLevel: 0.73, isLive: true),
            AudioProcess(pid: 809, name: "Zoom", bundleIdentifier: "us.zoom.xos", iconName: "video", volume: 1.0, isMuted: false, route: .headphones, eqPreset: .voiceBoost, inputLevel: 0.55, outputLevel: 0.61, isLive: true),
            AudioProcess(pid: 931, name: "Terminal", bundleIdentifier: "com.apple.Terminal", iconName: "terminal", volume: 0.48, isMuted: false, route: .monitor, eqPreset: .flat, inputLevel: 0.0, outputLevel: 0.22, isLive: false)
        ]
    }

    func discoverDevices() -> [AudioDevice] {
        [
            AudioDevice(id: "default", name: "Mac Studio Speakers", route: .systemDefault, isConnected: true, latencyMilliseconds: 12),
            AudioDevice(id: "headphones", name: "WH-1000XM5", route: .headphones, isConnected: true, latencyMilliseconds: 44),
            AudioDevice(id: "speaker", name: "Living Room Bluetooth", route: .bluetoothSpeaker, isConnected: true, latencyMilliseconds: 82),
            AudioDevice(id: "monitor", name: "Studio Display", route: .monitor, isConnected: true, latencyMilliseconds: 18),
            AudioDevice(id: "bus", name: "SoundGate Virtual Bus", route: .virtualBus, isConnected: false, latencyMilliseconds: 5)
        ]
    }

    func driverStatus() -> DriverStatus {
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
