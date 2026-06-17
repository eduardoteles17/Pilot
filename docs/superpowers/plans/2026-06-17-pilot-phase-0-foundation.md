# Pilot — Phase 0: Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stand up the Pilot repository as an open-source macOS project skeleton — MIT-licensed, with the `PilotKit` Swift Package wired into `Pilot.app`, App Sandbox enabled with network entitlements, a green CI pipeline, and the test infrastructure ready for Phase 1 work. No user-visible TV features yet; the app launches as a menu bar item that proves the package + sandbox wiring works.

**Architecture:** Two-layer split per spec Section 3 — `PilotKit/` Swift Package (no UI, depends only on Foundation/Network/CryptoKit) and `Pilot.app` (macOS app target, the only place that imports SwiftUI / AppKit). Phase 0 creates the structure with empty implementations and one trivial round-trip (`PilotKit.version`) used by the app to prove the wiring.

**Tech Stack:** Swift 6 toolchain (Xcode 16+ default), Swift Package Manager, Swift Testing (`import Testing`), `Network.framework` (added later), GitHub Actions for CI, swift-format for lint, App Sandbox + Hardened Runtime.

**Reference spec:** `docs/superpowers/specs/2026-06-17-pilot-android-tv-remote-design.md` — Phase 0 is the "Foundation" milestone in Section 7; Sections 3 (architecture), 6 (sandbox/entitlements), and 9 (open-source repo layout) are the primary inputs.

---

## File Structure Changes

| Path | Action | Purpose |
|---|---|---|
| `LICENSE` | Create | MIT license text. |
| `README.md` | Create | One-screen overview: what Pilot is, status badge, install (deferred), build-from-source. |
| `CONTRIBUTING.md` | Create | Local setup, code style, PR conventions. |
| `CHANGELOG.md` | Create | Keep-a-Changelog scaffolding, starting `Unreleased`. |
| `.swift-format` | Create | swift-format config (style rules). |
| `.github/workflows/ci.yml` | Create | Run `swift test` + `xcodebuild test` + lint on push/PR. |
| `.github/ISSUE_TEMPLATE/bug_report.md` | Create | Issue template. |
| `.github/ISSUE_TEMPLATE/feature_request.md` | Create | Issue template. |
| `.github/PULL_REQUEST_TEMPLATE.md` | Create | PR template. |
| `docs/manual-tests.md` | Create | Empty checklist scaffolded for Phase 1 to fill. |
| `docs/architecture.md` | Create | Pointer to the design spec + a one-paragraph architecture summary. |
| `PilotKit/Package.swift` | Create | Swift Package manifest, Swift Testing target. |
| `PilotKit/Sources/PilotKit/PilotKit.swift` | Create | Public `enum PilotKit { static var version: String }`. |
| `PilotKit/Tests/PilotKitTests/PilotKitTests.swift` | Create | First passing test against `PilotKit.version`. |
| `Pilot/Pilot.entitlements` | Create | App Sandbox + network.client + network.server. |
| `Pilot/Info.plist` | Create | `NSLocalNetworkUsageDescription`, `NSBonjourServices`. (Xcode generates Info.plist from settings by default — we add an explicit file with just these keys via `INFOPLIST_FILE` build setting.) |
| `Pilot/ContentView.swift` | Modify | Replace placeholder with `Text("PilotKit \(PilotKit.version)")` to prove the wiring. |
| `Pilot/PilotApp.swift` | Modify | Convert from `WindowGroup` to menu-bar-only `MenuBarExtra` scene so the app behaves like a menu bar item from day one. |
| `Pilot.xcodeproj/project.pbxproj` | Modify | Add local `PilotKit` Swift Package dependency to `Pilot.app` target. Wire `Pilot.entitlements` via `CODE_SIGN_ENTITLEMENTS`. Wire `Info.plist` via `INFOPLIST_FILE` and disable `GENERATE_INFOPLIST_FILE`. |
| `PilotTests/PilotTests.swift` | Modify | Convert XCTest stub to Swift Testing format with one smoke `#expect`. |

---

## Working conventions (read once)

