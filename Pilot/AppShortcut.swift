import AppKit
import Foundation
import SwiftUI

struct AppShortcut: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var link: String
    /// Hex string like "#FF0000" used as the chip background tint.
    var colorHex: String
    /// SF Symbol name. Empty string falls back to text initials.
    var symbol: String

    init(
        id: UUID = UUID(),
        name: String,
        link: String,
        colorHex: String,
        symbol: String = ""
    ) {
        self.id = id
        self.name = name
        self.link = link
        self.colorHex = colorHex
        self.symbol = symbol
    }

    enum CodingKeys: String, CodingKey {
        case id, name, link, colorHex, symbol
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        link = try c.decode(String.self, forKey: .link)
        colorHex = try c.decode(String.self, forKey: .colorHex)
        symbol = (try? c.decode(String.self, forKey: .symbol)) ?? ""
    }

    var color: Color { Color(hex: colorHex) ?? .gray }

    /// Two-letter chip initials drawn over the brand color.
    var initials: String {
        let cleaned = name.trimmingCharacters(in: .whitespaces)
        let words = cleaned.split(separator: " ").filter { !$0.isEmpty }
        if words.count >= 2,
           let a = words[0].first,
           let b = words[1].first {
            return String(a).uppercased() + String(b).uppercased()
        }
        return String(cleaned.prefix(2)).uppercased()
    }

    /// Presets shown in the "+ Adicionar" menu.
    static let presets: [AppShortcut] = [
        AppShortcut(name: "YouTube", link: "https://www.youtube.com", colorHex: "#FF0000", symbol: "play.rectangle.fill"),
        AppShortcut(name: "Netflix", link: "https://www.netflix.com/title", colorHex: "#E50914", symbol: "n.square.fill"),
        AppShortcut(name: "Disney+", link: "https://www.disneyplus.com", colorHex: "#1FA8E0", symbol: "sparkles"),
        AppShortcut(name: "Prime Video", link: "https://app.primevideo.com", colorHex: "#00A8E1", symbol: "film.fill"),
        AppShortcut(name: "Max", link: "https://play.max.com", colorHex: "#002BE7", symbol: "tv.fill"),
        AppShortcut(name: "Spotify", link: "https://open.spotify.com", colorHex: "#1DB954", symbol: "music.note"),
        AppShortcut(name: "Apple TV", link: "https://tv.apple.com", colorHex: "#1C1C1E", symbol: "appletv.fill"),
        AppShortcut(name: "Globoplay", link: "https://globoplay.globo.com", colorHex: "#FF0000", symbol: "g.square.fill"),
        AppShortcut(name: "Twitch", link: "https://www.twitch.tv", colorHex: "#9146FF", symbol: "gamecontroller.fill"),
        AppShortcut(name: "Plex", link: "https://plex.tv", colorHex: "#E5A00D", symbol: "play.tv.fill")
    ]

    /// SF Symbols offered in the icon picker. Loosely grouped: media, audio,
    /// games, comms, lifestyle, sports, letters, shapes.
    static let iconChoices: [String] = [
        "",                              // none → fall back to initials
        // Media
        "play.rectangle.fill", "play.tv.fill", "tv.fill", "tv.inset.filled",
        "appletv.fill", "film.fill", "film.stack.fill", "video.fill",
        "movieclapper.fill", "sparkles", "popcorn.fill", "theatermasks.fill",
        // Audio
        "music.note", "music.note.list", "music.mic", "headphones",
        "mic.fill", "speaker.wave.2.fill", "radio.fill", "waveform",
        // Live / comms
        "antenna.radiowaves.left.and.right", "dot.radiowaves.left.and.right",
        "wifi", "globe", "globe.americas.fill", "network",
        // Games
        "gamecontroller.fill", "arcade.stick", "dpad.fill", "puzzlepiece.fill",
        "trophy.fill", "medal.fill",
        // Lifestyle / shopping
        "heart.fill", "star.fill", "bookmark.fill", "flag.fill",
        "house.fill", "bed.double.fill", "fork.knife", "cup.and.saucer.fill",
        "cart.fill", "bag.fill", "gift.fill", "creditcard.fill",
        // News / reading
        "newspaper.fill", "book.fill", "books.vertical.fill",
        "doc.text.fill", "magazine.fill",
        // Photo / camera
        "camera.fill", "photo.fill", "photo.stack.fill", "rectangle.stack.fill",
        // Sports
        "sportscourt.fill", "soccerball", "basketball.fill", "football.fill",
        "baseball.fill", "tennis.racket", "figure.run", "bicycle",
        // Weather / nature
        "sun.max.fill", "cloud.fill", "leaf.fill", "drop.fill",
        // Tech
        "iphone", "macbook", "display", "laptopcomputer",
        // People / social
        "person.fill", "person.2.fill", "person.3.fill", "bubble.fill",
        // Letter chips (great for brand placeholders)
        "a.square.fill", "b.square.fill", "c.square.fill", "d.square.fill",
        "e.square.fill", "f.square.fill", "g.square.fill", "h.square.fill",
        "i.square.fill", "j.square.fill", "k.square.fill", "l.square.fill",
        "m.square.fill", "n.square.fill", "o.square.fill", "p.square.fill",
        "q.square.fill", "r.square.fill", "s.square.fill", "t.square.fill",
        "u.square.fill", "v.square.fill", "w.square.fill", "x.square.fill",
        "y.square.fill", "z.square.fill",
        // Numbers
        "0.square.fill", "1.square.fill", "2.square.fill", "3.square.fill",
        // Misc
        "bolt.fill", "flame.fill", "moon.stars.fill", "questionmark.app.fill",
        "app.fill", "rectangle.grid.2x2.fill", "tray.fill", "folder.fill",
        "magnifyingglass", "ellipsis.circle.fill"
    ]

    /// Color swatches shown above the icon grid.
    static let colorChoices: [String] = [
        "#FF0000", "#E50914", "#FF6B00", "#FFC107",
        "#1DB954", "#34C759", "#00A8A8", "#0E9DFF",
        "#0A84FF", "#0E0E6B", "#5856D6", "#9146FF",
        "#FF2D55", "#FF375F", "#A2845E", "#1C1C1E",
        "#3A3A3C", "#8E8E93", "#FFFFFF"
    ]

    /// First three presets seed a fresh install.
    static var defaults: [AppShortcut] {
        Array(presets.prefix(3))
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt64(s, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self = Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }

    var hexString: String {
        let n = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.gray
        let r = max(0, min(255, Int(round(n.redComponent * 255))))
        let g = max(0, min(255, Int(round(n.greenComponent * 255))))
        let b = max(0, min(255, Int(round(n.blueComponent * 255))))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
