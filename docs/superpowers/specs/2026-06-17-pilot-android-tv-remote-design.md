# Pilot — Android TV / Google TV / Fire TV remote (macOS)

**Status:** Draft for review
**Date:** 2026-06-17
**Author:** Eduardo Teles
**Scope:** Initial design (macOS); iOS / iPadOS deferred to a future spec, but architectural decisions here keep that door open.

---

## 1. Goals

Pilot is an open-source desktop remote control for Android TV, Google TV, and Amazon Fire TV devices on the local network. Primary surface is **macOS** (menu bar app); iOS and iPadOS targets will reuse the same core library in a later phase.

### Success criteria for v1 (Phase 1 — "0.1 release")

- Discover Android TV / Google TV / Fire TV devices on the LAN automatically (mDNS).
- Pair with a discovered TV through its protocol's native flow (6-digit code for Android TV; on-screen "Allow USB debugging?" prompt for Fire TV).
- Persist pairing credentials securely (Keychain) so subsequent launches connect without re-pairing.
- Send the everyday-use commands: D-pad, OK, back, home, volume +/− / mute, play / pause / skip, power.
- Use Mac keyboard as a remote when the popover is focused.
- Look and feel like a native, polished macOS menu-bar app.

### Non-goals (v1)

- Sending text input to the TV (Phase 2).
- App shortcut launchers in the popover (Phase 2).
- Voice search (Phase 3).
- iOS / iPadOS apps (Phase 4, separate spec).
- Mac App Store distribution (post-1.0, optional).
- Mass-market polish / marketing site (post-0.1).

---

## 2. Target devices and protocols

| Device family | Examples | Protocol | Discovery |
|---|---|---|---|
| Android TV | Sony Bravia, TCL, Hisense, NVIDIA Shield | Android TV Remote v2 (TLS + protobuf, port 6466 control / 6467 pairing) | Bonjour `_androidtvremote2._tcp` |
| Google TV | Chromecast with Google TV, newer TCL / Sony | Same as Android TV (same protocol) | Same as Android TV |
| Fire TV | Fire TV Stick, Fire TV Cube | ADB-over-TCP (port 5555) | Bonjour `_amzn-wplay._tcp` + open-port check on 5555 |

Two protocols are required. They share the same **abstract interface** (`TVRemoteProtocol`) but have very different transports and pairing UX.

### Protocol capability matrix

