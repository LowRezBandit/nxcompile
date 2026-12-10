import AppKit
import SwiftUI

@main
// swiftlint:disable:next type_name
struct nxCompileApp: App {
    @State private var manager = BuildManager()
    @Environment(\.openWindow) private var openWindow

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("nxCompile") {
            ContentView(manager: manager)
        }
        .defaultSize(width: 1220, height: 760)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    openWindow(id: "settings")
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .windowSize) {
                Divider()
                Button("Reset Layout") {
                    NotificationCenter.default.post(name: .resetLayout, object: nil)
                }
            }
        }

        Window("nxCompile Settings", id: "settings") {
            SettingsView(manager: manager)
        }
        .defaultSize(width: 660, height: 880)
        .windowResizability(.contentMinSize)
    }
}
