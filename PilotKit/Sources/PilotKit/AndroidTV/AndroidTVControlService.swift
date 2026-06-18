import Foundation
import Network
import Observation
import os
import Security

private let controlLogger = Logger(subsystem: "dev.pilot", category: "control")

/// Active feature mask we ask the TV to accept after pairing. Matches the
/// `Feature` IntFlag in androidtvremote2's remote.py.
private let activeFeatures: Int32 = (1 << 0) | (1 << 1) | (1 << 5) | (1 << 6) | (1 << 9)

@MainActor
@Observable
public final class AndroidTVControlService {
    public enum State: Equatable, Sendable {
        case idle
        case connecting
        case handshaking
        case ready
        case failed(reason: String)
    }

    public private(set) var state: State = .idle
    public private(set) var debugStep: String = ""

    private var connection: NWConnection?
    private var sendTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?

    public init() {}

    private func step(_ message: String) {
        debugStep = message
        controlLogger.info("\(message, privacy: .public)")
    }

    public func connect(host: String) {
        guard state == .idle || isFailure(state) else { return }
        state = .connecting
        step("conectando controle em \(host):6466…")
        Task { @MainActor in
            do {
                let identity = try ClientIdentityStore.loadOrCreate(forHost: host)
                let conn = Self.makeConnection(host: host, port: 6466, identity: identity)
                self.connection = conn
                try await Self.waitForReady(conn) { msg in
                    Task { @MainActor in self.step(msg) }
                }

                state = .handshaking
                step("rodando handshake de controle…")

                startReceiveLoop(on: conn)
            } catch {
                fail(error)
            }
        }
    }

    public func send(key: AndroidKeyCode) {
        guard state == .ready, let conn = connection else { return }
        let msg = RemoteMessage.keyInject(RemoteKeyInject(keyCode: key.rawValue, direction: .short))
        sendOnWire(msg, on: conn)
    }

    public func launch(appLink: String) {
        guard state == .ready, let conn = connection else { return }
        let msg = RemoteMessage.appLinkLaunch(RemoteAppLinkLaunchRequest(appLink: appLink))
        sendOnWire(msg, on: conn)
    }

    /// Fire-and-forget: encode + dispatch synchronously, do not await the
    /// socket's completion handler. NWConnection serialises sends on its
    /// queue so consecutive messages still arrive in order.
    private nonisolated func sendOnWire(_ msg: RemoteMessage, on conn: NWConnection) {
        let payload = msg.encoded()
        var framed = Data()
        AndroidTVPairingService.appendVarint(UInt64(payload.count), to: &framed)
        framed.append(payload)
        conn.send(content: framed, completion: .contentProcessed { _ in })
    }

    public func disconnect() {
        connection?.cancel()
        connection = nil
        sendTask?.cancel()
        receiveTask?.cancel()
        sendTask = nil
        receiveTask = nil
        state = .idle
    }

    private func startReceiveLoop(on conn: NWConnection) {
        receiveTask = Task { @MainActor in
            do {
                while !Task.isCancelled, let active = self.connection, active === conn {
                    let msg = try await Self.receive(on: conn)
                    try await self.handle(msg, on: conn)
                }
            } catch {
                fail(error)
            }
        }
    }

    private func handle(_ msg: RemoteMessage, on conn: NWConnection) async throws {
        if let cfg = msg.configure {
            step("configure ← code1=\(cfg.code1)")
            let response = RemoteConfigure(code1: activeFeatures, deviceInfo: RemoteDeviceInfo())
            try await Self.send(.configure(response), on: conn)
            return
        }
        if let setActive = msg.setActive {
            step("setActive ← \(setActive.active)")
            try await Self.send(.setActive(RemoteSetActive(active: activeFeatures)), on: conn)
            return
        }
        if let start = msg.start {
            step("start ← started=\(start.started)")
            if state != .ready { state = .ready }
            return
        }
        if let ping = msg.pingRequest {
            try await Self.send(.pingResponse(RemotePingResponse(val1: ping.val1)), on: conn)
            return
        }
    }

    private func fail(_ error: Error) {
        connection?.cancel()
        connection = nil
        state = .failed(reason: error.localizedDescription)
    }

    private func isFailure(_ state: State) -> Bool {
        if case .failed = state { return true }
        return false
    }

    // MARK: - Nonisolated transport helpers

    fileprivate nonisolated static func makeConnection(
        host: String,
        port: UInt16,
        identity: ClientIdentity
    ) -> NWConnection {
        let tls = NWProtocolTLS.Options()
        let sec = tls.securityProtocolOptions
        if let secIdent = sec_identity_create(identity.secIdentity) {
            sec_protocol_options_set_local_identity(sec, secIdent)
        }
        sec_protocol_options_set_min_tls_protocol_version(sec, .TLSv12)
        sec_protocol_options_set_verify_block(sec, { _, _, completion in
            completion(true)
        }, .global())

        // Disable Nagle's algorithm — key events are tiny (~10 bytes) and
        // even a 40 ms coalescing delay is noticeable as input lag.
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true

        let params = NWParameters(tls: tls, tcp: tcp)
        params.includePeerToPeer = false
        if let ip = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let endpoint = NWEndpoint.hostPort(
            host: .init(host),
            port: NWEndpoint.Port(integerLiteral: port)
        )
        return NWConnection(to: endpoint, using: params)
    }

    nonisolated static func waitForReady(
        _ conn: NWConnection,
        log: @escaping @Sendable (String) -> Void
    ) async throws {
        let resumed = OSAllocatedUnfairLock<Bool>(initialState: false)
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.stateUpdateHandler = { state in
                log("control conn: \(state)")
                switch state {
                case .ready:
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    cont.resume()
                case .failed(let error):
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    cont.resume(throwing: error)
                case .cancelled:
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    cont.resume(throwing: ControlFailure.cancelled)
                default:
                    break
                }
            }
            conn.start(queue: .global())
        }
    }

    nonisolated static func send(_ msg: RemoteMessage, on conn: NWConnection) async throws {
        let payload = msg.encoded()
        var framed = Data()
        AndroidTVPairingService.appendVarint(UInt64(payload.count), to: &framed)
        framed.append(payload)
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.send(content: framed, completion: .contentProcessed { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            })
        }
    }

    nonisolated static func receive(on conn: NWConnection) async throws -> RemoteMessage {
        let length = try await AndroidTVPairingService.readVarint(from: conn)
        guard length > 0, length < 1_048_576 else { throw ControlFailure.invalidFrame }
        let payload = try await receiveExact(Int(length), from: conn)
        return try RemoteMessage(decoding: payload)
    }

    nonisolated static func receiveExact(_ count: Int, from conn: NWConnection) async throws -> Data {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            conn.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, isComplete, error in
                if let error { cont.resume(throwing: error); return }
                if let data, data.count == count {
                    cont.resume(returning: data)
                } else if isComplete {
                    cont.resume(throwing: ControlFailure.connectionClosed)
                } else {
                    cont.resume(throwing: ControlFailure.invalidFrame)
                }
            }
        }
    }
}

enum ControlFailure: Error {
    case cancelled
    case connectionClosed
    case invalidFrame
}
