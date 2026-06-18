import Crypto
import Foundation
import Network
import Observation
import os
import Security

/// Thread-safe holder for the TV's TLS certificate. Captured by the verify
/// block on a background queue, then read from MainActor at hash time.
private final class ServerCertStorage: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<Data?>(initialState: nil)

    func store(_ data: Data) {
        lock.withLock { $0 = data }
    }

    func load() -> Data? {
        lock.withLock { $0 }
    }

    func clear() {
        lock.withLock { $0 = nil }
    }
}

private let pairingLogger = Logger(subsystem: "dev.pilot", category: "pairing")

@MainActor
@Observable
public final class AndroidTVPairingService {
    public enum State: Equatable, Sendable {
        case idle
        case connecting
        case waitingForCode
        case verifying
        case paired(serverName: String)
        case failed(reason: String)
    }

    public private(set) var state: State = .idle
    public private(set) var debugStep: String = ""
    public private(set) var pairedHost: String?

    private var connection: NWConnection?
    private var identity: ClientIdentity?
    private let serverCertStorage = ServerCertStorage()

    public init() {}

    private func step(_ message: String) {
        debugStep = message
        pairingLogger.info("\(message, privacy: .public)")
    }

    public func start(tv: DiscoveredTV, clientName: String) {
        guard state == .idle || isFailure(state) else { return }
        state = .connecting
        step("resolvendo mDNS de \(tv.name)…")
        let storage = serverCertStorage
        Task { @MainActor in
            do {
                let host = try await Self.resolveHost(for: tv) { msg in
                    Task { @MainActor in self.step(msg) }
                }
                self.pairedHost = host

                step("gerando identidade para \(host)…")
                let identity = try ClientIdentityStore.loadOrCreate(forHost: host)
                self.identity = identity

                step("abrindo TLS \(host):6467…")
                let conn = Self.makeConnection(
                    host: host,
                    port: 6467,
                    identity: identity,
                    storage: storage
                )
                self.connection = conn
                try await Self.waitForReady(conn) { msg in
                    Task { @MainActor in self.step(msg) }
                }

                step("TLS pronto · enviando PairingRequest")
                try await Self.send(.request(PairingRequest(
                    serviceName: "atvremote",
                    clientName: clientName
                )), on: conn)
                let ack1 = try await Self.receive(on: conn)
                step("RequestAck status=\(ack1.status.rawValue)")

                try await Self.send(.option(PairingOption(
                    inputEncodings: [PairingEncoding(type: .hexadecimal, symbolLength: 6)],
                    outputEncodings: [],
                    preferredRole: .input
                )), on: conn)
                let ack2 = try await Self.receive(on: conn)
                step("OptionAck status=\(ack2.status.rawValue)")

                try await Self.send(.configuration(PairingConfiguration(
                    encoding: PairingEncoding(type: .hexadecimal, symbolLength: 6),
                    clientRole: .input
                )), on: conn)
                let ack3 = try await Self.receive(on: conn)
                step("ConfigurationAck status=\(ack3.status.rawValue) · TV deve mostrar código")

                state = .waitingForCode
            } catch {
                fail(error)
            }
        }
    }

    public func submitCode(_ code: String) {
        guard case .waitingForCode = state else { return }
        guard let conn = connection, let identity else { return }
        state = .verifying
        let storage = serverCertStorage
        Task { @MainActor in
            do {
                let secret = try Self.computeSecret(
                    code: code,
                    clientModulus: identity.rsaModulus,
                    clientExponent: identity.rsaExponent,
                    storage: storage
                )
                try await Self.send(.secret(PairingSecret(secret: secret)), on: conn)
                let ack = try await Self.receive(on: conn)
                if ack.status == .ok {
                    state = .paired(serverName: ack.pairingRequestAck?.serverName ?? "TV")
                    conn.cancel()
                } else {
                    fail(PairingFailure.codeRejected(status: ack.status))
                }
            } catch {
                fail(error)
            }
        }
    }

