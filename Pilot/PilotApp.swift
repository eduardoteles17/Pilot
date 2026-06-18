import PilotKit
import SwiftUI

@main
struct PilotApp: App {
    init() {
        ClientIdentityStore.purgeLegacy()
    }

    var body: some Scene {
        MenuBarExtra("Pilot", systemImage: "av.remote") {
            ContentView()
        }
        .menuBarExtraStyle(.window)
    }
}
