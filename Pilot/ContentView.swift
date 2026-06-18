import PilotKit
import SwiftUI

struct ContentView: View {
    @State private var discovery = DiscoveryService()
    @State private var pairing = AndroidTVPairingService()
    @State private var control = AndroidTVControlService()
    @State private var pairingTarget: DiscoveredTV?
    @State private var enteredCode: String = ""
    @AppStorage("lastPairedHost") private var lastPairedHost: String = ""
    @AppStorage("lastPairedTVName") private var lastPairedTVName: String = ""
    @Environment(AppShortcutsStore.self) private var shortcutsStore
    @Environment(\.openWindow) private var openWindow

    private var clientName: String {
        let raw = Host.current().localizedName ?? "Mac"
        let ascii = raw.applyingTransform(.toLatin, reverse: false) ?? raw
        let stripped = ascii.unicodeScalars
            .filter { $0.isASCII && (CharacterSet.alphanumerics.union(.whitespaces).contains($0) || $0 == "-") }
            .map(Character.init)
        return String(stripped).trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()

            Group {
                if case .ready = control.state {
                    remoteUI
                } else if let target = pairingTarget {
                    pairingFlow(for: target)
                } else if discovery.tvs.isEmpty {
                    emptyState
                } else {
                    tvList
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 320, height: 500)
        .onAppear {
            discovery.start()
            // Auto-reconnect to the last paired TV. If the cert is still in
            // the TV's allowlist (it is, unless the user removed Pilot from
            // the TV's settings), this skips pairing entirely.
            if !lastPairedHost.isEmpty, case .idle = control.state {
                control.connect(host: lastPairedHost)
            }
        }
        .onDisappear { discovery.stop() }
        .onChange(of: pairing.state) { _, newState in
            if case .paired = newState, let host = pairing.pairedHost {
                lastPairedHost = host
                lastPairedTVName = pairingTarget?.name ?? ""
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(1500))
                    control.connect(host: host)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "av.remote")
                .foregroundStyle(.tint)
            Text("Pilot").font(.headline)
            Spacer()
            Menu {
                Button("Atalhos de apps…") { openWindow(id: "shortcuts") }
                if !lastPairedHost.isEmpty {
                    Divider()
                    Button("Esquecer esta TV") { forgetCurrentTV() }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            switch (control.state, discovery.state) {
            case (.ready, _):
                Label("conectado", systemImage: "dot.radiowaves.left.and.right")
                    .font(.caption2).foregroundStyle(.green).labelStyle(.titleAndIcon)
            case (.connecting, _), (.handshaking, _):
                HStack(spacing: 4) {
                    ProgressView().controlSize(.mini)
                    Text("conectando…").font(.caption2).foregroundStyle(.secondary)
                }
            case (_, .browsing):
                HStack(spacing: 4) {
                    ProgressView().controlSize(.mini)
                    Text("procurando…").font(.caption2).foregroundStyle(.secondary)
                }
            case (_, .failed(let message)):
                Text(message).font(.caption2).foregroundStyle(.red).lineLimit(1)
            default:
                Text("idle").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Spacer()
            Image(systemName: "wifi.exclamationmark")
                .font(.title)
                .foregroundStyle(.secondary)
            Text("Nenhuma TV encontrada").font(.callout).foregroundStyle(.secondary)
            Text("Verifique se a TV está ligada na mesma rede.")
                .font(.caption2).foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var tvList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("TVs encontradas").font(.caption).foregroundStyle(.secondary)
            ForEach(discovery.tvs) { tv in
                HStack {
                    Image(systemName: "tv")
                    VStack(alignment: .leading) {
                        Text(tv.name).font(.callout)
                        Text("Android TV").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Parear") {
                        startPairing(with: tv)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private func pairingFlow(for tv: DiscoveredTV) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { resetPairing() } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.borderless)
                Text(tv.name).font(.callout).bold()
                Spacer()
            }

            switch pairing.state {
            case .idle, .connecting:
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Conectando à TV…").font(.callout).foregroundStyle(.secondary)
                    Text(pairing.debugStep)
                        .font(.caption2).foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center).lineLimit(3)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            case .waitingForCode:
                codeEntry
            case .verifying:
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Validando código…").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            case .paired:
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Pareado · abrindo controle…").font(.callout).foregroundStyle(.secondary)
                    Text(control.debugStep)
                        .font(.caption2).foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center).lineLimit(2)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            case .failed(let reason):
                VStack(spacing: 8) {
                    Image(systemName: "xmark.octagon.fill")
                        .font(.largeTitle).foregroundStyle(.red)
                    Text(reason).font(.callout).multilineTextAlignment(.center)
                    Button("Tentar de novo") { startPairing(with: tv) }
                        .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            }
        }
    }

    private var codeEntry: some View {
        VStack(spacing: 12) {
            Text("Digite o código de 6 caracteres mostrado na TV")
                .font(.callout)
                .multilineTextAlignment(.center)
            TextField("ABC123", text: $enteredCode)
                .textFieldStyle(.roundedBorder)
                .font(.system(.title2, design: .monospaced))
                .multilineTextAlignment(.center)
                .onChange(of: enteredCode) { _, newValue in
                    let filtered = newValue.uppercased().filter { $0.isHexDigit }
                    if filtered != newValue.uppercased() {
                        enteredCode = filtered
                    }
                }
            Button {
                pairing.submitCode(enteredCode)
            } label: {
                Text("Confirmar").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(enteredCode.count != 6)
        }
        .padding(.top, 8)
    }

    // MARK: - Remote control UI

    @FocusState private var remoteFocused: Bool

    private var remoteUI: some View {
        VStack(spacing: 12) {
            CircularDPad { key in control.send(key: key) }
                .frame(width: 200, height: 200)

            HStack(spacing: 6) {
                roundButton("speaker.minus") { control.send(key: .volumeDown) }
                roundButton("speaker.slash") { control.send(key: .volumeMute) }
                roundButton("speaker.plus") { control.send(key: .volumeUp) }
            }
            HStack(spacing: 6) {
                roundButton("backward.fill") { control.send(key: .mediaPrevious) }
                roundButton("playpause.fill") { control.send(key: .mediaPlayPause) }
                roundButton("forward.fill") { control.send(key: .mediaNext) }
            }
            HStack(spacing: 6) {
                roundButton("arrow.uturn.backward", label: "back") { control.send(key: .back) }
                roundButton("house", label: "home") { control.send(key: .home) }
                roundButton("power", label: "power") { control.send(key: .power) }
            }

            shortcutsRow
        }
        .focusable()
        .focusEffectDisabled()
        .focused($remoteFocused)
        .onAppear { remoteFocused = true }
        .onKeyPress(phases: .down) { keyPress in
            handleRemoteKey(keyPress)
        }
    }

    @ViewBuilder
    private var shortcutsRow: some View {
        if !shortcutsStore.shortcuts.isEmpty {
            HStack(spacing: 6) {
                ForEach(shortcutsStore.shortcuts.prefix(4)) { shortcut in
                    Button {
                        control.launch(appLink: shortcut.link)
                    } label: {
                        AppChip(shortcut: shortcut)
                            .frame(height: 36)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
        }
    }

    private func handleRemoteKey(_ keyPress: KeyPress) -> KeyPress.Result {
        let isCmd = keyPress.modifiers.contains(.command)
        if isCmd {
            switch keyPress.key {
            case .upArrow: control.send(key: .volumeUp); return .handled
            case .downArrow: control.send(key: .volumeDown); return .handled
            case .leftArrow: control.send(key: .mediaPrevious); return .handled
            case .rightArrow: control.send(key: .mediaNext); return .handled
            case KeyEquivalent("m"): control.send(key: .volumeMute); return .handled
            case KeyEquivalent("h"): control.send(key: .home); return .handled
            case KeyEquivalent("p"): control.send(key: .power); return .handled
            case KeyEquivalent("1"): return launchShortcut(at: 0)
            case KeyEquivalent("2"): return launchShortcut(at: 1)
            case KeyEquivalent("3"): return launchShortcut(at: 2)
            case KeyEquivalent("4"): return launchShortcut(at: 3)
            default: return .ignored
            }
        }
        switch keyPress.key {
        case .upArrow: control.send(key: .dpadUp); return .handled
        case .downArrow: control.send(key: .dpadDown); return .handled
        case .leftArrow: control.send(key: .dpadLeft); return .handled
        case .rightArrow: control.send(key: .dpadRight); return .handled
        case .return, .space: control.send(key: .dpadCenter); return .handled
        case .escape, .delete: control.send(key: .back); return .handled
        default: return .ignored
        }
    }

    private func launchShortcut(at index: Int) -> KeyPress.Result {
        let visible = shortcutsStore.shortcuts.prefix(4)
        guard index < visible.count else { return .ignored }
        control.launch(appLink: visible[visible.index(visible.startIndex, offsetBy: index)].link)
        return .handled
    }

    private func roundButton(_ systemImage: String, label: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                if let label {
                    Text(label).font(.caption2)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.bordered)
    }

    // MARK: - Actions

    private func startPairing(with tv: DiscoveredTV) {
        pairingTarget = tv
        enteredCode = ""
        pairing.start(tv: tv, clientName: clientName)
    }

    private func resetPairing() {
        pairing.cancel()
        control.disconnect()
        pairingTarget = nil
        enteredCode = ""
    }

    private func forgetCurrentTV() {
        let host = lastPairedHost
        control.disconnect()
        pairing.cancel()
        if !host.isEmpty {
            ClientIdentityStore.reset(forHost: host)
        }
        lastPairedHost = ""
        lastPairedTVName = ""
        pairingTarget = nil
        enteredCode = ""
    }
}

private struct CircularDPad: View {
    let onPress: (AndroidKeyCode) -> Void

    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.05))
            Circle().stroke(Color.white.opacity(0.10), lineWidth: 1)

            quadrant(.dpadUp).rotationEffect(.degrees(0))
            quadrant(.dpadDown).rotationEffect(.degrees(180))
            quadrant(.dpadLeft).rotationEffect(.degrees(-90))
            quadrant(.dpadRight).rotationEffect(.degrees(90))

            Button { onPress(.dpadCenter) } label: {
                Text("OK")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 74, height: 74)
                    .background(Circle().fill(Color.accentColor))
            }
            .buttonStyle(.plain)
        }
    }

    private func quadrant(_ key: AndroidKeyCode) -> some View {
        Button { onPress(key) } label: {
            ZStack {
                // Outer wedge area for hit testing
                Wedge()
                    .fill(Color.white.opacity(0.001))
                Image(systemName: "chevron.up")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.75))
                    .offset(y: -70)
            }
        }
        .buttonStyle(.plain)
    }
}

private struct Wedge: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: center)
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(-135),
            endAngle: .degrees(-45),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

#Preview {
    ContentView()
}
