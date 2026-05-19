import XCTest
@testable import SoundGate

final class MixerStoreTests: XCTestCase {
    func testVolumeIsClampedAndUnmutesProcess() {
        let store = MixerStore(routingService: StubRoutingService())

        store.toggleMute(for: 1)
        store.setVolume(for: 1, volume: 1.4)

        XCTAssertEqual(store.processes[0].volume, 1.0)
        XCTAssertFalse(store.processes[0].isMuted)
    }

    func testRouteChangesOnlyTargetProcess() {
        let store = MixerStore(routingService: StubRoutingService())

        store.setRoute(.headphones, for: 2)

        XCTAssertEqual(store.processes[0].route, .systemDefault)
        XCTAssertEqual(store.processes[1].route, .headphones)
    }

    func testRefreshPreservesValidSelection() {
        let store = MixerStore(routingService: StubRoutingService())
        store.selectedProcessID = 2

        store.refresh()

        XCTAssertEqual(store.selectedProcessID, 2)
    }
}

private struct StubRoutingService: AudioRoutingServicing {
    func discoverProcesses() -> [AudioProcess] {
        [
            AudioProcess(pid: 1, name: "One", bundleIdentifier: "one", iconName: "speaker", volume: 0.5, isMuted: false, route: .systemDefault, eqPreset: .flat, inputLevel: 0, outputLevel: 0.2, isLive: true),
            AudioProcess(pid: 2, name: "Two", bundleIdentifier: "two", iconName: "speaker", volume: 0.5, isMuted: false, route: .monitor, eqPreset: .flat, inputLevel: 0, outputLevel: 0.2, isLive: true)
        ]
    }

    func discoverDevices() -> [AudioDevice] {
        [
            AudioDevice(id: "default", name: "Default", route: .systemDefault, isConnected: true, latencyMilliseconds: 10)
        ]
    }

    func driverStatus() -> DriverStatus {
        .development
    }
}