    public func cancel() {
        connection?.cancel()
        connection = nil
        state = .idle
    }

    private func fail(_ error: Error) {
        connection?.cancel()
        connection = nil
        state = .failed(reason: describe(error))
    }

    private func describe(_ error: Error) -> String {
        if let p = error as? PairingFailure { return p.message }
        return error.localizedDescription
    }

    private func isFailure(_ state: State) -> Bool {
        if case .failed = state { return true }
        return false
    }

    // MARK: - Nonisolated network helpers

    nonisolated static func resolveHost(
        for tv: DiscoveredTV,
        log: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = false
        if let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let probe = NWConnection(to: tv.endpoint, using: parameters)
        let resumed = OSAllocatedUnfairLock<Bool>(initialState: false)

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
            probe.stateUpdateHandler = { state in
                log("mDNS probe: \(state)")
                switch state {
                case .ready:
                    let host = extractHost(from: probe.currentPath)
                    probe.cancel()
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    if let host {
                        cont.resume(returning: host)
                    } else {
                        cont.resume(throwing: PairingFailure.cannotResolveHost)
                    }
                case .failed(let e):
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    cont.resume(throwing: e)
                default:
                    break
                }
            }
            probe.start(queue: .global())
        }
    }

    nonisolated static func extractHost(from path: NWPath?) -> String? {
        guard let endpoint = path?.remoteEndpoint,
              case let .hostPort(host, _) = endpoint else { return nil }
        let raw: String
        switch host {
        case .name(let name, _): raw = name
        case .ipv4(let addr): raw = "\(addr)"
        case .ipv6(let addr): raw = "\(addr)"
        @unknown default: return nil
        }
        // Strip any "%zone" suffix — IPv4 addresses sometimes get one appended
        // by the runtime and it confuses NWEndpoint.Host on the next connect.
        if let pct = raw.firstIndex(of: "%") {
            return String(raw[..<pct])
        }
        return raw
    }

    fileprivate nonisolated static func makeConnection(
        host: String,
        port: UInt16,
        identity: ClientIdentity,
        storage: ServerCertStorage
    ) -> NWConnection {
        storage.clear()

        // Sanity-check that the SecIdentity actually carries a private key we
        // can sign with. If not, the TLS handshake will fail at CertificateVerify.
        var checkKey: SecKey?
        let copyKeyStatus = SecIdentityCopyPrivateKey(identity.secIdentity, &checkKey)
        pairingLogger.info("SecIdentityCopyPrivateKey status=\(copyKeyStatus, privacy: .public) hasKey=\(checkKey != nil, privacy: .public)")

        let tls = NWProtocolTLS.Options()
        let sec = tls.securityProtocolOptions

        if let secIdent = sec_identity_create(identity.secIdentity) {
            sec_protocol_options_set_local_identity(sec, secIdent)
            pairingLogger.info("local identity set")
        } else {
            pairingLogger.error("sec_identity_create returned nil")
        }

        sec_protocol_options_set_tls_server_name(sec, host)

        sec_protocol_options_set_verify_block(sec, { _, trust, completion in
            let trustRef = sec_trust_copy_ref(trust).takeRetainedValue()
            let count = SecTrustGetCertificateCount(trustRef)
            pairingLogger.info("verify_block called · server cert count=\(count, privacy: .public)")
            if count > 0,
               let cert = SecTrustGetCertificateAtIndex(trustRef, 0) {
                let certData = SecCertificateCopyData(cert) as Data
                storage.store(certData)
            }
            completion(true)
        }, .global())

        let params = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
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
                log("TLS conn: \(state)")
                switch state {
                case .ready:
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    cont.resume()
                case .failed(let error):
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    cont.resume(throwing: error)
                case .cancelled:
                    guard resumed.withLock({ w in if w { return false }; w = true; return true }) else { return }
                    cont.resume(throwing: PairingFailure.cancelled)
                default:
                    break
                }
            }
            conn.start(queue: .global())
        }
    }

    nonisolated static func send(_ outer: PairingOuterMessage, on conn: NWConnection) async throws {
        let payload = outer.encoded()
        var framed = Data()
        appendVarint(UInt64(payload.count), to: &framed)
        framed.append(payload)

        pairingLogger.info("→ send bytes=\(framed.count) hex=\(framed.hexString, privacy: .public)")

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.send(content: framed, completion: .contentProcessed { error in
                if let error {
                    cont.resume(throwing: error)
                } else {
                    cont.resume()
                }
            })
        }
    }

    nonisolated static func receive(on conn: NWConnection) async throws -> PairingOuterMessage {
        let length = try await readVarint(from: conn)
        pairingLogger.info("← length=\(length, privacy: .public)")
        guard length > 0, length < 65_536 else {
            throw PairingFailure.invalidFrame
        }
        let payload = try await receiveExact(Int(length), from: conn)
        pairingLogger.info("← payload hex=\(payload.hexString, privacy: .public)")
        return try PairingOuterMessage(decoding: payload)
    }

    nonisolated static func appendVarint(_ value: UInt64, to data: inout Data) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        data.append(UInt8(v))
    }

    nonisolated static func readVarint(from conn: NWConnection) async throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        for _ in 0..<10 {
            let byteData = try await receiveExact(1, from: conn)
            let byte = byteData[byteData.startIndex]
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        throw PairingFailure.invalidFrame
    }

    nonisolated static func receiveExact(_ count: Int, from conn: NWConnection) async throws -> Data {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            conn.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, isComplete, error in
                if let error {
                    cont.resume(throwing: error)
                    return
                }
                if let data, data.count == count {
                    cont.resume(returning: data)
                } else if isComplete {
                    cont.resume(throwing: PairingFailure.connectionClosed)
                } else {
                    cont.resume(throwing: PairingFailure.invalidFrame)
                }
            }
        }
    }

    fileprivate nonisolated static func computeSecret(
        code: String,
        clientModulus: Data,
        clientExponent: Data,
        storage: ServerCertStorage
    ) throws -> Data {
        let cleaned = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard cleaned.count == 6, Data(hexString: cleaned) != nil else {
            throw PairingFailure.invalidCode
        }
        let alphaHex = String(cleaned.suffix(4))
        guard let alpha = Data(hexString: alphaHex) else {
            throw PairingFailure.invalidCode
        }

        guard let serverData = storage.load(),
              let secCert = SecCertificateCreateWithData(nil, serverData as CFData),
              let serverKey = SecCertificateCopyKey(secCert) else {
            throw PairingFailure.missingServerCert
        }

        var keyError: Unmanaged<CFError>?
        guard let serverPubData = SecKeyCopyExternalRepresentation(serverKey, &keyError) as Data?,
              let serverModulus = ClientIdentity.unsignedBytes(of: serverPubData, fieldIndex: 0),
              let serverExponent = ClientIdentity.unsignedBytes(of: serverPubData, fieldIndex: 1) else {
            throw PairingFailure.missingServerCert
        }

        var hasher = SHA256()
        hasher.update(data: clientModulus)
        hasher.update(data: clientExponent)
        hasher.update(data: serverModulus)
        hasher.update(data: serverExponent)
        hasher.update(data: alpha)
        return Data(hasher.finalize())
    }
}

enum PairingFailure: Error {
    case invalidCode
    case missingServerCert
    case cannotResolveHost
    case connectionClosed
    case invalidFrame
    case cancelled
    case codeRejected(status: PairingStatus)

    var message: String {
        switch self {
        case .invalidCode: return "Código inválido."
        case .missingServerCert: return "Não recebi o certificado da TV."
        case .cannotResolveHost: return "Não consegui resolver o endereço da TV."
        case .connectionClosed: return "A TV fechou a conexão."
        case .invalidFrame: return "Resposta da TV inesperada."
        case .cancelled: return "Pareamento cancelado."
        case .codeRejected(let status): return "TV rejeitou o código (status \(status.rawValue))."
        }
    }
}
