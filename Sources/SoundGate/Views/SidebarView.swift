import SwiftUI

struct SidebarView: View {
    @Bindable var store: MixerStore

    var body: some View {
        List(selection: $store.selectedProcessID) {
            Section("Applications") {
                ForEach(store.processes) { process in
                    HStack(spacing: 10) {
                        Image(systemName: process.iconName)
                            .foregroundStyle(process.isMuted ? .tertiary : .secondary)
                            .frame(width: 18)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(process.name)
                                .lineLimit(1)
                            Text(store.deviceName(for: process.routeDeviceID))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if process.isMuted {
                            Image(systemName: "speaker.slash.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tag(process.id)
                    .contextMenu {
                        Button(process.isMuted ? "Unmute" : "Mute") {
                            store.toggleMute(for: process.id)
                        }
                    }
                }
            }

            Section("Devices") {
                ForEach(store.devices) { device in
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .lineLimit(1)
                            Text("\(device.latencyMilliseconds) ms")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: device.systemImage)
                            .foregroundStyle(device.isConnected ? .secondary : .tertiary)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("SoundGate")
    }
}
