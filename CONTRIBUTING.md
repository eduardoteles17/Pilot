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
