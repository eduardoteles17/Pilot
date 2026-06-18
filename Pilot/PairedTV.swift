import Foundation

struct PairedTV: Codable, Identifiable, Hashable {
    var host: String
    var name: String
    var lastConnectedAt: Date

    var id: String { host }
}
