import AudioToolbox
import CoreAudio
import Foundation

@MainActor
final class ProcessTapRouter {
    private var controllers: [AudioProcess.ID: ProcessTapController] = [:]
    var onLevelChanged: ((AudioProcess.ID, Double) -> Void)?

    func apply(process: AudioProcess, device: AudioDevice?, defaultDeviceID: AudioDevice.ID?, volume: Double, isMuted: Bool) {
        guard #available(macOS 14.2, *) else { return }
        guard !process.processObjectIDs.isEmpty else { return }
        guard let targetDeviceUID = device?.id ?? defaultDeviceID else { return }

        if let controller = controllers[process.id] {
            controller.volume = Float(volume)
            controller.isMuted = isMuted
            if controller.targetDeviceUID != targetDeviceUID {
                controller.invalidate()
                controllers[process.id] = nil
            } else {
                return
            }
        }

        let controller = ProcessTapController(
            processID: process.id,
            processObjectIDs: process.processObjectIDs,
            targetDeviceUID: targetDeviceUID
        )
        controller.onLevelChanged = { [weak self] processID, level in
            Task { @MainActor in
                self?.onLevelChanged?(processID, level)
            }
        }
        controller.volume = Float(volume)
        controller.isMuted = isMuted

        do {
            try controller.activate()
            controllers[process.id] = controller
        } catch {
            controller.invalidate()
        }
    }

    func remove(processID: AudioProcess.ID) {
        controllers.removeValue(forKey: processID)?.invalidate()
    }

    func removeAll() {
        for controller in controllers.values {
            controller.invalidate()
        }
        controllers.removeAll()
    }

    func removeMissingProcesses(activeIDs: Set<AudioProcess.ID>) {
        for processID in controllers.keys where !activeIDs.contains(processID) {
            controllers.removeValue(forKey: processID)?.invalidate()
        }
    }
}

private final class ProcessTapController {
    let processID: String
    let processObjectIDs: [AudioObjectID]
    let targetDeviceUID: String

    var volume: Float = 1.0
    var isMuted: Bool = false

    private let queue = DispatchQueue(label: "SoundGate.ProcessTapController", qos: .userInitiated)
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
    private var deviceProcID: AudioDeviceIOProcID?
    private var tapDescription: CATapDescription?
    private var currentVolume: Float = 1.0
    private var smoothedPeak: Float = 0
    var onLevelChanged: ((String, Double) -> Void)?
    private let rampCoefficient: Float = 0.0007

    init(processID: String, processObjectIDs: [AudioObjectID], targetDeviceUID: String) {
        self.processID = processID
        self.processObjectIDs = processObjectIDs
        self.targetDeviceUID = targetDeviceUID
    }

    func activate() throws {
        guard #available(macOS 14.2, *) else { return }
        guard tapID == AudioObjectID(kAudioObjectUnknown) else { return }

        let description = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped
        description.isPrivate = true

        var createdTapID = AudioObjectID(kAudioObjectUnknown)
        var status = AudioHardwareCreateProcessTap(description, &createdTapID)
        guard status == noErr else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        tapDescription = description
        tapID = createdTapID

        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "SoundGate-\(processID)",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: targetDeviceUID,
            kAudioAggregateDeviceClockDeviceKey: targetDeviceUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [
                    kAudioSubDeviceUIDKey: targetDeviceUID,
                    kAudioSubDeviceDriftCompensationKey: false
                ]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: description.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: true
                ]
            ]
        ]

        var createdAggregateID = AudioObjectID(kAudioObjectUnknown)
        status = AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &createdAggregateID)
        guard status == noErr else {
            invalidate()
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        aggregateDeviceID = createdAggregateID

        status = AudioDeviceCreateIOProcIDWithBlock(&deviceProcID, aggregateDeviceID, queue) { [weak self] _, inputData, _, outputData, _ in
            self?.process(inputData, outputData: outputData)
        }
        guard status == noErr else {
            invalidate()
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }

        status = AudioDeviceStart(aggregateDeviceID, deviceProcID)
        guard status == noErr else {
            invalidate()
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    func invalidate() {
        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown), let deviceProcID {
            AudioDeviceStop(aggregateDeviceID, deviceProcID)
            AudioDeviceDestroyIOProcID(aggregateDeviceID, deviceProcID)
        }
        deviceProcID = nil

        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
        }
        aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)

        if #available(macOS 14.2, *), tapID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyProcessTap(tapID)
        }
        tapID = AudioObjectID(kAudioObjectUnknown)
        tapDescription = nil
    }

    private func process(_ inputBufferList: UnsafePointer<AudioBufferList>, outputData: UnsafeMutablePointer<AudioBufferList>) {
        let outputs = UnsafeMutableAudioBufferListPointer(outputData)
        guard !isMuted else {
            for buffer in outputs {
                if let data = buffer.mData {
                    memset(data, 0, Int(buffer.mDataByteSize))
                }
            }
            return
        }

        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inputBufferList))
        guard let input = inputs.first, let output = outputs.first else { return }
        guard let inputData = input.mData, let outputData = output.mData else { return }

        let inputSamples = inputData.assumingMemoryBound(to: Float.self)
        let outputSamples = outputData.assumingMemoryBound(to: Float.self)
        let inputChannels = max(1, Int(input.mNumberChannels))
        let outputChannels = max(1, Int(output.mNumberChannels))
        let inputSampleCount = Int(input.mDataByteSize) / MemoryLayout<Float>.size
        let outputSampleCount = Int(output.mDataByteSize) / MemoryLayout<Float>.size
        let frameCount = min(inputSampleCount / inputChannels, outputSampleCount / outputChannels)
        var peak: Float = 0

        for frame in 0..<frameCount {
            currentVolume += (volume - currentVolume) * rampCoefficient
            let inputBase = frame * inputChannels
            let outputBase = frame * outputChannels
            let copiedChannels = min(inputChannels, outputChannels)

            for channel in 0..<copiedChannels {
                let sample = inputSamples[inputBase + channel] * currentVolume
                outputSamples[outputBase + channel] = sample
                peak = max(peak, abs(sample))
            }

            if copiedChannels < outputChannels {
                for channel in copiedChannels..<outputChannels {
                    outputSamples[outputBase + channel] = 0
                }
            }
        }

        smoothedPeak += 0.3 * (min(peak, 1) - smoothedPeak)
        onLevelChanged?(processID, Double(smoothedPeak))
    }

    deinit {
        invalidate()
    }
}
