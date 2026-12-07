import AppKit
import SwiftUI

@main
// swiftlint:disable:next type_name
struct nxCompileApp: App {
    @State private var manager = BuildManager()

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
            CommandGroup(after: .windowSize) {
                Divider()
                Button("Reset Layout") {
                    NotificationCenter.default.post(name: .resetLayout, object: nil)
                }
            }
        }

        Settings {
            SettingsView(manager: manager)
        }
        .windowResizability(.contentMinSize)
    }
}
