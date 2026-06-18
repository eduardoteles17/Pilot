import Foundation
import Network
import Observation
import os
import Security

private let controlLogger = Logger(subsystem: "dev.pilot", category: "control")

/// Active feature mask we ask the TV to accept after pairing. Matches the
/// `Feature` IntFlag in androidtvremote2's remote.py.
/// Bits: 0=PING, 1=KEY, 2=IME, 5=POWER, 6=VOLUME, 9=APP_LINK.
private let activeFeatures: Int32 =
    (1 << 0) | (1 << 1) | (1 << 2) | (1 << 5) | (1 << 6) | (1 << 9)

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
    /// True while the TV's focused element is a text input field.
    public private(set) var textInputActive: Bool = false
    /// Label/hint reported by the TV for the focused field, if any.
    public private(set) var textInputHint: String = ""
    /// Current text the TV thinks is in the field (best-effort).
    public private(set) var textInputCurrent: String = ""

    private var imeCounter: Int32 = 0
    private var imeFieldCounter: Int32 = 0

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

    public func sendRawKey(_ keyCode: Int32) {
        guard state == .ready, let conn = connection else { return }
        let msg = RemoteMessage.keyInject(RemoteKeyInject(keyCode: keyCode, direction: .short))
        sendOnWire(msg, on: conn)
    }

    /// Sends an explicit DOWN + UP pair for the given key code. Some Android
    /// TV IMEs require a real press/release sequence to register character
    /// keys (the single SHORT event used for D-pad keys gets dropped).
    public func sendPressRelease(_ keyCode: Int32) {
        guard state == .ready, let conn = connection else { return }
        let down = RemoteMessage.keyInject(RemoteKeyInject(keyCode: keyCode, direction: .startLong))
        let up = RemoteMessage.keyInject(RemoteKeyInject(keyCode: keyCode, direction: .endLong))
        sendOnWire(down, on: conn)
        sendOnWire(up, on: conn)
    }

    public func launch(appLink: String) {
        guard state == .ready, let conn = connection else { return }
        let msg = RemoteMessage.appLinkLaunch(RemoteAppLinkLaunchRequest(appLink: appLink))
        sendOnWire(msg, on: conn)
    }

    /// Last text we synced with the TV via per-key sends. Diff this against
    /// the new text on each call to `send(text:)` so only the deltas hit the
    /// wire (backspaces for deletions, character keys for additions).
    private var lastSentText: String = ""

    /// Sends `text` to the currently focused field by computing the diff
    /// against the last sent value and dispatching backspace + character
    /// key events. Far more reliable than the IME batch-edit channel,
    /// which several TVs silently ignore.
    public func send(text: String) {
        guard state == .ready else { return }
        let oldText = lastSentText
        let common = Self.commonPrefixLength(oldText, text)
        let backspaces = oldText.count - common
        let toAppend = Array(text).suffix(text.count - common)

        for _ in 0..<backspaces {
            sendRawKey(67)  // KEYCODE_DEL
        }
        for char in toAppend {
            if let code = Self.keyCode(for: char) {
                sendRawKey(code)
            } else {
                controlLogger.info("send text: skipping unsupported char \(String(char), privacy: .public)")
            }
        }
        lastSentText = text
        controlLogger.info("→ send text=\"\(text, privacy: .public)\" bs=\(backspaces, privacy: .public) add=\(String(toAppend), privacy: .public)")
    }

    public func resetTextSyncState() {
        lastSentText = ""
    }

    private static func commonPrefixLength(_ a: String, _ b: String) -> Int {
        var count = 0
        for (x, y) in zip(a, b) {
            if x == y { count += 1 } else { break }
        }
        return count
    }

    /// Maps an ASCII character to the Android KeyEvent code that produces it
    /// when injected into a focused text field. Letters are sent in lower
    /// case (TVs don't expose a public shift modifier on the v2 protocol).
    private static func keyCode(for char: Character) -> Int32? {
        let lower = Character(char.lowercased())
        switch lower {
        case "a": return 29
        case "b": return 30
        case "c": return 31
        case "d": return 32
        case "e": return 33
        case "f": return 34
        case "g": return 35
        case "h": return 36
        case "i": return 37
        case "j": return 38
        case "k": return 39
        case "l": return 40
        case "m": return 41
        case "n": return 42
        case "o": return 43
        case "p": return 44
        case "q": return 45
        case "r": return 46
        case "s": return 47
        case "t": return 48
        case "u": return 49
        case "v": return 50
        case "w": return 51
        case "x": return 52
        case "y": return 53
        case "z": return 54
        case "0": return 7
        case "1": return 8
        case "2": return 9
        case "3": return 10
        case "4": return 11
        case "5": return 12
        case "6": return 13
        case "7": return 14
        case "8": return 15
        case "9": return 16
        case " ": return 62
        case ".": return 56
        case ",": return 55
        case "-": return 69
        case "@": return 77
        case "\n": return 66  // ENTER
        default: return nil
        }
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
        textInputActive = false
        resetTextSyncState()
    }

    public func dismissTextInput() {
        textInputActive = false
        resetTextSyncState()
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
        if let ime = msg.imeBatchEdit {
            // Only adopt the TV's imeCounter if it's ahead of ours — otherwise
            // we'd reset our edit sequence whenever the TV echoes back.
            if ime.imeCounter > imeCounter {
                imeCounter = ime.imeCounter
            }
            imeFieldCounter = ime.fieldCounter
            controlLogger.info("ime batch_edit ← imeCounter=\(ime.imeCounter, privacy: .public) fieldCounter=\(ime.fieldCounter, privacy: .public) local=\(self.imeCounter, privacy: .public)")
            textInputActive = true
            if let last = ime.editInfo.last {
                textInputCurrent = last.textFieldStatus.value
            }
            return
        }
        if let show = msg.imeShowRequest {
            controlLogger.info("ime show_request ← counterField=\(show.textFieldStatus.counterField, privacy: .public) label=\"\(show.textFieldStatus.label, privacy: .public)\" value=\"\(show.textFieldStatus.value, privacy: .public)\"")
            textInputActive = true
            textInputHint = show.textFieldStatus.label
            textInputCurrent = show.textFieldStatus.value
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
