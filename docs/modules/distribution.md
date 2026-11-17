# Build and distribution
Purpose: keep SwiftPM development, App Store archives and direct-download bundles distinct.
Key files: Package.swift, AetherEngine.xcodeproj, VERSION, Packaging/Info.plist, AppStore-Info.plist, entitlements, release-version.py and .github/workflows.
Commands: see [AGENTS](../../AGENTS.md); App Store archive scheme is AetherEngine, SwiftPM executable is Aether. Packaging/build-icon.sh converts approved PNG source into app icon.
Current reviewed source: version 0.53/build 45. App updates advance both using existing version helper, README and changelog. This documentation-only change does not bump a binary version.
Existing CI: community-validation runs on every PR; playback-tests runs for selected code paths; appstore-archive runs on relevant main pushes/manual dispatch; macos-build main job requires [release-build] or manual dispatch. Inspect current triggers before pushing/opening PRs. Documentation-only no-pipeline work uses [skip ci]; do not dispatch workflows.
Private downloads are ad-hoc signed, not production notarized releases. Match app ZIP and Xcode ZIP to the same commit. App Store uses Apple Distribution; direct distribution uses Developer ID/notarization. Never execute upload/notary/release scripts without permission.
Configuration names: AETHER_SIGN_IDENTITY and a notary Keychain profile; AetherUpdateFeedURL Info.plist key. Capture-only environment names: AETHER_LAYOUT_CAPTURE_DIRECTORY, AETHER_TEST_LIBRARY_PATH, AETHER_STORE_SCREENSHOTS; smoke test: AETHER_SMOKE_HEARTBEAT. No secret values belong in docs.
If changing packaging, verify resource lookup in both app and SwiftPM bundles, icon/privacy/catalog presence, architecture and version consistency. See [audit](../AUDIT.md) before following older upload instructions.
