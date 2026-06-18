import Foundation
import Network

public struct DiscoveredTV: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let name: String
    public let serviceType: String
    public let serviceDomain: String

    public init(
        name: String,
        serviceType: String = "_androidtvremote2._tcp",
        serviceDomain: String = "local."
    ) {
        self.id = name
        self.name = name
        self.serviceType = serviceType
        self.serviceDomain = serviceDomain
    }

    public var endpoint: NWEndpoint {
        .service(name: name, type: serviceType, domain: serviceDomain, interface: nil)
    }
}
