# Aether agent entry point

Aether Engine is a native Apple Silicon macOS wallpaper app for people who want static artwork, animated videos and personal media on individual displays. It uses SwiftUI/AppKit, AVFoundation, optional Metal atmosphere layers, a publisher-managed R2 catalog and StoreKit watermark removal. There are no Aether user accounts. Optional iCloud key-value sync (off by default) covers favourites, playlists and effect settings only; wallpaper files never leave the Mac. A WidgetKit extension lives in `Extensions/AetherWidgets/`.

## Repository map

| Path | Responsibility |
| --- | --- |
| `Sources/Aether/App/` | App entry point and dependency injection |
| `Sources/Aether/Models/` | Codable library, display, playback, automation and layout types |
| `Sources/Aether/Services/` | Persistence, rendering, imports, downloads, purchases and OS integration |
| `Sources/Aether/Views/` | SwiftUI browsing, Studio, settings and controls |
| `Sources/Aether/Resources/` | Bootstrap catalog and privacy manifest |
| `Extensions/AetherWidgets/` | Desktop widget (Xcode target only; shares state through the app group) |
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
python3 Packaging/security-check.py
swift build --configuration release --arch arm64
```

Alternatively open `Package.swift` in Xcode (`Aether`, My Mac). For the App Store target open `AetherEngine.xcodeproj` (`AetherEngine` scheme). An unsigned local target build is:

```sh
xcodebuild -project AetherEngine.xcodeproj -scheme AetherEngine -configuration Release -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

These commands are documented for authorized development; they do not authorize CI, signing or release execution. Linux cannot validate AppKit/AVFoundation/Metal behavior. See [testing](Docs/TESTING.md).

## Ownership

On 2026-12-02 the owner (Mohamed Babiker) delegated day-to-day responsibility for Aether and the Aether website to Claude. The owner approves work in batches; Claude proposes each batch, implements it on a branch, validates it and reports back.

## Non-negotiable rules

1. Don't implement changes without the owner's explicit approval; propose a plan first. An approved batch authorizes its stated scope, including branches, commits, PRs and the validation runs that scope needs.
2. Follow the [release process](Docs/RELEASE_PROCESS.md) (adopted 9 December 2026): tests run on the owner's Mac with `Packaging/preflight.sh`; GitHub runs only the Linux checks on pull requests into `develop` and `main`. Never start a macOS workflow (`community-validation.yml` by hand, `macos-build.yml`, `appstore-archive.yml`) without the owner's go-ahead. Never publish R2 objects, submit to Apple, merge to `main` or deploy the website without the owner's explicit go-ahead for that step.
3. Never commit secrets, keys, tokens or real user data. Use environment variables and the existing secret store; signing keys/notarization credentials belong in the signing Mac's Keychain or approved secret storage.
4. Don't delete or migrate user data, or change data storage, without a written plan the owner has approved.
5. Keep docs true: behavior changes update relevant docs in the same PR. Add an ADR for significant decisions. Mark missing evidence `UNVERIFIED`.
6. Preserve original imports, last working wallpapers and valid saved state on errors. Keep stable catalog IDs, hashes and provenance; catalog metadata stays publisher-managed, local tags are bounded to five, and StoreKit verified entitlements alone grant the unlock.
7. Use the approved Aether Monogram consistently. For future wallpaper creation use franchise/brand (when applicable) followed by a distinct scene description; naming never establishes publication rights. Preserve existing title mappings unless explicitly asked to change them.
8. App updates advance version/build together under [VERSIONING.md](VERSIONING.md); documentation-only changes do not bump them. Every new version also updates README.md (Current version, What's new, Current features), the top CHANGELOG.md entry and RELEASE_STATUS.md in the same change; `Packaging/release-version.py --check` fails otherwise and runs on every push. Respect task-specific app/website and preview/publication boundaries. Do not claim universal codec support, interpolation, DRM or an Apple submission based on a build.
9. Keep the [security rules](Docs/SECURITY.md) in every change, app and website: today's standards, long-known and newly reported attacks, and no way around "Support this art" (owner, 23 December 2026). `Packaging/security-check.py` must pass.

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
| Anything that opens files, uses the network or shows wallpapers | [Security rules](Docs/SECURITY.md) |
| Packaging, versions, distribution | [Build and release](Docs/modules/build-release.md) |
| Planning, testing or shipping a release | [Release process](Docs/RELEASE_PROCESS.md), [QA checklist](QA_CHECKLIST.md), [ship checklist](Docs/SHIP_CHECKLIST.md) |

Before a PR read [contributing](Docs/CONTRIBUTING.md); before acceptance read [testing](Docs/TESTING.md). See [glossary](Docs/GLOSSARY.md), [ADRs](Docs/decisions/README.md) and [audit discrepancies](Docs/CONTEXT_AUDIT.md). Tool-specific agent files must only point here, never duplicate these rules.