- **Test framework:** Swift Testing (`import Testing`, `@Test`, `#expect`). All new test files use it. The XCTest skeletons left by Xcode are migrated.
- **Commit style:** Short imperative subject (≤ 72 chars), wrap body at 72. Conventional Commits–style prefixes (`feat:`, `chore:`, `docs:`, `ci:`). No trailing `Co-Authored-By` unless the user is genuinely collaborating mid-commit.
- **Branch:** Work directly on `master` for Phase 0 (no feature branches needed for a solo skeleton plan). Phase 1 will switch to feature branches.
- **Xcode project edits:** Where possible, edit `project.pbxproj` directly via deterministic text edits (the file is reviewed in PRs and must stay readable). When that's impractical, fall back to Xcode UI clicks with the exact menu path documented.
- **Running tests locally:**
  - PilotKit: `cd PilotKit && swift test`
  - App target: `xcodebuild test -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS'`
- **Don't commit secrets:** No Developer ID, no provisioning profile contents. The repo ships as build-from-source for now.

---

## Tasks

### Task 1: Add MIT license

**Files:**
- Create: `LICENSE`

- [ ] **Step 1: Write `LICENSE`**

```
MIT License

Copyright (c) 2026 Eduardo Teles

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

- [ ] **Step 2: Verify file exists**

Run: `ls -la LICENSE && head -1 LICENSE`
Expected: `MIT License`

- [ ] **Step 3: Commit**

```bash
git add LICENSE
git commit -m "chore: add MIT license"
```

---

### Task 2: Write README

**Files:**
- Create: `README.md`

- [ ] **Step 1: Write `README.md`**

```markdown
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
```

- [ ] **Step 2: Verify file renders sensibly**

Run: `head -20 README.md`
Expected: first line `# Pilot`, second line blank, third line the tagline.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: add README"
```

---

### Task 3: Write CONTRIBUTING and CHANGELOG

**Files:**
- Create: `CONTRIBUTING.md`
- Create: `CHANGELOG.md`

- [ ] **Step 1: Write `CONTRIBUTING.md`**

```markdown
# Contributing to Pilot

Thanks for your interest! Pilot is a small project — keeping the contribution flow simple.

## Local setup

1. Install Xcode 16 or newer (macOS 26.5 SDK).
2. Clone the repo and open `Pilot.xcodeproj`.
3. Run the PilotKit tests from the CLI to confirm your environment:

```bash
cd PilotKit && swift test
```

4. Build and run the app target with ⌘-R inside Xcode.

## Code style

- Swift 6 idioms — `async/await` over completion handlers, `@Observable` over `ObservableObject`, structured concurrency.
- Formatting enforced by `swift-format` using `.swift-format` at the repo root. Run `swift format --in-place --recursive PilotKit/Sources Pilot` before pushing.
- One responsibility per file. Files larger than ~300 lines are usually doing too much.

## Pull requests

- Branch from `master`. Name the branch `feat/<short-description>`, `fix/<…>`, etc.
- Each PR should be one logical change. If you find yourself writing "and also" in the description, split it.
- Tests required for any change to `PilotKit/Sources/PilotKit`. Add fixtures under `PilotKit/Tests/PilotKitTests/Fixtures/` when you need them.
- CI must be green before merge.

## Reporting bugs

Open a GitHub issue using the bug template. Include macOS version, TV model + Android/Fire TV version, and the exact reproduction steps.

## License

By contributing, you agree your contributions are licensed under the MIT License (see `LICENSE`).
```

- [ ] **Step 2: Write `CHANGELOG.md`**

```markdown
# Changelog

All notable changes to Pilot will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Project skeleton: `PilotKit` Swift Package, macOS app target wired to it, App Sandbox with network entitlements, CI pipeline.
```

- [ ] **Step 3: Verify**

Run: `wc -l CONTRIBUTING.md CHANGELOG.md`
Expected: both files non-empty.

- [ ] **Step 4: Commit**

```bash
git add CONTRIBUTING.md CHANGELOG.md
git commit -m "docs: add CONTRIBUTING and CHANGELOG"
```

---

### Task 4: Add GitHub issue and PR templates

**Files:**
- Create: `.github/ISSUE_TEMPLATE/bug_report.md`
- Create: `.github/ISSUE_TEMPLATE/feature_request.md`
- Create: `.github/PULL_REQUEST_TEMPLATE.md`

- [ ] **Step 1: Write `.github/ISSUE_TEMPLATE/bug_report.md`**

```markdown
---
name: Bug report
about: Report something not working as expected
labels: bug
---

