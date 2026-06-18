# Pilot

> Open-source macOS menu bar remote for Android TV / Google TV / Chromecast with Google TV.

Pilot lives in your menu bar. Click it, pick a TV, and you get a D-pad, volume, transport, and four launcher chips for your favourite apps — driven entirely by keyboard if you prefer.

<p align="center">
  <img src="Pilot/Assets.xcassets/AppIcon.appiconset/icon_256.png" width="128" alt="Pilot app icon" />
</p>

## Features

- **Bonjour discovery** — finds every Android TV / Google TV on your Wi-Fi (`_androidtvremote2._tcp`).
- **First-class pairing** — full polo handshake, 6-character code entry, RSA-2048 client cert stored in the data-protection keychain. No password prompt on relaunch.
- **Multi-TV** — pair as many as you want, switch between them from the header menu, forget one without touching the others.
- **D-pad, volume, transport** — the classic remote layout, rendered with Liquid Glass materials so it looks native in light *and* dark mode.
- **App launcher chips** — up to four shortcuts (Netflix, YouTube, Disney+, anything with a deep-link URL) with colour and icon pickers, drag-to-reorder.
- **Full keyboard control** — arrows + ⏎ for the D-pad, ⌫ for back, ⌘↑/↓ for volume, ⌘1‒⌘4 for the app chips, ⌘M / ⌘H / ⌘P for mute / home / power, ⌘Q to quit.
- **Real app icon** — generated in SwiftUI, sliced to every macOS asset slot from 16px to 1024px.

## Requirements

- macOS 26.5+ (Tahoe)
- Xcode 26+ (Swift 6)
- An Android TV / Google TV / Chromecast with Google TV on the same Wi-Fi as your Mac

## Build & run

```bash
git clone https://github.com/eduardoteles17/Pilot.git
cd Pilot
open Pilot.xcodeproj
# ⌘R to build and run, or use the Release-install one-liner below
```

### Install to /Applications

```bash
xcodebuild -project Pilot.xcodeproj -scheme Pilot -configuration Release \
    -destination 'platform=macOS' -derivedDataPath /tmp/pilot-release build
cp -R /tmp/pilot-release/Build/Products/Release/Pilot.app /Applications/
open /Applications/Pilot.app
```

The build is signed with your local Apple Development cert — it will run on your machine but is not yet notarized for distribution.

### Regenerate the app icon

```bash
swift scripts/generate-app-icon.swift
```

Edit `AppIconView` inside the script and rerun — it'll re-slice every PNG and rewrite `Contents.json`.

## Project layout

```
Pilot/                 macOS app target — SwiftUI views, stores, AppIcon assets
PilotKit/              Swift Package: protocol, discovery, pairing, control
  Sources/PilotKit/
    Discovery/         NWBrowser-based Bonjour
    AndroidTV/         polo (pair) + atvremote (control) + protobuf coding
PilotTests/            unit tests
PilotUITests/          app-level UI tests
scripts/               one-off tools (icon generator)
docs/                  design specs, manual test checklist
```

`PilotKit` is a plain Swift Package — no UIKit, no SwiftUI, no Xcode-only assumptions. It compiles for macOS today and will compile for iOS / iPadOS when Phase 4 lands.

## How it talks to the TV

1. **Discovery** — `NWBrowser` listens for `_androidtvremote2._tcp` and surfaces every responder with name + host.
2. **Pairing (`polo`, port 6467)** — TLS with a self-signed RSA-2048 client cert. The protocol is a varint-length-prefixed protobuf stream: `Configuration` → `Options` → `Secret`. The 6-character code shown on the TV ties the two sides together.
3. **Control (`atvremote`, port 6466)** — same cert, persistent TLS. Key presses are `RemoteKeyInject` messages; app launches use `RemoteStartIntent` with a deep-link URI. TCP_NODELAY is set so key sends feel instant.
4. **Identity** — RSA private key in the data-protection keychain (`kSecUseDataProtectionKeychain: true`), DER-encoded cert in UserDefaults. Survives relaunches without re-pairing or a password prompt.

Protobuf is hand-rolled (`PilotKit/Sources/PilotKit/AndroidTV/ProtoCoding.swift`) — no SwiftProtobuf dependency, no codegen step.

## Keyboard shortcuts

| Action                  | Shortcut          |
|-------------------------|-------------------|
| D-pad up / down / left / right | ↑ ↓ ← →    |
| OK                      | ⏎ or space        |
| Back                    | ⌫ or esc          |
| Volume up / down        | ⌘↑ / ⌘↓           |
| Volume mute             | ⌘M                |
| Media prev / next       | ⌘← / ⌘→           |
| Home                    | ⌘H                |
| Power                   | ⌘P                |
| App chips 1‒4           | ⌘1 ⌘2 ⌘3 ⌘4       |
| Quit Pilot              | ⌘Q                |

## Known limitations

- **Text input** — only digits and DEL work on Chromecast with Google TV. Letter injection is silently dropped by the firmware; we confirmed this against the Python `androidtvremote2` reference library, so it's not a Pilot bug.
- **Distribution** — no notarized Developer ID build yet. To run on someone else's Mac they'd have to right-click → Open the first time.

## License

MIT — see [`LICENSE`](LICENSE).
