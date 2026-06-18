import SwiftUI

@main
struct PilotApp: App {
    var body: some Scene {
        MenuBarExtra("Pilot", systemImage: "av.remote") {
            ContentView()
        }
        .menuBarExtraStyle(.window)
    }
}