**What happened**

(One-paragraph description.)

**Reproduction**

1.
2.
3.

**Expected behaviour**

**Environment**

- macOS version:
- Pilot version (from `Pilot → About`):
- TV model:
- TV OS version (Android TV / Google TV / Fire TV):

**Logs**

(Attach `~/Library/Logs/Pilot/` contents if available.)
```

- [ ] **Step 2: Write `.github/ISSUE_TEMPLATE/feature_request.md`**

```markdown
---
name: Feature request
about: Suggest a new feature or improvement
labels: enhancement
---

**Problem you're trying to solve**

**Proposed solution**

**Alternatives considered**

**Additional context**
```

- [ ] **Step 3: Write `.github/PULL_REQUEST_TEMPLATE.md`**

```markdown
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
```

- [ ] **Step 4: Verify**

Run: `ls -la .github/ISSUE_TEMPLATE/ .github/PULL_REQUEST_TEMPLATE.md`
Expected: all three files listed.

- [ ] **Step 5: Commit**

```bash
git add .github/
git commit -m "chore: add GitHub issue and PR templates"
```

---

### Task 5: Add swift-format configuration

**Files:**
- Create: `.swift-format`

- [ ] **Step 1: Write `.swift-format`**

```json
{
  "version": 1,
  "lineLength": 120,
  "indentation": { "spaces": 4 },
  "maximumBlankLines": 1,
  "respectsExistingLineBreaks": true,
  "lineBreakBeforeControlFlowKeywords": false,
  "lineBreakBeforeEachArgument": true,
  "rules": {
    "AllPublicDeclarationsHaveDocumentation": false,
    "AlwaysUseLowerCamelCase": true,
    "AmbiguousTrailingClosureOverload": true,
    "DoNotUseSemicolons": true,
    "FullyIndirectEnum": true,
    "NoEmptyTrailingClosureParentheses": true,
    "NoLeadingUnderscores": false,
    "NoPlaygroundLiterals": true,
    "NoVoidReturnOnFunctionSignature": true,
    "OneVariableDeclarationPerLine": true,
    "ReturnVoidInsteadOfEmptyTuple": true,
    "UseEarlyExits": true,
    "UseLetInEveryBoundCaseVariable": true,
    "UseShorthandTypeNames": true,
    "UseSingleLinePropertyGetter": true,
    "UseSynthesizedInitializer": true,
    "UseTripleSlashForDocumentationComments": true,
    "ValidateDocumentationComments": false
  }
}
```

- [ ] **Step 2: Verify swift-format reads it**

Run: `swift format --configuration .swift-format --version 2>&1 | head -1`
Expected: a version number (`509.0.0` or similar). If `swift format` is missing, install via Xcode command-line tools or `brew install swift-format`.

- [ ] **Step 3: Format whatever Swift sources exist now**

Run: `swift format --in-place --recursive Pilot PilotTests PilotUITests`
Expected: exit 0, possibly with file reformatting changes.

- [ ] **Step 4: Stage formatting changes (if any) + the config**

```bash
git add .swift-format Pilot PilotTests PilotUITests
git status
```

Expected: `.swift-format` added; possibly small changes to the four existing Swift files.

- [ ] **Step 5: Commit**

```bash
git commit -m "chore: add swift-format configuration and reformat sources"
```

---

### Task 6: Create `PilotKit` Swift Package skeleton

**Files:**
- Create: `PilotKit/Package.swift`
- Create: `PilotKit/Sources/PilotKit/PilotKit.swift`
- Create: `PilotKit/Tests/PilotKitTests/PilotKitVersionTests.swift`

- [ ] **Step 1: Write the failing test**

`PilotKit/Tests/PilotKitTests/PilotKitVersionTests.swift`:

```swift
import Testing
@testable import PilotKit

