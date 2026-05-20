import SwiftUI

struct DashboardView: View {
    @Bindable var store: MixerStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HeaderView(store: store)

                if !store.driverStatus.isInstalled {
                    DriverInstallView(status: store.driverStatus)
                }

                if let process = store.selectedProcess {
                    ProcessDetailView(store: store, process: process)
                } else {
                    ContentUnavailableView("No Application Selected", systemImage: "speaker.slash")
                }

                RoutingMatrixView(store: store)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.background)
    }
}

private struct HeaderView: View {
    @Bindable var store: MixerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mix Board")
                        .font(.largeTitle.weight(.semibold))
                    Text("Per-application levels, routes, and call processing")
                        .foregroundStyle(.secondary)
                }

                Spacer()

                StatusPill(status: store.driverStatus)
            }

            HStack(spacing: 12) {
                MetricTile(title: "Live Apps", value: "\(store.liveProcessCount)", icon: "app.connected.to.app.below.fill")
                MetricTile(title: "Active Routes", value: "\(store.activeRouteCount)", icon: "point.3.connected.trianglepath.dotted")
                MetricTile(title: "Master", value: store.masterVolume.percentString, icon: "speaker.wave.3.fill")
            }
        }
    }
}

private struct StatusPill: View {
    let status: DriverStatus

    var body: some View {
        Label(status.isRunning ? "Driver Online" : (status.isInstalled ? "Driver Installed" : "Driver Pending"), systemImage: status.isRunning ? "checkmark.seal.fill" : (status.isInstalled ? "externaldrive.fill" : "exclamationmark.triangle.fill"))
            .font(.callout.weight(.medium))
            .foregroundStyle(status.isRunning || status.isInstalled ? .green : .orange)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .help(status.message)
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 28, height: 28)
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}
