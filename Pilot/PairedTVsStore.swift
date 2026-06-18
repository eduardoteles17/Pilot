import Foundation
import Observation

@Observable
final class PairedTVsStore {
    private let storeKey = "pairedTVs.v1"
    private let activeKey = "pairedTVs.active.v1"
    private let legacyHostKey = "lastPairedHost"
    private let legacyNameKey = "lastPairedTVName"

    var tvs: [PairedTV] {
        didSet { saveTVs() }
    }

    var activeID: String? {
        didSet { UserDefaults.standard.set(activeID, forKey: activeKey) }
    }

    var active: PairedTV? {
        guard let id = activeID else { return nil }
        return tvs.first { $0.id == id }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let decoded = try? JSONDecoder().decode([PairedTV].self, from: data) {
            tvs = decoded
        } else {
            tvs = []
        }
        activeID = UserDefaults.standard.string(forKey: activeKey)

        // Migrate the previous single-TV state into the new array.
        if tvs.isEmpty,
           let legacyHost = UserDefaults.standard.string(forKey: legacyHostKey),
           !legacyHost.isEmpty {
            let legacyName = UserDefaults.standard.string(forKey: legacyNameKey) ?? "TV"
            tvs = [PairedTV(host: legacyHost, name: legacyName, lastConnectedAt: Date())]
            activeID = legacyHost
            UserDefaults.standard.removeObject(forKey: legacyHostKey)
            UserDefaults.standard.removeObject(forKey: legacyNameKey)
        }
    }

    func upsert(host: String, name: String) {
        if let i = tvs.firstIndex(where: { $0.host == host }) {
            tvs[i].name = name
            tvs[i].lastConnectedAt = Date()
        } else {
            tvs.append(PairedTV(host: host, name: name, lastConnectedAt: Date()))
        }
        activeID = host
    }

    func setActive(_ host: String?) {
        activeID = host
    }

    func remove(host: String) {
        tvs.removeAll { $0.host == host }
        if activeID == host {
            activeID = tvs.first?.host
        }
    }

    private func saveTVs() {
        if let data = try? JSONEncoder().encode(tvs) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }
}