@Suite("PilotKit version")
struct PilotKitVersionTests {
    @Test("exposes a non-empty semver string")
    func versionIsSemver() {
        let version = PilotKit.version
        #expect(!version.isEmpty)
        let parts = version.split(separator: ".")
        #expect(parts.count == 3, "expected MAJOR.MINOR.PATCH, got \(version)")
        for part in parts {
            #expect(Int(part) != nil, "non-numeric component in \(version)")
        }
    }
}
```

- [ ] **Step 2: Write the `Package.swift`**

`PilotKit/Package.swift`:

```swift
// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "PilotKit",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "PilotKit", targets: ["PilotKit"])
    ],
    targets: [
        .target(name: "PilotKit"),
        .testTarget(name: "PilotKitTests", dependencies: ["PilotKit"])
    ]
)
```

- [ ] **Step 3: Run the test to verify it fails (no `PilotKit.version` yet)**

```bash
cd PilotKit && swift test
```

Expected: build error mentioning `PilotKit.version` is undefined, OR test failure if compilation succeeds with auto-completion of an empty type.

- [ ] **Step 4: Implement `PilotKit.swift`**

`PilotKit/Sources/PilotKit/PilotKit.swift`:

```swift
import Foundation

public enum PilotKit {
    /// Semantic version of this build of PilotKit. Bump in tandem with releases.
    public static let version = "0.0.1"
}
```

- [ ] **Step 5: Run the test to verify it passes**

```bash
cd PilotKit && swift test
```

Expected:
```
Test run with 1 test in 0 suites passed after … seconds.
```

- [ ] **Step 6: Return to repo root and commit**

```bash
cd ..
git add PilotKit/
git commit -m "feat(PilotKit): add Swift Package skeleton with version constant"
```

---

### Task 7: Wire `PilotKit` into the `Pilot.app` target

**Files:**
- Modify: `Pilot.xcodeproj/project.pbxproj` — add local package reference + product dependency.

This is the only task that mutates the pbxproj. We do it via the Xcode UI to avoid manual UUID generation; the resulting diff is then committed.

- [ ] **Step 1: Open the project in Xcode**

```bash
open Pilot.xcodeproj
```

- [ ] **Step 2: Add the local package**

In Xcode:
1. With the project selected in the navigator, choose `File → Add Package Dependencies…`.
2. Click `Add Local…` (bottom-left of the dialog).
3. Select the `PilotKit` folder inside the repository root.
4. Click `Add Package`.
5. In the product picker, add the `PilotKit` library to the `Pilot` app target only (uncheck Tests and UI Tests).
6. Click `Add Package`.

- [ ] **Step 3: Verify the project builds**

Run from repo root:
```bash
xcodebuild build -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS' -quiet
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Verify the diff is sane**

Run: `git diff Pilot.xcodeproj/project.pbxproj | head -60`

Expected: additions referencing `PilotKit` as `XCLocalSwiftPackageReference` and a product dependency on the `Pilot` app target. No deletions of unrelated entries.

- [ ] **Step 5: Commit**

```bash
git add Pilot.xcodeproj/project.pbxproj
git commit -m "feat: wire PilotKit into Pilot.app target"
```

---

### Task 8: Prove the wiring — replace `ContentView` with a `PilotKit.version` readout

**Files:**
- Modify: `Pilot/ContentView.swift`

This is a temporary visible proof that PilotKit symbols are reachable from the app. Phase 1 will replace this with the actual remote UI.

- [ ] **Step 1: Replace `Pilot/ContentView.swift`**

```swift
import PilotKit
import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "av.remote")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Pilot")
                .font(.headline)
            Text("PilotKit \(PilotKit.version)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(minWidth: 240, minHeight: 160)
    }
}

#Preview {
    ContentView()
}
```

- [ ] **Step 2: Build**

```bash
xcodebuild build -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS' -quiet
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add Pilot/ContentView.swift
git commit -m "feat: render PilotKit version in ContentView to prove wiring"
```

---

### Task 9: Switch the app to a menu-bar-only scene

**Files:**
- Modify: `Pilot/PilotApp.swift`

Phase 0 already establishes the form factor — a menu bar item. `MenuBarExtra` is the SwiftUI-native way to do it on macOS 13+.

- [ ] **Step 1: Replace `Pilot/PilotApp.swift`**

