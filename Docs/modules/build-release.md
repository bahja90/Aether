# Build, configuration and release boundaries

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

Swift tools 5.10, macOS 14+, no external Swift packages. Xcode and direct SwiftPM app packaging use bundle ID com.bahja90.aether, but have different sandbox entitlements. AppResources resolves both bundle layouts. Test builds are arm64/ad-hoc signed; production signing is separate.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: Package.swift, AetherEngine.xcodeproj/, Packaging/, .github/workflows/, VERSION, VERSIONING.md.

SwiftPM Aether executable/tests; Xcode AetherEngine scheme; release-version.py --check (read-only) versus --next (mutates metadata).

## Dependencies

All modules depend on correct resources, privacy manifest, plists and included source files. Content preparation requires optional Pillow/ffmpeg/ffprobe tooling; these are not app runtime dependencies.

## Gotchas

No pipeline execution is authorized by this document. Since 9 December 2026 ([release process](../RELEASE_PROCESS.md)): community-validation runs a Linux job (versions + App Store compliance) on PRs into develop and main, and its macOS job only by manual dispatch; appstore-archive and macos-build are manual only; playback-tests was removed. Automated tests run on the owner's Mac with `Packaging/preflight.sh`. Draft PRs can trigger workflows. A docs-only no-CI task uses a skip-ci head commit. Signing/notarization script submits externally.

## Change together

If adding Swift files/resources, check both SwiftPM and explicit Xcode project membership. If releasing under separate approval, advance version/build together and validate matching app/source artifacts, icon and privacy resources. Keep docs-only work free of version bumps. Read ../CONTEXT_AUDIT.md before using historical release checklists.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.

## Configuration inventory (names only)

- Signing: `AETHER_SIGN_IDENTITY` environment variable; script arguments identify input app, output folder and Keychain notarization profile. No credentials are needed for unsigned local builds.
- Layout capture: `AETHER_LAYOUT_CAPTURE_DIRECTORY`, `AETHER_TEST_LIBRARY_PATH`, `AETHER_STORE_SCREENSHOTS` (SwiftPM build only).
- Responsiveness smoke probe: `AETHER_SMOKE_HEARTBEAT` (SwiftPM build only).
- App Store target: `SWIFT_ACTIVE_COMPILATION_CONDITIONS` adds `APPSTORE`, which compiles the capture and smoke hooks out. Never add hidden, remote-switched or environment-switched behaviour to that target (App Review guideline 5.6).
- CI-provided/generated: `AETHER_VERSION`, `AETHER_BUILD`, `GITHUB_ENV`, `GITHUB_SHA`.
- Plist/configuration: `CFBundleIdentifier`, `CFBundleShortVersionString`, `CFBundleVersion`; Xcode `PRODUCT_BUNDLE_IDENTIFIER`, `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`, `MACOSX_DEPLOYMENT_TARGET`, `DEVELOPMENT_TEAM`, `CODE_SIGN_ENTITLEMENTS`.

Treat identifiers/paths as configuration, not credentials. Never include secret values in docs, shell output, fixtures or PR bodies.


## 0.61 additions

- **Widget target:** `AetherWidgets` (app extension) is embedded by the app target. Its version and build must match the app; `release-version.py --next` updates all four configurations and `--check` verifies them.
- **Entitlements:** app group `$(TeamIdentifierPrefix)com.bahja90.aether.shared` (app and widget) and iCloud key-value storage (app). Select the team for both targets when archiving.
- **CI minutes:** see the release process: no macOS job runs automatically; `playback-tests.yml` was removed on 9 December 2026.
