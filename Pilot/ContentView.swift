import PilotKit
import SwiftUI

struct ContentView: View {
    @State private var discovery = DiscoveryService()
    @State private var pairing = AndroidTVPairingService()
    @State private var control = AndroidTVControlService()
    @State private var pairingTarget: DiscoveredTV?
    @State private var enteredCode: String = ""
    @State private var addingNewTV: Bool = false
    @Environment(AppShortcutsStore.self) private var shortcutsStore
    @Environment(PairedTVsStore.self) private var pairedStore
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
            Divider().opacity(0.6)
            currentBody
        }
        .padding(16)
        .frame(width: 320)
        .background(.ultraThinMaterial)
        .onAppear {
            discovery.start()
            if let active = pairedStore.active, case .idle = control.state {
                control.connect(host: active.host)
            }
        }
        .onDisappear { discovery.stop() }
        .onChange(of: pairing.state) { _, newState in
            if case .paired = newState, let host = pairing.pairedHost {
                let name = pairingTarget?.name ?? "TV"
                pairedStore.upsert(host: host, name: name)
                addingNewTV = false
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(1500))
                    control.connect(host: host)
                }
            }
        }
    }

    @State private var pulse = false

    private var header: some View {
        HStack(spacing: 8) {
            PilotLogo(foreground: .accentColor, size: 14)
            tvSwitcher
            Spacer()
            menuButton
            statusBadge
        }
        .frame(height: 22)
    }

    @ViewBuilder
    private var currentBody: some View {
        if addingNewTV {
            discoveryPicker
        } else if case .ready = control.state {
            remoteUI
        } else if let target = pairingTarget {
            pairingFlow(for: target)
        } else if pairedStore.tvs.isEmpty && discovery.tvs.isEmpty {
            emptyState
        } else if pairedStore.tvs.isEmpty {
            tvList
        } else {
            idleConnectedTVView
        }
    }

    @ViewBuilder
    private var tvSwitcher: some View {
        if pairedStore.tvs.isEmpty {
            Text("Pilot")
                .font(.system(.headline, design: .rounded).weight(.semibold))
        } else {
            Menu {
                ForEach(pairedStore.tvs) { tv in
                    Button {
                        switchTo(tv: tv)
                    } label: {
                        Label {
                            Text(tv.name)
                        } icon: {
                            if pairedStore.activeID == tv.host {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Button("Adicionar outra TV…") { startAddingTV() }
            } label: {
                HStack(spacing: 3) {
                    Text(pairedStore.active?.name ?? "Pilot")
                        .font(.system(.headline, design: .rounded).weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var menuButton: some View {
        Menu {
            Button("Atalhos de apps…") { openWindow(id: "shortcuts") }
            if let active = pairedStore.active {
                Divider()
                Button("Esquecer “\(active.name)”") { forgetTV(active) }
            }
            Divider()
            Button("Sair do Pilot") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: true)
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch (control.state, discovery.state) {
        case (.ready, _):
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6, height: 6)
                    .shadow(color: Color.green.opacity(0.6), radius: pulse ? 4 : 1)
                    .scaleEffect(pulse ? 1.15 : 1.0)
                    .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
                Text("conectado")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.green)
            }
            .onAppear { pulse = true }
        case (.connecting, _), (.handshaking, _):
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("conectando…").font(.caption2).foregroundStyle(.secondary)
            }
        case (_, .browsing):
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("procurando…").font(.caption2).foregroundStyle(.secondary)
            }
        case (_, .failed(let message)):
            Text(message).font(.caption2).foregroundStyle(.red).lineLimit(1)
        default:
            Text("idle").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(.regularMaterial)
                    .frame(width: 88, height: 88)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
                Image(systemName: "tv.slash")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.secondary)
            }
            Text("Nenhuma TV encontrada")
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary)
            Text("Verifique se a TV está ligada\ne na mesma rede Wi-Fi.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var tvList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("TVS ENCONTRADAS")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.tertiary)
            VStack(spacing: 6) {
                ForEach(discovery.tvs) { tv in
                    HoverButton(action: { startPairing(with: tv) }) { hovering, _ in
                        HStack(spacing: 10) {
                            Image(systemName: "tv")
                                .font(.system(size: 16))
                                .foregroundStyle(.tint)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tv.name).font(.callout.weight(.medium))
                                Text("Android TV").font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(.regularMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.primary.opacity(hovering ? 0.06 : 0.0))
                                )
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(hovering ? 0.10 : 0.06), lineWidth: 0.5)
                        )
                    }
                }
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
                    HoverButton(action: { control.launch(appLink: shortcut.link) }) { hovering, _ in
                        AppChip(shortcut: shortcut)
                            .frame(height: 38)
                            .frame(maxWidth: .infinity)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(Color.white.opacity(hovering ? 0.28 : 0.10), lineWidth: 0.5)
                            )
                            .shadow(color: shortcut.color.opacity(hovering ? 0.45 : 0.0), radius: hovering ? 8 : 0, y: 2)
                    }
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
        HoverButton(action: action) { hovering, pressed in
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                if let label {
                    Text(label).font(.caption2)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 38)
            .foregroundStyle(pressed ? Color.white : Color.primary.opacity(hovering ? 1.0 : 0.85))
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(.regularMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(pressed
                                  ? Color.accentColor.opacity(0.85)
                                  : Color.primary.opacity(hovering ? 0.06 : 0.0))
                    )
            }
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.primary.opacity(hovering ? 0.10 : 0.06), lineWidth: 0.5)
            )
        }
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
        addingNewTV = false
    }

    private func forgetTV(_ tv: PairedTV) {
        control.disconnect()
        pairing.cancel()
        ClientIdentityStore.reset(forHost: tv.host)
        pairedStore.remove(host: tv.host)
        pairingTarget = nil
        enteredCode = ""
        if let next = pairedStore.active {
            // Connect to the new active TV (if there's still one left).
            control.connect(host: next.host)
        }
    }

    private func switchTo(tv: PairedTV) {
        guard pairedStore.activeID != tv.host || control.state != .ready else { return }
        control.disconnect()
        pairedStore.setActive(tv.host)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            control.connect(host: tv.host)
        }
    }

    private func startAddingTV() {
        control.disconnect()
        pairing.cancel()
        pairingTarget = nil
        enteredCode = ""
        addingNewTV = true
    }

    @ViewBuilder
    private var idleConnectedTVView: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(.regularMaterial).frame(width: 88, height: 88)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
                Image(systemName: "tv")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.tint)
            }
            VStack(spacing: 2) {
                Text(pairedStore.active?.name ?? "Sua TV")
                    .font(.callout.weight(.medium))
                Text("Tentando reconectar…")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ProgressView().controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .onAppear {
            if let active = pairedStore.active, case .idle = control.state {
                control.connect(host: active.host)
            }
        }
    }

    @ViewBuilder
    private var discoveryPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Button { addingNewTV = false } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.borderless)
                Text("Adicionar TV")
                    .font(.system(.callout, design: .rounded).weight(.semibold))
                Spacer()
            }
            if discovery.tvs.isEmpty {
                emptyState
            } else {
                tvList
            }
        }
    }
}