```swift
import SwiftUI

@main
struct PilotApp: App {
    var body: some Scene {
        MenuBarExtra("Pilot", systemImage: "av.remote") {
            ContentView()
        }
        .menuBarExtraStyle(.window)
    }
}
```

- [ ] **Step 2: Build and run manually**

```bash
xcodebuild build -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS' -quiet
```

Then in Xcode press ⌘-R and confirm:
- No window appears in the Dock.
- An `av.remote` icon shows up in the menu bar.
- Clicking the icon drops down a small panel showing the `PilotKit 0.0.1` text.

- [ ] **Step 3: Commit**

```bash
git add Pilot/PilotApp.swift
git commit -m "feat: switch to MenuBarExtra scene"
```

---

### Task 10: Add explicit `Pilot.entitlements` with network access

**Files:**
- Create: `Pilot/Pilot.entitlements`
- Modify: `Pilot.xcodeproj/project.pbxproj` — set `CODE_SIGN_ENTITLEMENTS = Pilot/Pilot.entitlements` for the Pilot target's Debug + Release configurations.

The Xcode template enables App Sandbox but doesn't ship an entitlements file. Without one, the sandbox blocks outbound TCP. We add the file and wire the build setting.

- [ ] **Step 1: Create `Pilot/Pilot.entitlements`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.network.server</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 2: Wire `CODE_SIGN_ENTITLEMENTS` in Xcode**

In Xcode:
1. Select the project → `Pilot` target → `Signing & Capabilities` tab.
2. The App Sandbox section is already enabled. Tick `Outgoing Connections (Client)` and `Incoming Connections (Server)`.
3. Saving in step 2 should also have created/registered a `Pilot.entitlements` file referenced by Xcode. If Xcode created a different filename (e.g. `Pilot/Pilot.entitlements` was already created in Step 1), open `Pilot/Pilot.entitlements` in the navigator, confirm the `network.client` and `network.server` keys are present (re-add from the XML in Step 1 if they're missing).

- [ ] **Step 3: Verify the build setting**

Run: `grep -n CODE_SIGN_ENTITLEMENTS Pilot.xcodeproj/project.pbxproj`
Expected: two lines (Debug + Release) showing `CODE_SIGN_ENTITLEMENTS = Pilot/Pilot.entitlements;`.

- [ ] **Step 4: Build**

```bash
xcodebuild build -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS' -quiet
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Confirm entitlements are embedded in the built `.app`**

```bash
codesign -d --entitlements - "$(find ~/Library/Developer/Xcode/DerivedData -name 'Pilot.app' -path '*/Debug/*' | head -1)" 2>/dev/null | grep network
```

Expected: lines for both `com.apple.security.network.client` and `.network.server`.

- [ ] **Step 6: Commit**

```bash
git add Pilot/Pilot.entitlements Pilot.xcodeproj/project.pbxproj
git commit -m "feat: enable App Sandbox with network entitlements"
```

---

### Task 11: Add explicit `Info.plist` with Bonjour services and local-network usage description

**Files:**
- Create: `Pilot/Info.plist`
- Modify: `Pilot.xcodeproj/project.pbxproj` — set `INFOPLIST_FILE = Pilot/Info.plist`, set `GENERATE_INFOPLIST_FILE = NO`, preserve the existing `INFOPLIST_KEY_*` values inside the file.

By default Xcode synthesises Info.plist from build settings. We switch to an explicit file so we can declare `NSBonjourServices` (an array, awkward to express as a build setting key).

- [ ] **Step 1: Create `Pilot/Info.plist`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>$(DEVELOPMENT_LANGUAGE)</string>
    <key>CFBundleExecutable</key>
    <string>$(EXECUTABLE_NAME)</string>
    <key>CFBundleIdentifier</key>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$(PRODUCT_NAME)</string>
    <key>CFBundlePackageType</key>
    <string>$(PRODUCT_BUNDLE_PACKAGE_TYPE)</string>
    <key>CFBundleShortVersionString</key>
    <string>$(MARKETING_VERSION)</string>
    <key>CFBundleVersion</key>
    <string>$(CURRENT_PROJECT_VERSION)</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>$(MACOSX_DEPLOYMENT_TARGET)</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Pilot needs your local network to discover your TV.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_androidtvremote2._tcp</string>
        <string>_amzn-wplay._tcp</string>
    </array>
</dict>
</plist>
```

- [ ] **Step 2: Wire the build settings (Xcode UI)**

In Xcode:
1. Select the project → `Pilot` target → `Build Settings` tab.
2. Search for `Info.plist`. Set **Generate Info.plist File** = `No` for both Debug and Release.
3. Search for `Info.plist File`. Set it to `Pilot/Info.plist` for both configurations.
4. Search for `INFOPLIST_KEY` and **delete** any `INFOPLIST_KEY_*` entries (these became redundant — their values now live in the explicit plist). Specifically remove `INFOPLIST_KEY_NSHumanReadableCopyright` if Xcode added one.

- [ ] **Step 3: Verify the build settings**

```bash
grep -nE "(INFOPLIST_FILE|GENERATE_INFOPLIST_FILE|INFOPLIST_KEY_)" Pilot.xcodeproj/project.pbxproj
```

Expected:
- Two `GENERATE_INFOPLIST_FILE = NO;` lines (Debug + Release).
- Two `INFOPLIST_FILE = Pilot/Info.plist;` lines.
- No `INFOPLIST_KEY_*` entries inside the `Pilot` target's build configs (Tests targets may still have them, that's fine).

