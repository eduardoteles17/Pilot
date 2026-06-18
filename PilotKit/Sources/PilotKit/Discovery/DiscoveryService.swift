import Foundation
import Network
import Observation

/// Browses the local network for Android TV / Google TV devices that advertise
/// the `_androidtvremote2._tcp` Bonjour service.
@MainActor
@Observable
public final class DiscoveryService {
    public private(set) var tvs: [DiscoveredTV] = []
    public private(set) var state: BrowseState = .idle

    public enum BrowseState: Equatable, Sendable {
        case idle
        case browsing
        case failed(String)
    }

    private var browser: NWBrowser?
    private let queue = DispatchQueue(label: "dev.pilot.discovery")

    public init() {}

    public func start() {
        guard browser == nil else { return }

        let parameters = NWParameters()
        parameters.includePeerToPeer = false

        let descriptor = NWBrowser.Descriptor.bonjour(
            type: "_androidtvremote2._tcp",
            domain: nil
        )

        let b = NWBrowser(for: descriptor, using: parameters)

        b.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self else { return }
                switch state {
                case .setup, .ready:
                    self.state = .browsing
                case .failed(let error):
                    self.state = .failed(error.localizedDescription)
                case .cancelled:
                    self.state = .idle
                case .waiting(let error):
                    self.state = .failed(error.localizedDescription)
                @unknown default:
                    break
                }
            }
        }

        b.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                self?.apply(results: results)
            }
        }

        browser = b
        state = .browsing
        b.start(queue: queue)
    }

    public func stop() {
        browser?.cancel()
        browser = nil
        state = .idle
    }

    private func apply(results: Set<NWBrowser.Result>) {
        var seen: [DiscoveredTV] = []
        for result in results {
            guard case let .service(name, type, domain, _) = result.endpoint else { continue }
            seen.append(
                DiscoveredTV(
                    name: name,
                    serviceType: type,
                    serviceDomain: domain
                )
            )
        }
        tvs = seen.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
