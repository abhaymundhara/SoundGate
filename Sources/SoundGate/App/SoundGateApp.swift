import AppKit
import SwiftUI

@main
struct SoundGateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = MixerStore()

    var body: some Scene {
        WindowGroup("SoundGate", id: "main") {
            ContentView(store: store)
                .frame(minWidth: 1180, minHeight: 720)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Refresh Audio Graph") {
                    store.refresh()
                }
                .keyboardShortcut("r", modifiers: [.command])

                Button("Mute Selected App") {
                    store.toggleSelectedMute()
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView(store: store)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
