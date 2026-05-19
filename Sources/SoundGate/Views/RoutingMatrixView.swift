import SwiftUI

struct RoutingMatrixView: View {
    @Bindable var store: MixerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Routing Matrix", systemImage: "square.grid.3x3")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text(store.canControlProcessAudio ? store.driverStatus.message : "Per-app route changes require the next driver backend build.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Text("App")
                        .gridColumnAlignment(.leading)
                    ForEach(store.devices) { device in
                        Image(systemName: device.systemImage)
                            .help(device.name)
                    }
                }

                ForEach(store.processes) { process in
                    GridRow {
                        Label(process.name, systemImage: process.iconName)
                            .lineLimit(1)
                        ForEach(store.devices) { device in
                            Button {
                                store.setRoute(device.id, for: process.id)
                            } label: {
                                Image(systemName: process.routeDeviceID == device.id ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(process.routeDeviceID == device.id ? .blue : .secondary)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .disabled(!store.canControlProcessAudio)
                            .help("Route \(process.name) to \(device.name)")
                        }
                    }
                }
            }
            .padding(16)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
