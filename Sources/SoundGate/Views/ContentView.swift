import SwiftUI

struct ContentView: View {
    @Bindable var store: MixerStore

    var body: some View {
        NavigationSplitView {
            SidebarView(store: store)
        } detail: {
            DashboardView(store: store)
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    store.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Refresh audio graph")

                Toggle(isOn: $store.isMonitoringEnabled) {
                    Label("Monitor", systemImage: "waveform.path.ecg")
                }
                .toggleStyle(.button)
                .help("Toggle live metering")
            }
        }
    }
}
