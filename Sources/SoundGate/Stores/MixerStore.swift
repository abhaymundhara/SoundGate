import Foundation
import Observation

@Observable
final class MixerStore {
    var processes: [AudioProcess]
    var devices: [AudioDevice]
    var selectedProcessID: AudioProcess.ID?
    var masterVolume: Double
    var driverStatus: DriverStatus
    var isMonitoringEnabled: Bool

    private let routingService: AudioRoutingServicing

    init(routingService: AudioRoutingServicing = CoreAudioRoutingService()) {
        let discoveredProcesses = routingService.discoverProcesses()
        self.routingService = routingService
        self.processes = discoveredProcesses
        self.devices = routingService.discoverDevices()
        self.selectedProcessID = discoveredProcesses.first?.id
        self.masterVolume = 0.86
        self.driverStatus = routingService.driverStatus()
        self.isMonitoringEnabled = true
    }

    var selectedProcess: AudioProcess? {
        get {
            guard let selectedProcessID else { return nil }
            return processes.first { $0.id == selectedProcessID }
        }
        set {
            guard let newValue, let index = processes.firstIndex(where: { $0.id == newValue.id }) else { return }
            processes[index] = newValue
        }
    }

    var activeRouteCount: Int {
        Set(processes.filter { !$0.isMuted }.compactMap(\.routeDeviceID)).count
    }

    var liveProcessCount: Int {
        processes.filter(\.isLive).count
    }

    func refresh() {
        let currentSelection = selectedProcessID
        processes = mergingUserState(into: routingService.discoverProcesses())
        devices = routingService.discoverDevices()
        driverStatus = routingService.driverStatus()
        selectedProcessID = processes.contains(where: { $0.id == currentSelection }) ? currentSelection : processes.first?.id
    }

    func setVolume(for processID: AudioProcess.ID, volume: Double) {
        update(processID) { process in
            process.volume = min(max(volume, 0), 1)
            if process.volume > 0 {
                process.isMuted = false
            }
        }
    }

    func toggleMute(for processID: AudioProcess.ID) {
        update(processID) { process in
            process.isMuted.toggle()
        }
    }

    func toggleSelectedMute() {
        guard let selectedProcessID else { return }
        toggleMute(for: selectedProcessID)
    }

    var canControlProcessAudio: Bool {
        driverStatus.isInstalled || driverStatus.isRunning
    }

    func deviceName(for deviceID: AudioDevice.ID?) -> String {
        guard let deviceID else { return "Default Output" }
        return devices.first(where: { $0.id == deviceID })?.name ?? "Unavailable Output"
    }

    func deviceIcon(for deviceID: AudioDevice.ID?) -> String {
        guard let deviceID else { return RouteKind.systemDefault.systemImage }
        return devices.first(where: { $0.id == deviceID })?.systemImage ?? RouteKind.systemDefault.systemImage
    }

    func setRoute(_ deviceID: AudioDevice.ID?, for processID: AudioProcess.ID) {
        update(processID) { process in
            process.routeDeviceID = deviceID
        }
    }

    func setEQPreset(_ preset: EQPreset, for processID: AudioProcess.ID) {
        update(processID) { process in
            process.eqPreset = preset
        }
    }

    private func update(_ processID: AudioProcess.ID, mutate: (inout AudioProcess) -> Void) {
        guard let index = processes.firstIndex(where: { $0.id == processID }) else { return }
        mutate(&processes[index])
    }

    private func mergingUserState(into discoveredProcesses: [AudioProcess]) -> [AudioProcess] {
        discoveredProcesses.map { discoveredProcess in
            guard let existingProcess = processes.first(where: { $0.id == discoveredProcess.id }) else {
                return discoveredProcess
            }

            var mergedProcess = discoveredProcess
            mergedProcess.volume = existingProcess.volume
            mergedProcess.isMuted = existingProcess.isMuted
            mergedProcess.routeDeviceID = existingProcess.routeDeviceID
            mergedProcess.eqPreset = existingProcess.eqPreset
            return mergedProcess
        }
    }
}
