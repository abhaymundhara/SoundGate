import SwiftUI

struct SettingsView: View {
    @Bindable var store: MixerStore

    var body: some View {
        Form {
            Section("Driver") {
                LabeledContent("Status", value: store.driverStatus.isRunning ? "Running" : "Not Installed")
                Text(store.driverStatus.message)
                    .foregroundStyle(.secondary)
                if !store.driverStatus.isInstalled {
                    DriverInstallView(status: store.driverStatus)
                }
            }

            Section("Monitoring") {
                Toggle("Enable live meters", isOn: $store.isMonitoringEnabled)
                Slider(value: Binding(
                    get: { store.masterVolume },
                    set: { store.setMasterVolume($0) }
                ), in: 0...1) {
                    Text("Master volume")
                } minimumValueLabel: {
                    Image(systemName: "speaker")
                } maximumValueLabel: {
                    Image(systemName: "speaker.wave.3")
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(width: 520)
    }
}
