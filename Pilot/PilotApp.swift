import PilotKit
import SwiftUI

@main
struct PilotApp: App {
    @State private var shortcutsStore = AppShortcutsStore()
    @State private var pairedStore = PairedTVsStore()

    init() {
        ClientIdentityStore.purgeLegacy()
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environment(shortcutsStore)
                .environment(pairedStore)
        } label: {
            // Custom monochrome glyph the system tints as a template image.
            Image(systemName: "av.remote.fill")
        }
        .menuBarExtraStyle(.window)

        Window("Atalhos de apps", id: "shortcuts") {
            AppShortcutsSheet(store: shortcutsStore)
        }
        .windowResizability(.contentSize)
    }
}
