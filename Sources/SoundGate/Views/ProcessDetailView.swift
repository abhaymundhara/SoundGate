import SwiftUI

struct ProcessDetailView: View {
    @Bindable var store: MixerStore
    let process: AudioProcess

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: process.iconName)
                    .font(.largeTitle)
                    .frame(width: 54, height: 54)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 3) {
                    Text(process.name)
                        .font(.title2.weight(.semibold))
                    Text(process.processCount > 1 ? "\(process.bundleIdentifier) · \(process.processCount) processes" : "\(process.bundleIdentifier) · PID \(process.pid)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    store.toggleMute(for: process.id)
                } label: {
                    Label(process.isMuted ? "Unmute" : "Mute", systemImage: process.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                }
                .buttonStyle(.borderedProminent)
            }

            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 16) {
                GridRow {
                    ControlPanel(title: "Volume", icon: "slider.horizontal.3") {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(process.volume.percentString)
                                    .font(.system(.title, design: .rounded).weight(.semibold))
                                    .monospacedDigit()
                                Spacer()
                                LevelMeter(level: process.outputLevel, isActive: store.isMonitoringEnabled && !process.isMuted)
                                    .frame(width: 180)
                            }

                            Slider(
                                value: Binding(
                                    get: { process.volume },
                                    set: { store.setVolume(for: process.id, volume: $0) }
                                ),
                                in: 0...1
                            )
                            .disabled(!store.canControlProcessAudio)

                            if !store.canControlProcessAudio {
                                Label("This driver build exposes a virtual output device, but does not yet apply per-app volume.", systemImage: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    ControlPanel(title: "Route", icon: store.deviceIcon(for: process.routeDeviceID)) {
                        Picker("Route", selection: Binding(
                            get: { process.routeDeviceID },
                            set: { store.setRoute($0, for: process.id) }
                        )) {
                            ForEach(store.devices) { device in
                                Label(device.name, systemImage: device.systemImage)
                                    .tag(Optional(device.id))
                            }
                        }
                        .labelsHidden()
                        .disabled(!store.canControlProcessAudio)

                        Text(store.canControlProcessAudio ? "Selected route: \(store.deviceName(for: process.routeDeviceID))" : "This driver build cannot apply per-app route changes yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                GridRow {
                    ControlPanel(title: "Call Processing", icon: "waveform.badge.mic") {
                        Picker("Preset", selection: Binding(
                            get: { process.eqPreset },
                            set: { store.setEQPreset($0, for: process.id) }
                        )) {
                            ForEach(EQPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(process.eqPreset.description)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    ControlPanel(title: "Audio Activity", icon: process.inputLevel > 0 ? "mic.fill" : "waveform") {
                        VStack(alignment: .leading, spacing: 12) {
                            LevelMeter(level: max(process.inputLevel, process.outputLevel), isActive: store.isMonitoringEnabled && !process.isMuted)
                                .frame(height: 16)

                            Text(activityDescription)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
    }

    private var activityDescription: String {
        if process.inputLevel > 0 {
            return "Input and output activity detected"
        }

        if process.outputLevel > 0 {
            return "Output stream detected"
        }

        return "No audio activity detected"
    }
}

private struct ControlPanel<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon)
                .font(.headline)
            content
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .background(.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
    }
}