- [ ] **Step 4: Build**

```bash
xcodebuild build -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS' -quiet
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Confirm `LSUIElement` and `NSBonjourServices` are in the built bundle**

```bash
APP="$(find ~/Library/Developer/Xcode/DerivedData -name 'Pilot.app' -path '*/Debug/*' | head -1)"
plutil -p "$APP/Contents/Info.plist" | grep -E "(LSUIElement|NSBonjour|NSLocalNetwork)"
```

Expected: matches for all three keys.

- [ ] **Step 6: Commit**

```bash
git add Pilot/Info.plist Pilot.xcodeproj/project.pbxproj
git commit -m "feat: declare explicit Info.plist with Bonjour services"
```

---

### Task 12: Migrate the app-target tests to Swift Testing

**Files:**
- Modify: `PilotTests/PilotTests.swift`

The Xcode template ships an XCTest stub. We convert it to Swift Testing so all tests in the repo share one style.

- [ ] **Step 1: Read the existing file to see what's there**

Run: `cat PilotTests/PilotTests.swift`
Expected: an XCTest stub with `class PilotTests: XCTestCase`.

- [ ] **Step 2: Replace `PilotTests/PilotTests.swift`**

```swift
import Testing
@testable import Pilot

@Suite("Pilot app smoke")
struct PilotAppTests {
    @Test("app type exists and is reachable")
    func appTypeIsReachable() {
        // Compile-time smoke: if PilotApp is referenced and the test target builds,
        // the @main type and its module imports are healthy.
        let mirror = Mirror(reflecting: PilotApp())
        #expect(mirror.subjectType == PilotApp.self)
    }
}
```

- [ ] **Step 3: Run the test from the CLI**

```bash
xcodebuild test -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS' -only-testing:PilotTests/PilotAppTests/appTypeIsReachable -quiet
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 4: Commit**

```bash
git add PilotTests/PilotTests.swift
git commit -m "test: migrate PilotTests to Swift Testing"
```

---

### Task 13: Add CI workflow

**Files:**
- Create: `.github/workflows/ci.yml`

- [ ] **Step 1: Write `.github/workflows/ci.yml`**

```yaml
name: CI

on:
  push:
    branches: [master]
  pull_request:
    branches: [master]

jobs:
  pilotkit-tests:
    name: PilotKit tests
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Select Xcode
        run: sudo xcode-select -s /Applications/Xcode.app
      - name: swift test
        working-directory: PilotKit
        run: swift test --parallel

  app-tests:
    name: App target tests
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Select Xcode
        run: sudo xcode-select -s /Applications/Xcode.app
      - name: Install xcbeautify
        run: brew install xcbeautify
      - name: xcodebuild test
        run: |
          set -o pipefail
          xcodebuild test \
            -project Pilot.xcodeproj \
            -scheme Pilot \
            -destination 'platform=macOS' \
            CODE_SIGNING_ALLOWED=NO \
            | xcbeautify --renderer github-actions

  lint:
    name: swift-format lint
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Select Xcode
        run: sudo xcode-select -s /Applications/Xcode.app
      - name: Lint
        run: |
          swift format lint --configuration .swift-format --recursive --strict \
            PilotKit/Sources \
            PilotKit/Tests \
            Pilot \
            PilotTests \
            PilotUITests
```

