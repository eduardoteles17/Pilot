import PilotKit
import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "av.remote")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Pilot")
                .font(.headline)
            Text("PilotKit \(PilotKit.version)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Discovery + pairing chegando")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(width: 280, height: 200)
    }
}

#Preview {
    ContentView()
}
