import AudioToolbox
import CoreAudio
import Foundation

final class DeviceVolumeService {
    var onDefaultOutputVolumeChanged: ((Double) -> Void)?

    private var defaultDeviceID: AudioDeviceID?
    private var volumeListener: AudioObjectPropertyListenerBlock?
    private var defaultDeviceListener: AudioObjectPropertyListenerBlock?

    init() {
        defaultDeviceID = Self.defaultOutputDeviceID()
    }

    func start() {
        installDefaultDeviceListener()
        installVolumeListener()
        emitCurrentVolume()
    }

    func stop() {
        removeVolumeListener()
        removeDefaultDeviceListener()
    }

    func readDefaultOutputVolume() -> Double? {
        guard let deviceID = Self.defaultOutputDeviceID() else { return nil }
        return Self.readVolume(for: deviceID)
    }

    func setDefaultOutputVolume(_ volume: Double) {
        guard let deviceID = Self.defaultOutputDeviceID() else { return }
        Self.setVolume(volume, for: deviceID)
    }

    private func emitCurrentVolume() {
        guard let volume = readDefaultOutputVolume() else { return }
        onDefaultOutputVolumeChanged?(volume)
    }

    private func installDefaultDeviceListener() {
        guard defaultDeviceListener == nil else { return }

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.handleDefaultDeviceChanged()
        }
        defaultDeviceListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
    }

    private func removeDefaultDeviceListener() {
        guard let defaultDeviceListener else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, defaultDeviceListener)
        self.defaultDeviceListener = nil
    }

    private func handleDefaultDeviceChanged() {
        removeVolumeListener()
        defaultDeviceID = Self.defaultOutputDeviceID()
        installVolumeListener()
        emitCurrentVolume()
    }

    private func installVolumeListener() {
        guard volumeListener == nil, let defaultDeviceID else { return }

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.emitCurrentVolume()
        }
        volumeListener = block
        AudioObjectAddPropertyListenerBlock(defaultDeviceID, &address, .main, block)
    }

    private func removeVolumeListener() {
        guard let volumeListener, let defaultDeviceID else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(defaultDeviceID, &address, .main, volumeListener)
        self.volumeListener = nil
    }

    private static func defaultOutputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID) == noErr,
              deviceID != kAudioObjectUnknown else {
            return nil
        }
        return deviceID
    }

    private static func readVolume(for deviceID: AudioDeviceID) -> Double? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &volume) == noErr else {
            return nil
        }
        return Double(volume)
    }

    private static func setVolume(_ volume: Double, for deviceID: AudioDeviceID) {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var clamped = Float32(min(max(volume, 0), 1))
        let size = UInt32(MemoryLayout<Float32>.size)
        AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &clamped)
    }

    deinit {
        stop()
    }
}
