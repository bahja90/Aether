# Aether agent entry point

Aether Engine is a native Apple Silicon macOS wallpaper app for people who want static artwork, animated videos and personal media on individual displays. It uses SwiftUI/AppKit, AVFoundation, optional Metal atmosphere layers, a publisher-managed R2 catalog and StoreKit watermark removal. There are no Aether user accounts or cloud library sync in this repository.

## Repository map

| Path | Responsibility |
| --- | --- |
| `Sources/Aether/App/` | App entry point and dependency injection |
| `Sources/Aether/Models/` | Codable library, display, playback, automation and layout types |
| `Sources/Aether/Services/` | Persistence, rendering, imports, downloads, purchases and OS integration |
| `Sources/Aether/Views/` | SwiftUI browsing, Studio, settings and controls |
| `Sources/Aether/Resources/` | Bootstrap catalog and privacy manifest |
| `Tests/AetherTests/` | XCTest model, service and native playback checks |
| `Content/` | Publisher catalog, provenance, rights-review register and inventory tool |
| `Packaging/` | Plists, entitlements, branding and build/distribution utilities |
| `AetherEngine.xcodeproj/` | App Store target and shared scheme |
| `.github/workflows/` | Validation, archive and private test packaging workflows |
| `Docs/` | Architecture, modules, decisions and historical release notes |
| Root Markdown / `VERSION` | Product overview, design/category rules and release metadata |

The existing capitalized `Docs/` is used throughout; do not add a competing `docs/` directory on case-insensitive Macs.

## Local development

Use macOS 14+, Apple Silicon and Xcode 15.3+ with its macOS SDK selected. `Package.swift` declares Swift tools 5.10 and no third-party package dependencies; there is no separate dependency installer.

```sh
swift build
swift run Aether
swift test
python3 Packaging/release-version.py --check
swift build --configuration release --arch arm64
```

Alternatively open `Package.swift` in Xcode (`Aether`, My Mac). For the App Store target open `AetherEngine.xcodeproj` (`AetherEngine` scheme). An unsigned local target build is:

```sh
xcodebuild -project AetherEngine.xcodeproj -scheme AetherEngine -configuration Release -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

These commands are documented for authorized development; they do not authorize CI, signing or release execution. Linux cannot validate AppKit/AVFoundation/Metal behavior. See [testing](Docs/TESTING.md).

## Non-negotiable rules

1. Don't implement changes without the owner's explicit approval; propose a plan first. A specific approved task authorizes its stated scope. This documentation task does not authorize app changes.
2. Don't run, trigger or edit CI/CD, deployment or release pipelines without the owner's permission. Opening a PR can trigger CI: inspect triggers first. This documentation PR uses `[skip ci]` in its head commit. Never add `[release-build]`, dispatch a workflow, publish R2 objects, submit to Apple or merge without authorization.
3. Never commit secrets, keys, tokens or real user data. Use environment variables and the existing secret store; signing keys/notarization credentials belong in the signing Mac's Keychain or approved secret storage.
4. Don't delete or migrate user data, or change data storage, without a written plan the owner has approved.
5. Keep docs true: behavior changes update relevant docs in the same PR. Add an ADR for significant decisions. Mark missing evidence `UNVERIFIED`.
6. Preserve original imports, last working wallpapers and valid saved state on errors. Keep stable catalog IDs, hashes and provenance; catalog metadata stays publisher-managed, local tags are bounded to five, and StoreKit verified entitlements alone grant the unlock.
7. Use the approved Aether Monogram consistently. For future wallpaper creation use franchise/brand (when applicable) followed by a distinct scene description; naming never establishes publication rights. Preserve existing title mappings unless explicitly asked to change them.
8. App updates advance version/build together under [VERSIONING.md](VERSIONING.md); documentation-only changes do not bump them. Respect task-specific app/website and preview/publication boundaries. Do not claim universal codec support, interpolation, DRM or an Apple submission based on a build.

## Read by task

Start with [architecture](Docs/ARCHITECTURE.md), then the relevant module:

| Task | Read |
| --- | --- |
| Imports, deletion, recovery or cache | [Library and media](Docs/modules/library-media.md) |
| Catalog or pack content | [Catalog and packs](Docs/modules/catalog-packs.md), [rights workflow](Docs/CONTENT_RIGHTS_WORKFLOW.md) |
| Playback, displays, performance | [Playback and displays](Docs/modules/playback-displays.md) |
| Rotation, schedule or day/night | [Automation](Docs/modules/automation.md) |
| Purchases and watermark | [Purchases](Docs/modules/purchases.md) |
| Ratings, reports or usage | [Community and privacy](Docs/modules/community-privacy.md) |
| UI, menu bar, microphone | [App and UI](Docs/modules/app-ui.md), [design](DESIGN_GUIDELINES.md), [categories](CATEGORIES.md) |
| Packaging, versions, distribution | [Build and release](Docs/modules/build-release.md) |

Before a PR read [contributing](Docs/CONTRIBUTING.md); before acceptance read [testing](Docs/TESTING.md). See [glossary](Docs/GLOSSARY.md), [ADRs](Docs/decisions/README.md) and [audit discrepancies](Docs/CONTEXT_AUDIT.md). Tool-specific agent files must only point here, never duplicate these rules.