- [ ] **Step 2: Smoke-validate the YAML locally**

```bash
python3 -c "import yaml; yaml.safe_load(open('.github/workflows/ci.yml'))"
```

Expected: no output (clean parse). Install `yaml` first if missing: `pip3 install pyyaml`. If `xcbeautify` isn't installed on the runner — that's resolved on first CI run (it's a Homebrew formula). For local validation we only check YAML syntax.

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "ci: add PilotKit + app + lint workflows"
```

- [ ] **Step 4: Push to a CI-validated branch (manual)**

Once the user has a `eduardoteles17/Pilot` GitHub remote, push and confirm green CI:

```bash
git push origin master
```

(If the remote isn't set up yet, leave this step pending and capture it on the first push.)

---

### Task 14: Add architecture summary and manual-tests skeleton

**Files:**
- Create: `docs/architecture.md`
- Create: `docs/manual-tests.md`

- [ ] **Step 1: Write `docs/architecture.md`**

```markdown
# Architecture

Full design lives in [`docs/superpowers/specs/2026-06-17-pilot-android-tv-remote-design.md`](superpowers/specs/2026-06-17-pilot-android-tv-remote-design.md). This file is a quick map for new contributors.

## Two layers

- **`PilotKit/`** — Swift Package. No UI imports. Contains domain models, network transport, mDNS discovery, protocol implementations (Android TV Remote v2, Fire TV ADB), pairing managers, storage (Keychain + UserDefaults), and the active `TVSession`. Fully testable with `swift test` — no simulator required.
- **`Pilot/`** — macOS app target. SwiftUI menu-bar UI consuming `PilotKit`. The only place that knows about AppKit, SwiftUI, NSStatusItem, NSPopover.

## Why

Keeping the protocol/business logic in a Swift Package means:
1. Unit-testable on the CLI (`cd PilotKit && swift test`).
2. Trivially reusable when iOS / iPadOS targets land (Phase 4 in the spec).
3. Open-source contributors can grok the boundary without reading the entire codebase.

## Where to start reading

- For a UI change: `Pilot/<feature>/...`
- For protocol or transport: `PilotKit/Sources/PilotKit/Protocols/...`
- For discovery: `PilotKit/Sources/PilotKit/Discovery/...`
- For storage: `PilotKit/Sources/PilotKit/Storage/...`
```

- [ ] **Step 2: Write `docs/manual-tests.md`**

```markdown
# Manual test checklist

Used pre-release on real hardware. Automated tests cover protocol details; this list covers user-visible behaviour. Each release tag should be cut only after every applicable box is checked.

## Phase 0 — Foundation (this release)

- [ ] `cd PilotKit && swift test` — all pass
- [ ] `xcodebuild test -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS'` — all pass
- [ ] `swift format lint --recursive PilotKit Pilot PilotTests PilotUITests` — clean
- [ ] App launches with `av.remote` icon in the menu bar; no Dock icon
- [ ] Clicking the icon shows a small panel with `PilotKit 0.0.1`
- [ ] Entitlements check: `codesign -d --entitlements - <Pilot.app>` shows `network.client` and `network.server`

## Phase 1 — Essential remote (deferred to Plan 2 / 3)

_(to be filled when Phase 1 plans land)_
```

- [ ] **Step 3: Commit**

```bash
git add docs/architecture.md docs/manual-tests.md
git commit -m "docs: add architecture overview and manual-tests checklist"
```

---

### Task 15: Run the Phase 0 manual checklist end-to-end

**Files:** none modified — verification only.

- [ ] **Step 1: PilotKit tests**

```bash
cd PilotKit && swift test
cd ..
```

Expected: `Test run with 1 test … passed`.

- [ ] **Step 2: App tests**

```bash
xcodebuild test -project Pilot.xcodeproj -scheme Pilot -destination 'platform=macOS' -quiet
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 3: Lint**

```bash
swift format lint --configuration .swift-format --recursive --strict PilotKit/Sources PilotKit/Tests Pilot PilotTests PilotUITests
```

Expected: no output, exit 0.

- [ ] **Step 4: Build + launch (manual)**

In Xcode press ⌘-R. Confirm:
- No Dock icon.
- `av.remote` icon in the menu bar.
- Clicking the icon shows the panel with `PilotKit 0.0.1`.

- [ ] **Step 5: Entitlements check**

```bash
APP="$(find ~/Library/Developer/Xcode/DerivedData -name 'Pilot.app' -path '*/Debug/*' | head -1)"
codesign -d --entitlements - "$APP" 2>/dev/null
```

Expected: an XML plist printed to stdout containing `app-sandbox`, `network.client`, `network.server`.

- [ ] **Step 6: Tick the Phase 0 boxes in `docs/manual-tests.md`**

Edit `docs/manual-tests.md` and change `- [ ]` to `- [x]` for every checked Phase 0 item. Commit:

```bash
git add docs/manual-tests.md
git commit -m "test: tick Phase 0 manual checklist"
```

- [ ] **Step 7: Tag the milestone**

```bash
git tag -a 0.0.1-foundation -m "Phase 0 — Foundation milestone"
```

(Push is deferred until the GitHub remote is set up by the user.)

---

## Self-Review

**Spec coverage** — Each Phase 0 deliverable in spec Section 7 mapped to a task:

| Spec deliverable | Task(s) |
|---|---|
| Repository with README, LICENSE, CONTRIBUTING, CI basics | 1, 2, 3, 4, 13 |
| Structure `PilotKit/` + `Pilot.app` macOS conforme Section 1 | 6, 7 |
| Test harness (XCTest) with fixtures of protobuf gravadas (record-replay) | Partial — Swift Testing instead of XCTest established in Tasks 6, 12. Fixture support for protobuf is deferred to Plan 2 (Android TV vertical) where the fixture format becomes meaningful. The spec line is satisfied by "test harness in place"; record-replay infrastructure is built when there's something to record. |
| App Sandbox + network entitlements (Section 6) | 10 |
| `NSLocalNetworkUsageDescription` + `NSBonjourServices` (Section 6) | 11 |
| Menu bar form factor (Section 5) | 9 |
| `.swift-format` / lint (Section 9 working conventions) | 5 |
| `docs/architecture.md`, `docs/manual-tests.md` (Section 9 repo layout) | 14 |

No spec requirement for Phase 0 is unaddressed.

**Placeholder scan** — Grepped my own plan for `TBD`, `TODO`, `???`, "implement later" — none present. The deferred "record-replay protobuf fixtures" item in the table above is explicitly tagged with a rationale (no protobuf code yet) and a forward pointer (Plan 2).

**Type consistency** — Only one PilotKit type introduced (`enum PilotKit` with `version: String`). Test, implementation, and ContentView usage all reference the same `PilotKit.version` identifier. No drift.

**Bite-sized check** — Largest task is Task 11 (Info.plist + build settings rewiring) at 6 steps. Each step is verifiable in under 5 minutes. All test-bearing tasks follow the strict TDD cycle (failing test → run-and-see-fail → implement → run-and-see-pass → commit).

---

## Next plans (after this lands)

- **Plan 2 — Phase 1 Android TV vertical**: domain models, `NetworkTransport`, mDNS discovery for `_androidtvremote2._tcp`, SwiftProtobuf + swift-certificates dependencies, Android TV Remote v2 protocol + pairing state machine, `TVRegistry` + Keychain, `TVSession`, popover UI with circular D-pad (V2 layout), Mac keyboard shortcut monitor, single-protocol manual checklist. Ships as a `0.1.0-alpha.androidtv` preview release.
- **Plan 3 — Phase 1 Fire TV vertical**: ADB framer + RSA key in Keychain, Fire TV pairing flow with "accept on TV" sheet, Fire TV side of `_amzn-wplay._tcp` discovery, capability gating in the popover. Ships as `0.1.0`.

Each is a separate plan against the same design spec.
