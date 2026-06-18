import PilotKit
import SwiftUI

@main
struct PilotApp: App {
    @State private var shortcutsStore = AppShortcutsStore()

    init() {
        ClientIdentityStore.purgeLegacy()
    }

    var body: some Scene {
        MenuBarExtra("Pilot", systemImage: "av.remote") {
            ContentView()
                .environment(shortcutsStore)
        }
        .menuBarExtraStyle(.window)

        Window("Atalhos de apps", id: "shortcuts") {
            AppShortcutsSheet(store: shortcutsStore)
        }
        .windowResizability(.contentSize)
    }
}