/// Tactile button that exposes hover + pressed state to its label builder so
/// every control in the popover can give consistent feedback on macOS.
private struct HoverButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: (_ hovering: Bool, _ pressed: Bool) -> Label

    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        Button(action: action) {
            label(hovering, pressed)
                .scaleEffect(pressed ? 0.97 : 1.0)
                .animation(.spring(response: 0.18, dampingFraction: 0.6), value: pressed)
                .animation(.easeOut(duration: 0.12), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressed = true }
                .onEnded { _ in pressed = false }
        )
    }
}

private struct CircularDPad: View {
    let onPress: (AndroidKeyCode) -> Void

    @State private var hoveredQuadrant: AndroidKeyCode?
    @State private var pressedQuadrant: AndroidKeyCode?
    @State private var okPressed: Bool = false

    var body: some View {
        ZStack {
            // Translucent ring matching the rest of the popover's Liquid Glass.
            Circle()
                .fill(.regularMaterial)
                .overlay(
                    Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                )

            DPadChip(key: .dpadUp, symbol: "chevron.up", state: chipState(.dpadUp), onPress: onPress)
                .offset(y: -66)
            DPadChip(key: .dpadRight, symbol: "chevron.right", state: chipState(.dpadRight), onPress: onPress)
                .offset(x: 66)
            DPadChip(key: .dpadDown, symbol: "chevron.down", state: chipState(.dpadDown), onPress: onPress)
                .offset(y: 66)
            DPadChip(key: .dpadLeft, symbol: "chevron.left", state: chipState(.dpadLeft), onPress: onPress)
                .offset(x: -66)

            // OK button — gradient fill with subtle press shrink.
            Button { onPress(.dpadCenter) } label: {
                Text("OK")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 80, height: 80)
                    .background(
                        Circle().fill(
                            LinearGradient(
                                colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                    )
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.5))
                    .shadow(color: Color.accentColor.opacity(0.45), radius: okPressed ? 2 : 8, y: okPressed ? 1 : 3)
                    .scaleEffect(okPressed ? 0.94 : 1.0)
                    .animation(.spring(response: 0.18, dampingFraction: 0.55), value: okPressed)
            }
            .buttonStyle(.plain)
            .contentShape(Circle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in okPressed = true }
                    .onEnded { _ in okPressed = false }
            )
        }
    }

    private func chipState(_ key: AndroidKeyCode) -> DPadChip.State {
        if pressedQuadrant == key { return .pressed }
        if hoveredQuadrant == key { return .hovered }
        return .idle
    }
}

