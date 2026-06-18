import Foundation
import Observation
import SwiftUI

@Observable
final class AppShortcutsStore {
    private let userDefaultsKey = "appShortcuts.v1"

    var shortcuts: [AppShortcut] {
        didSet { save() }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: userDefaultsKey),
           let decoded = try? JSONDecoder().decode([AppShortcut].self, from: data) {
            shortcuts = decoded
        } else {
            shortcuts = AppShortcut.defaults
        }
    }

    func add(_ shortcut: AppShortcut) {
        shortcuts.append(shortcut)
    }

    func update(_ shortcut: AppShortcut) {
        guard let i = shortcuts.firstIndex(where: { $0.id == shortcut.id }) else { return }
        shortcuts[i] = shortcut
    }

    func remove(at offsets: IndexSet) {
        shortcuts.remove(atOffsets: offsets)
    }

    func remove(id: UUID) {
        shortcuts.removeAll { $0.id == id }
    }

    func move(from source: IndexSet, to destination: Int) {
        shortcuts.move(fromOffsets: source, toOffset: destination)
    }

    func restoreDefaults() {
        shortcuts = AppShortcut.defaults
    }

    private func save() {
        if let data = try? JSONEncoder().encode(shortcuts) {
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
        }
    }
}
