import SwiftUI

struct RoutingMatrixView: View {
    @Bindable var store: MixerStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Routing Matrix", systemImage: "square.grid.3x3")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text(store.driverStatus.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Text("App")
                        .gridColumnAlignment(.leading)
                    ForEach(RouteKind.allCases) { route in
                        Image(systemName: route.systemImage)
                            .help(route.rawValue)
                    }
                }

                ForEach(store.processes) { process in
                    GridRow {
                        Label(process.name, systemImage: process.iconName)
                            .lineLimit(1)
                        ForEach(RouteKind.allCases) { route in
                            Button {
                                store.setRoute(route, for: process.id)
                            } label: {
                                Image(systemName: process.route == route ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(process.route == route ? .blue : .secondary)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .help("Route \(process.name) to \(route.rawValue)")
                        }
                    }
                }
            }
            .padding(16)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
