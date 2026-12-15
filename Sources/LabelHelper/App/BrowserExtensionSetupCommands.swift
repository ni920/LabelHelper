import SwiftUI

struct BrowserExtensionSetupCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    let appStore: AppStore

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Einstellungen …") {
                openWindow(id: "main")
                appStore.openSettings()
            }
            .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(after: .help) {
            Button("Browser-Erweiterung einrichten …") {
                openWindow(id: "main")
                appStore.openSettings(.setup)
            }
        }
    }
}
