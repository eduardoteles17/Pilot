import SwiftUI

/// Small Pilot mark used in the header — keeps it consistent with the rest
/// of the system (uses SF Symbols + the accent colour) instead of inventing
/// a bespoke glyph that fights macOS's design language.
struct PilotLogo: View {
    var foreground: Color = .accentColor
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: "av.remote.fill")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(
                LinearGradient(
                    colors: [foreground, foreground.opacity(0.7)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: size + 2, height: size + 2)
    }
}

#Preview {
    HStack(spacing: 24) {
        PilotLogo(foreground: .accentColor, size: 14)
        PilotLogo(foreground: .accentColor, size: 18)
        PilotLogo(foreground: .accentColor, size: 28)
    }
    .padding()
}
