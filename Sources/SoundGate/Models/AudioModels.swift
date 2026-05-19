import Foundation

enum RouteKind: String, CaseIterable, Identifiable, Codable {
    case systemDefault = "System Default"
    case headphones = "Headphones"
    case bluetoothSpeaker = "Bluetooth Speaker"
    case monitor = "Monitor Speakers"
    case virtualBus = "SoundGate Bus"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .systemDefault: "speaker.wave.2"
        case .headphones: "headphones"
        case .bluetoothSpeaker: "hifispeaker.2"
        case .monitor: "display"
        case .virtualBus: "point.3.connected.trianglepath.dotted"
        }
    }
}

enum EQPreset: String, CaseIterable, Identifiable, Codable {
    case flat = "Flat"
    case voiceBoost = "Voice Boost"
    case noiseGate = "Noise Gate"
    case compressor = "Compressor"
    case broadcast = "Broadcast"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .flat: "No processing"
        case .voiceBoost: "Lift speech bands"
        case .noiseGate: "Suppress room noise"
        case .compressor: "Smooth loudness"
        case .broadcast: "Gate, compress, and brighten"
        }
    }
}

struct AudioProcess: Identifiable, Hashable, Codable {
    var id: Int32 { pid }
    let pid: Int32
    var name: String
    var bundleIdentifier: String
    var iconName: String
    var volume: Double
    var isMuted: Bool
    var route: RouteKind
    var eqPreset: EQPreset
    var inputLevel: Double
    var outputLevel: Double
    var isLive: Bool
}

struct AudioDevice: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var route: RouteKind
    var isConnected: Bool
    var latencyMilliseconds: Int
}

struct DriverStatus: Equatable, Codable {
    var isInstalled: Bool
    var isRunning: Bool
    var version: String?
    var message: String

    static let development = DriverStatus(
        isInstalled: false,
        isRunning: false,
        version: nil,
        message: "Virtual driver entitlement and installer are not attached in this development build."
    )
}
