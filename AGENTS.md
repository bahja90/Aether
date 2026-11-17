# Aether Engine agent entry point

Aether Engine is a native Apple Silicon macOS 14+ wallpaper app for people browsing a published catalog or importing personal images and videos. SwiftUI/AppKit provide the interface, AVFoundation plays video, and Metal supplies experimental atmosphere effects. This repository contains the app, not the separate website/community server.

## Repository map
- `Sources/Aether/`: app composition, domain models, views, services and bundled catalog/privacy manifest.
- `Tests/AetherTests/`: Swift XCTest model, persistence, layout and playback tests.
- `Content/`: publishing catalog, inventory builder, provenance and rights-review records.
- `Packaging/`: app metadata, entitlements, branding, packaging utilities and distribution guidance.
- `AetherEngine.xcodeproj/`: App Store project and shared scheme.
- `Docs/`: existing release/QA/rights documents; retain their case-sensitive paths.
- `docs/`: current architecture, module guides, decisions and contributor entry points.
- `.github/workflows/`: existing build/validation automation; read, do not trigger without permission.
- Root Markdown, `VERSION`, `Package.swift` and update example: product guidance, release metadata and SwiftPM manifest.

## Local development
Use macOS 14+ with Xcode 15.3+ / Swift 5.10. No third-party Swift package dependencies are declared. From the repository root:
```sh
python3 Packaging/release-version.py --check
swift test
swift build
swift run Aether
swift build --configuration release --arch arm64
```
Open `AetherEngine.xcodeproj` and choose `AetherEngine` for the App Store target. These commands are reference instructions, not permission to release. Native tests cannot run on a Linux-only host.

## Non-negotiable rules
1. Do not implement changes without the owner's explicit approval; propose the plan first. An explicit task authorizes its stated scope.
2. Do not run, trigger or edit CI/CD, deployments or release pipelines without owner permission. A PR can trigger existing CI: inspect workflows first and use an approved skip mechanism for documentation-only work.
3. Never commit secrets, credentials, tokens or real user data. Use existing secret stores and environment variables; document names only.
4. Do not delete/migrate user data or change storage without an owner-approved written plan.
5. Update relevant docs in the same behavior-changing PR; add an ADR for significant decisions.
6. Update README for app updates. Normally merge tested app work and provide matching app/Xcode ZIPs when authorized; an explicit review-only/no-merge instruction overrides that default.
7. Do not incur paid services or subscriptions without approval. Keep website changes outside app-only tasks.
8. Keep the approved Aether Monogram identity, never substitute Glass Ribbon. Follow the reference in [release checklist](RELEASE_CHECKLIST.md).
9. Preserve personal originals, stable content IDs, provenance, existing working wallpapers on failure, and verified StoreKit authority. Never promise universal codec support, DRM or rights clearance.
10. Inventory synchronization replaces the same master workbook, preserves personal records, and tracks published catalog entries only. Follow [catalog guide](docs/modules/catalog.md).

## Reading order
Start with [architecture](docs/ARCHITECTURE.md), then the relevant [module](docs/modules/README.md). Storage/import changes → library; rendering → playback; timers → automation; money → purchases; ratings/reports/privacy → community; catalog/inventory → catalog; signing/builds → distribution. Read [testing](docs/TESTING.md), [contributing](docs/CONTRIBUTING.md), [decisions](docs/decisions/README.md), and [known discrepancies](docs/AUDIT.md) before proposing work. Tool-specific instruction files must point here rather than duplicate rules.
