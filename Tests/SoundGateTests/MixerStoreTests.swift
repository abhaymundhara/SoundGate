import XCTest
@testable import SoundGate

@MainActor
final class MixerStoreTests: XCTestCase {
    func testVolumeIsClampedAndUnmutesProcess() {
        let store = MixerStore(routingService: StubRoutingService())

        store.toggleMute(for: "one")
        store.setVolume(for: "one", volume: 1.4)

        XCTAssertEqual(store.processes[0].volume, 1.0)
        XCTAssertFalse(store.processes[0].isMuted)
    }

    func testRouteChangesOnlyTargetProcess() {
        let store = MixerStore(routingService: StubRoutingService())

        store.setRoute("headphones", for: "two")

        XCTAssertEqual(store.processes[0].routeDeviceID, "default")
        XCTAssertEqual(store.processes[1].routeDeviceID, "headphones")
    }

    func testRefreshPreservesValidSelection() {
        let store = MixerStore(routingService: StubRoutingService())
        store.selectedProcessID = "two"

        store.refresh()

        XCTAssertEqual(store.selectedProcessID, "two")
    }
}

private struct StubRoutingService: AudioRoutingServicing {
    func discoverProcesses() -> [AudioProcess] {
        [
            AudioProcess(id: "one", pid: 1, processObjectIDs: [], name: "One", bundleIdentifier: "one", iconName: "speaker", volume: 0.5, isMuted: false, routeDeviceID: "default", eqPreset: .flat, inputLevel: 0, outputLevel: 0.2, isLive: true, processCount: 1),
            AudioProcess(id: "two", pid: 2, processObjectIDs: [], name: "Two", bundleIdentifier: "two", iconName: "speaker", volume: 0.5, isMuted: false, routeDeviceID: "default", eqPreset: .flat, inputLevel: 0, outputLevel: 0.2, isLive: true, processCount: 1)
        ]
    }

    func discoverDevices() -> [AudioDevice] {
        [
            AudioDevice(id: "default", audioObjectID: 1, name: "Default", route: .systemDefault, isDefaultOutput: true, isConnected: true, latencyMilliseconds: 10),
            AudioDevice(id: "headphones", audioObjectID: 2, name: "Headphones", route: .headphones, isDefaultOutput: false, isConnected: true, latencyMilliseconds: 10)
        ]
    }

    func driverStatus() -> DriverStatus {
        .development
    }
}
