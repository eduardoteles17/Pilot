# Pilot

> Open-source desktop remote control for Android TV, Google TV, and Fire TV. Lives in your macOS menu bar.

**Status:** Pre-alpha — Phase 0 (foundation only). No TV control yet. See [`docs/superpowers/specs/2026-06-17-pilot-android-tv-remote-design.md`](docs/superpowers/specs/2026-06-17-pilot-android-tv-remote-design.md) for the full design.

## Build from source

Requires macOS 26.5+, Xcode 16+, command-line tools.

```bash
git clone https://github.com/eduardoteles17/Pilot.git
cd Pilot
open Pilot.xcodeproj
# Cmd-R to build and run
```

## Project layout

- `PilotKit/` — Swift Package with all non-UI logic (protocols, discovery, pairing, storage). Testable without a simulator.
- `Pilot/` — macOS app target (SwiftUI menu-bar UI; depends on `PilotKit`).
- `PilotTests/`, `PilotUITests/` — app-level tests.
- `docs/` — architecture, manual test checklist, design specs.

## License

MIT — see [`LICENSE`](LICENSE).
