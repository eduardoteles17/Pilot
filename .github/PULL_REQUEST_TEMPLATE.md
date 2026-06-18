## What this changes

(One-paragraph summary.)

## Why

(Link the relevant issue, design spec section, or describe the motivation.)

## Test plan

- [ ] `cd PilotKit && swift test`
- [ ] `xcodebuild test -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS'`
- [ ] Manual checks (if UI-touching): _(list them)_

## Checklist

- [ ] Tests cover the change
- [ ] `swift format --in-place --recursive PilotKit/Sources Pilot` run
- [ ] `CHANGELOG.md` updated under `[Unreleased]`