/// Standalone circular hit target for one direction of the D-pad. Each chip
/// has its own bounded Circle hit area so hover and press never bleed into
/// adjacent directions, regardless of how the parent positions it.
private struct DPadChip: View {
    enum State { case idle, hovered, pressed }
    let key: AndroidKeyCode
    let symbol: String
    let state: State
    let onPress: (AndroidKeyCode) -> Void

    @SwiftUI.State private var hovering = false
    @SwiftUI.State private var pressed = false

    var body: some View {
        let resolved: State = pressed ? .pressed : (hovering ? .hovered : state)
        return ZStack {
            // Smaller visible halo so hover doesn't look like a second OK button,
            // but the surrounding frame stays generous for an easy hit.
            Circle()
                .fill(
                    resolved == .pressed ? Color.accentColor.opacity(0.95)
                    : (resolved == .hovered ? Color.primary.opacity(0.10) : Color.clear)
                )
                .frame(width: 40, height: 40)
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(
                    resolved == .pressed ? Color.white :
                    Color.primary.opacity(resolved == .hovered ? 0.95 : 0.65)
                )
        }
        .frame(width: 56, height: 56)
        .contentShape(Circle())
        .scaleEffect(pressed ? 0.92 : 1.0)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.spring(response: 0.18, dampingFraction: 0.6), value: pressed)
        .onHover { hovering = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressed = true }
                .onEnded { _ in
                    pressed = false
                    onPress(key)
                }
        )
    }
}

private struct DiagonalDividers: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let s = r / 2.squareRoot()
        var path = Path()
        // NW–SE diagonal
        path.move(to: CGPoint(x: c.x - s, y: c.y - s))
        path.addLine(to: CGPoint(x: c.x + s, y: c.y + s))
        // NE–SW diagonal
        path.move(to: CGPoint(x: c.x + s, y: c.y - s))
        path.addLine(to: CGPoint(x: c.x - s, y: c.y + s))
        return path
    }
}

/// A 90° wedge slice of a circle, centred in the bounding rect, pointing
/// toward `direction` (0° = up, 90° = right, 180° = down, 270° = left).
/// `innerRadius` carves out the centre so the four quadrants don't overlap
/// at the shared origin (which would cause every wedge to receive hover
/// events when the cursor sat anywhere near the middle).
private struct Wedge: Shape {
    var direction: Angle
    var innerRadius: CGFloat = 48

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let mid = direction.radians - .pi / 2
        let start = mid - .pi / 4
        let end = mid + .pi / 4

        let outerStart = CGPoint(
            x: center.x + cos(start) * outer,
            y: center.y + sin(start) * outer
        )

        var path = Path()
        path.move(to: outerStart)
        path.addArc(
            center: center,
            radius: outer,
            startAngle: .radians(start),
            endAngle: .radians(end),
            clockwise: true
        )
        path.addLine(to: CGPoint(
            x: center.x + cos(end) * innerRadius,
            y: center.y + sin(end) * innerRadius
        ))
        path.addArc(
            center: center,
            radius: innerRadius,
            startAngle: .radians(end),
            endAngle: .radians(start),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

#Preview {
    ContentView()
}