| Capability | Android TV v2 | Fire TV ADB |
|---|---|---|
| D-pad / OK / back / home | ✓ | ✓ (via key events) |
| Volume / mute | ✓ | ✓ |
| Power on (from off) | Partial (WoL / wake-on-cast where supported) | ✗ (ADB can't wake from off) |
| Power off / sleep | ✓ | ✓ |
| Play / pause / skip | ✓ | ✓ |
| Text input | ✓ (input event channel) | ✓ (`adb shell input text`) |
| App launch by package | ✓ (`start_application`) | ✓ (`am start -n …`) |
| Voice / mic streaming | ✓ (Opus over the TLS channel) | ✗ (no clean path via ADB) |

Each protocol exposes its `capabilities` so the UI can hide or grey out unsupported buttons.

---

## 3. Architecture

```
Pilot/                          (repository root)
├── PilotKit/                   (Swift Package, no UI, fully testable)
│   ├── Sources/PilotKit/
│   │   ├── Domain/             # TV, RemoteKey, Capability, App, PairedTV
│   │   ├── Discovery/          # NWBrowser-based Bonjour discovery, AsyncStream<DiscoveredTV>
│   │   ├── Pairing/            # Pairing protocol + per-protocol PairingManager
│   │   ├── Protocols/
│   │   │   ├── TVRemoteProtocol.swift   # Abstract interface
│   │   │   ├── AndroidTVRemoteV2/       # TLS + protobuf (.proto compiled with SwiftProtobuf)
│   │   │   └── FireTVADB/               # ADB wire-format implementation
│   │   ├── Storage/            # TVRegistry (UserDefaults + Keychain wrapper)
│   │   ├── Session/            # TVSession — stateful active connection, @Observable
│   │   └── Transport/          # NetworkTransport protocol + Network.framework impl
│   └── Tests/PilotKitTests/    # XCTest, no simulator required
│
├── Pilot/                      (macOS app target — UI + glue)
│   ├── App/                    # PilotApp.swift, AppDelegate (NSStatusItem hosting)
│   ├── MenuBar/                # Status item + popover host (NSPopover)
│   ├── Remote/                 # SwiftUI views — circular D-pad, media strip, secondary row
│   ├── Pairing/                # Pairing sheet flow
│   ├── Settings/               # Settings scene (TVs / Shortcuts / Apps / Advanced tabs)
│   └── Input/                  # KeyboardShortcutMonitor (Mac keys → TV keys)
│
└── docs/                       # README, CONTRIBUTING, architecture, protocols/, manual-tests
```

### Key boundaries

- **`PilotKit` never imports SwiftUI or AppKit.** It depends only on Foundation, Network, CryptoKit, and SwiftProtobuf (only inside the `AndroidTVRemoteV2` subfolder). This is what enables iOS reuse later and unit-testing without a simulator.
- **The app target never speaks protobuf, ADB wire format, mDNS records, or Keychain queries directly.** It depends only on the high-level `PilotKit` API.
- **`TVRemoteProtocol` is the only contract between UI and protocol implementations.** Adding a third protocol later (e.g. Roku, LG webOS) is a matter of writing a new implementation under `Protocols/`.

### Core types (sketch)

```swift
public protocol TVRemoteProtocol: Sendable {
    var capabilities: Set<Capability> { get }
    func connect(to tv: PairedTV) async throws -> TVConnection
}

public protocol TVConnection: Sendable {
    func send(_ key: RemoteKey) async throws
    func send(text: String) async throws        // throws .unsupported when not capable
    func launch(app: TVApp) async throws
    func volume(_ change: VolumeChange) async throws
    func power(_ action: PowerAction) async throws
    func voice() -> AsyncThrowingStream<VoiceState, Error>   // Phase 3
    func disconnect() async
}

@Observable
public final class TVSession {
    public private(set) var state: SessionState         // .idle | .connecting | .connected(TV) | .disconnected(reason)
    public func activate(_ tv: PairedTV) async
    public func send(_ key: RemoteKey) async
    // … wraps the active TVConnection, handles reconnect-on-drop
}
```

---

## 4. Discovery and pairing

### Discovery

`DiscoveryService` runs **two `NWBrowser` instances in parallel**:

1. `_androidtvremote2._tcp` — discovers Android TV / Google TV. Reads TXT records for friendly name.
2. `_amzn-wplay._tcp` — discovers Fire TV. Then opens a connect-only probe to port 5555 to confirm ADB is enabled (some Fire TVs advertise the service even without ADB on).

Both feed a unified `AsyncStream<DiscoveredTV>`. The stream emits add / update / remove events. The UI deduplicates by `(host, protocol)` and applies a 30 s timeout to remove stale TVs.

### Pairing — Android TV Remote v2

1. App generates an X.509 self-signed certificate + private key (per pairing, stored in Keychain).
2. Opens a TLS connection to `:6467` using that certificate as the client cert. TV presents its own server cert — captured and stored after pairing succeeds (used for pinning on reconnect).
3. Exchanges protobuf messages: `PairingRequest` → `PairingOption` → `PairingConfiguration`.
4. TV displays a **6-digit code**. App prompts the user.
5. User types the code. App computes the HMAC challenge (last 4 digits → SHA-256 over both certs) and sends `PairingSecret`.
6. TV confirms. Cert is authorized for future connections on `:6466`.

### Pairing — Fire TV ADB

1. App informs the user that **Developer Options → ADB Debugging** must be enabled on the Fire TV (one-time setup with instructions in the UI).
2. App generates an RSA-2048 keypair (one shared keypair for all Fire TVs paired by this Mac), stored in Keychain.
3. Opens TCP to `:5555`, sends `CNXN` handshake with our public key fingerprint.
4. Fire TV displays "Allow USB debugging from this computer?". User accepts.
5. Public key is whitelisted on the TV. Future connections succeed without prompt.

### Pairing interface

```swift
public protocol Pairing {
    func start(with discovered: DiscoveredTV) -> AsyncStream<PairingEvent>
    func submit(code: String) async throws
    func cancel()
}

public enum PairingEvent {
    case connecting
    case awaitingCode          // Android TV: prompt for 6 digits
    case awaitingTVPrompt      // Fire TV: tell user to accept on TV
    case paired(PairedTV)
    case failed(PairingError)
}

public enum PairingError: Error {
    case timeout
    case wrongCode(remainingAttempts: Int)
    case userRefusedOnTV
    case incompatibleProtocolVersion
    case networkDropped
    case adbDisabled            // Fire TV
}
```

Each `PairingEvent` maps to a screen state, so the SwiftUI sheet observes the stream and renders accordingly.

### Reconnection

On reconnect, if the TV's cert (Android TV) or ADB host record (Fire TV) differs from what was stored:

```
Error: "TV credentials changed. The TV may have been reset or another device
is using the same IP. Re-pair?"
```

The user can re-pair (re-using the existing entry, replacing the cert) or remove the TV from the registry.

---

## 5. UI on macOS

### Surfaces

| Surface | Type | Purpose |
|---|---|---|
| Menu bar icon | `NSStatusItem` | Always visible. Click toggles the popover. Right-click shows quick menu (switch active TV, open Settings, quit). |
| Remote popover | `NSPopover` ≈ 320 × 480 px | Primary control surface. Layout per Section 5.2. |
| Pairing sheet | Sheet inside popover or modal window | Multi-step flow per Section 4. |
| Settings window | `Settings` scene (⌘,) | Tabs: TVs, Shortcuts, Apps, Advanced. |
| Onboarding | First-launch overlay (Phase 2) | 3 short slides. |

### Popover layout (chosen during brainstorming)

Design **C revisited** with circular D-pad **V2** (four-quadrant ring):

```
┌─────────────────────────────────┐
│ Sala — Sony Bravia      ● live  │  ← header: TV name + connection status
├─────────────────────────────────┤
│                                 │
│          ╭───────╮              │
│         ╱   ▲    ╲              │
│        │  ◀ OK ▶  │             │  ← circular D-pad, ring divided in 4 quadrants
│         ╲   ▼    ╱              │     OK is the centered solid circle
│          ╰───────╯              │
│                                 │
│  [ vol − ] [ 🔇 ] [ vol + ]     │
│  [  ⏮  ] [ ⏯ ] [  ⏭  ]         │
│                                 │
│  ↩ back   ⌂ home   🎤   📺 apps │  ← secondary row (Phase 1: 🎤 disabled, 📺 hidden)
└─────────────────────────────────┘
```

- Header shows the **active** TV's name and a coloured dot (green = connected, yellow = connecting, red = unreachable). Clicking the name opens a quick switcher to other paired TVs.
- D-pad ring: a single SwiftUI shape divided visually into 4 quadrants (hairline divisors at the diagonals). Each quadrant is a hit target. Hover / press states fill the quadrant with a subtle highlight.
- Capability gating: if the active TV's protocol doesn't support a button (e.g. voice on Fire TV), the button is hidden (Phase 2 onwards) or disabled.

When no TV is active (no paired TVs, or selected TV is unreachable), the popover shows a list of paired and discovered TVs instead of the remote.

### Pairing sheet flow

1. **Pick a TV** — list of discovered TVs (animated, updates live as `DiscoveryService` emits).
2. **Connecting…** — spinner.
3. **Enter code** (Android TV) — 6-digit input, large monospace. **Or** **Accept on TV** (Fire TV) — animated instruction with TV-shaped illustration.
4. **Success** — editable nickname field, then closes.

### Mac keyboard as remote (Phase 1)

When the popover has key focus, a `KeyboardShortcutMonitor` (using `NSEvent.addLocalMonitorForEvents(matching: .keyDown)`) maps keys to remote actions:

| Key | Action |
|---|---|
| ↑ ↓ ← → | D-pad |
| Enter / Space | OK |
| Esc / Delete | Back |
| ⌘H | Home |
| ⌘↑ / ⌘↓ | Volume +/− |
| ⌘M | Mute |
| ⌘P | Power |
| ⌘L | Voice / search (added in Phase 3) |
| ⌘1 / ⌘2 / ⌘3 | Pinned apps 1/2/3 (added in Phase 2) |
| Printable characters | Text input (added in Phase 2) |

Phase 1 ships only the rows without a phase note. Phase-marked rows are silent / unmapped until their phase. All shortcuts become customisable in Settings → Shortcuts in Phase 2.

### Global hotkey (Phase 2)

Default `⌥Space` (configurable) toggles the popover from any app. Implementation via `NSEvent.addGlobalMonitorForEvents` + `RegisterEventHotKey` for the global handler — prefer Carbon `RegisterEventHotKey` for reliability, wrapped in a thin Swift facade in `Input/`.

---

## 6. Storage and security

### What is stored where

| Data | Storage | Sensitivity |
|---|---|---|
| Android TV client cert + private key (one per paired TV) | Keychain (`kSecClassKey` + `kSecClassCertificate`) | High — never exported |
| Android TV server cert (pinned per TV) | Keychain (`kSecClassCertificate`) | Low — used for pinning |
| Fire TV ADB RSA keypair (shared across all Fire TVs) | Keychain | High |
| `[PairedTV]` registry — id, nickname, last known host, MAC, capabilities | `UserDefaults` (Codable JSON) | Low |
| User preferences — pinned apps, custom shortcuts, hotkey, default TV | `UserDefaults` | Low |
| Active TV id | `UserDefaults` | Low |
| Diagnostic logs (opt-in) | `~/Library/Logs/Pilot/` via `os.Logger` | Sanitized — never logs keystrokes, voice, or cert material |

### Entitlements and Info.plist

App Sandbox **enabled from day one**:

- `com.apple.security.network.client` — outbound TCP/TLS to TVs.
- `com.apple.security.network.server` — required for full mDNS responder behaviour on some networks.
- `NSLocalNetworkUsageDescription` — clear prompt text: "Pilot needs your local network to discover your TV."
- `NSBonjourServices` — array containing `_androidtvremote2._tcp` and `_amzn-wplay._tcp`.
- Phase 3: `com.apple.security.device.audio-input` + `NSMicrophoneUsageDescription`.

ATS configured to allow local-network IPs (necessary for home LAN with no public hostnames).

### Protocol security notes

- **Android TV v2**: TLS-protected end-to-end. Cert pinning of the TV's cert on reconnect detects MITM and TV resets equally.
- **Fire TV ADB**: ADB-over-TCP is **not encrypted** by default. Authentication is by asymmetric key, so an attacker on the LAN can't impersonate a paired device — but can passively observe key events sent to that TV. The README will explicitly state: "ADB-over-TCP traffic is not encrypted. Use Pilot on a trusted home network only." Acceptable for v1; out of scope to wrap in TLS.
- Code signing + notarization for every distributed build (see Section 8).

---

## 7. Phasing

Each phase is a **shippable release**.

### Phase 0 — Foundation (no user-facing feature)

- Repo skeleton: README, LICENSE (MIT), CONTRIBUTING, CHANGELOG, `.github/` templates.
- `PilotKit/` Swift Package created with module skeletons (empty implementations + protocols).
- `Pilot.app` target wired to consume `PilotKit`.
- CI: GitHub Actions running `swift test` on `PilotKit` and `xcodebuild test` on the app, plus lint.
- Test harness with record-replay fixture support.

### Phase 1 — "0.1 release" (essential remote)

- mDNS discovery for both protocols.
- Pairing for both protocols.
- `TVSession` with auto-reconnect.
- D-pad / OK / back / home / volume / mute / play-pause-skip / power.
- Mac keyboard mapping (default bindings only).
- Menu bar app with the chosen popover layout.
- Settings window with TVs tab only (manage paired, rename, forget).
- Single active TV; multiple paired TVs listed but switched via quick menu.
- Unit tests covering protobuf parsing, ADB framing, pairing state machine, registry round-trip.

### Phase 2 — "0.2 release" (text, apps, polish)

- Text input over both protocols.
- App launchers (YouTube, Netflix, Disney+) — configurable per TV.
- First-launch onboarding (3 slides).
- Configurable global hotkey.
- Multi-TV switcher inside the popover.
- Settings tabs: Shortcuts, Apps.

### Phase 3 — "0.3 release" (voice)

- Mic capture via `AVAudioEngine`.
- Opus encoder integration (evaluate: `libopus` C interop via SwiftPM target, or pure-Swift Opus implementation if mature enough).
- Voice frame streaming via the existing Android TV Remote v2 TLS channel.
- Hold-to-talk button in the popover.
- Voice gated by capability — invisible / disabled for Fire TV.

### Phase 4 — iOS / iPadOS (separate spec)

- New app targets reusing `PilotKit` unchanged.
- Native touch-first UI per platform.
- This spec does not detail Phase 4; the architectural goal is that **`PilotKit` requires zero changes** when Phase 4 starts.

---

## 8. Testing strategy

### Layers

1. **Unit (PilotKitTests)** — pure Swift, no network, no simulator.
   - Protobuf parser: record-replay fixtures in `Tests/PilotKitTests/Fixtures/AndroidTV/`.
   - ADB framer: `CNXN` / `OPEN` / `WRTE` / `CLSE` packetisation + checksum.
   - Pairing state machines: every transition exercised with mocked events.
   - `TVRegistry`: Codable round-trip, dedup, schema migration when fields change.
   - Capability resolver.
2. **Integration with mocked transport (PilotKitTests)** — same suite, injecting a `NetworkTransport` mock that returns pre-recorded byte sequences. Covers reconnection, timeouts, cert rotation, code retries, mid-handshake drops.
3. **App smoke (PilotTests)** — app launches, status item appears; SwiftUI view snapshots for popover components with mocked `TVSession`.
4. **Manual checklist (`docs/manual-tests.md`)** — pre-release tests against real hardware. Required before tagging a release.

### CI

GitHub Actions (`macos-latest` runner, free tier):
- `swift test` against `PilotKit` (fast, runs on every push).
- `xcodebuild test` against the app target (runs on PRs to `main`).
- `swift-format --lint` (or SwiftLint if more configurable).
- No real-TV testing in CI; that's the manual checklist's job.

### Cultural rule

If a bug ships without a regression test, **the fix must include the test before the code change**.

---

## 9. Distribution and open source

### License

**MIT.** Short, permissive, no patent grant (acceptable for the threat model), maximally compatible with future App Store distribution.

### Repository structure

```
README.md         — screenshot, features, install (Homebrew + DMG), how it works in 30 s
LICENSE           — MIT
CONTRIBUTING.md   — local setup, PR conventions, code of conduct
CHANGELOG.md      — Keep a Changelog format, semver
docs/
  architecture.md       — Section 3 diagram + module responsibilities
  protocols/
    android-tv-v2.md    — our understanding of the protocol (referenced reverse-engineering work)
    fire-tv-adb.md      — same
  manual-tests.md       — pre-release checklist
  superpowers/specs/    — design specs (this file)
.github/
  workflows/
    ci.yml              — build + test
    release.yml         — triggered on tag, builds DMG, notarizes, attaches to release
  ISSUE_TEMPLATE/
  PULL_REQUEST_TEMPLATE.md
```

### Distribution channels

| Channel | Phase introduced | Notes |
|---|---|---|
| GitHub Releases | 0.1 | Signed + notarized DMG attached. Source of truth. |
| Homebrew Cask | 0.1 | `brew install --cask pilot` (or another name pending availability). PR to `homebrew-cask` after first stable release. |
| GitHub Pages site | 0.2+ | Screenshot, download buttons, Homebrew snippet. |
| Mac App Store | Post-1.0, optional | $99/year + Apple review + sandbox constraints. Defer until traction justifies it. |

### Code signing and notarization

Targeting **signed + notarized DMG** from 0.1. Apple Developer Program enrolment ($99/year) is a prerequisite. If not enrolled at 0.1 release time, an unsigned fallback path is documented in the README (user Ctrl-clicks → Open) and unblocks shipping; the path forward remains signed builds.

`release.yml` workflow:

1. `xcodebuild archive` on tag push.
2. Create DMG (`create-dmg` CLI).
3. `notarytool submit … --wait`.
4. `stapler staple` the DMG.
5. `gh release create` and upload the DMG.

### Versioning

SemVer. `0.1.0`, `0.2.0`, `1.0.0`. Tagging triggers `release.yml`.

### Governance

Single maintainer to start. `main` is protected, PRs require one review (the maintainer). No RFC process. Issue templates exist for bug / feature; triage is best-effort. When a regular second contributor emerges, governance is formalised in a follow-up doc.

### Telemetry

**None.** No phone-home, opt-in or opt-out. If usage metrics ever matter, the decision will be revisited as its own design discussion.

---

## 10. Open questions to resolve during planning

These are choices that can be deferred to the implementation plan without invalidating the design:

1. **Protobuf compilation**: SwiftProtobuf (Google) vs. a hand-rolled subset. SwiftProtobuf is the obvious default; flagged because the Android TV v2 `.proto` files come from reverse-engineering and aren't a stable Google product.
2. **App Sandbox vs. Hardened Runtime only**: sandboxing forces the network entitlements above but is strictly safer. Default to **sandboxed** unless a concrete blocker emerges.
3. **Whether to integrate `swift-log` or rely solely on `os.Logger`**: `os.Logger` is fine for v1 and ties into Console.app naturally.
4. **Opus library choice (Phase 3 only)**: defer until Phase 3 planning.
5. **`brew install --cask` name availability**: check before announcing.

None of these block writing the implementation plan for Phase 0 + Phase 1.

---

## 11. Out of scope (explicitly)

- iOS / iPadOS targets (Phase 4 spec).
- Roku, LG webOS, Samsung Tizen, or any non-Android-TV / non-Fire-TV platform.
- Cloud sync of paired TVs across Macs.
- Multi-user / shared profiles.
- Streaming media / casting from the Mac to the TV.
- Customising the popover layout beyond pinned apps and shortcut keys.
- A widget, Control Center module, or Touch Bar UI.
