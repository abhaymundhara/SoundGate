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

extension RouteKind {
    static func inferred(for name: String, uid: String = "") -> RouteKind {
        let token = "\(name) \(uid)".lowercased()
        if token.contains("headphone") || token.contains("airpods") { return .headphones }
        if token.contains("bluetooth") || token.contains("speaker") { return .bluetoothSpeaker }
        if token.contains("display") || token.contains("monitor") || token.contains("hdmi") { return .monitor }
        if token.contains("soundgate") { return .virtualBus }
        return .systemDefault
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
    let id: String
    let pid: Int32
    var processObjectIDs: [UInt32]
    var name: String
    var bundleIdentifier: String
    var iconName: String
    var volume: Double
    var isMuted: Bool
    var routeDeviceID: AudioDevice.ID?
    var eqPreset: EQPreset
    var inputLevel: Double
    var outputLevel: Double
    var isLive: Bool
    var processCount: Int
}

struct AudioDevice: Identifiable, Hashable, Codable {
    let id: String
    var audioObjectID: UInt32
    var name: String
    var route: RouteKind
    var isDefaultOutput: Bool
    var isConnected: Bool
    var latencyMilliseconds: Int

    var systemImage: String { route.systemImage }
}

struct DriverStatus: Equatable, Codable {
    var isInstalled: Bool
    var isRunning: Bool
    var supportsPerAppControl: Bool
    var version: String?
    var message: String

    static let development = DriverStatus(
        isInstalled: false,
        isRunning: false,
        supportsPerAppControl: false,
        version: nil,
        message: "Virtual driver entitlement and installer are not attached in this development build."
    )
}
