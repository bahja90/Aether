# Aether Engine

A native macOS wallpaper engine for Apple Silicon, with static artwork, animated video, personal media imports and controls for each connected display.

**Requirements:** macOS 14 or later on Apple Silicon. For development, use Xcode 15.3 or later with the macOS SDK.

Website: [aetherart.app](https://aetherart.app) · Business and support: [contact@aetherart.app](mailto:contact@aetherart.app)

## Current test build

**0.54 (46)** — use the latest successful [Build macOS App run](https://github.com/bahja90/Aether/actions/workflows/macos-build.yml). Its `Aether-0.54-46-downloads` artifact contains both the Apple Silicon app ZIP and a matching Xcode source ZIP from the same commit. The source ZIP includes `AetherEngine.xcodeproj`, `Package.swift`, code, resources and packaging files; open the Xcode project after extracting it. Git archive's ZIP comment records the source commit.

Check the run's tests, archive, release build and launch results before installing its artifacts. Private test builds use ad-hoc signing and are not notarized production releases. The preceding 0.52 (44) build passed 89 tests and is [available here](https://github.com/bahja90/Aether/actions/runs/43788529628).

When downloading through GitHub Actions, extract the artifact ZIP and the versioned app ZIP inside it. Quit the older app before moving `Aether.app` into Applications. GitHub artifact downloads require repository access and expire according to the run's retention period; if expired, use a newer successful versioned build.

See [CHANGELOG.md](CHANGELOG.md) for changes and [VERSIONING.md](VERSIONING.md) for version/build rules.

## What's new in 0.54

- Dark mode fixed: an opaque background under the wallpaper tint keeps text readable.
- Redesigned gallery (Featured catalog artwork, cleaner headers, hover and selection states), one-row footer and three-step onboarding.
- Display-arrangement map in wallpaper details and Apply to All Displays.
- Interface available in English, German and Arabic.
- New shortcuts: ⌘R refresh, ⌘L favorite, ⇧⌘W close details, ⌘↩ apply, ⇧⌘↩ apply to all.
- Faster launch-time library recovery, warning-free sources and a memory check in CI.

## What's new in 0.53

- Removes the isolated centre toolbar icon and duplicate top Settings button. Settings stays in the footer and the macOS app menu.
- The sort arrows open Newest First, Name, Resolution and Rating directly, with a checkmark on the selected order.
- New and existing playlists use a number field plus Minutes, Hours or Days. Enter whole numbers from one minute to 365 days; invalid drafts keep the previous valid interval, and Create stays disabled while its interval is invalid.
- Existing saved playlists retain their minute-based durations. Whole hours/days display in the appropriate unit.
- Changing Shuffle no longer resets an active playlist's countdown. Interval arithmetic is bounded to prevent overflow from extreme saved values.
- Decodable library files with duplicate/colliding IDs are backed up before recovery instead of crashing in unique-key dictionaries.
- Download builds include both the compiled app and matching Xcode project/source ZIP.
- Preserves 0.52 responsive cards, compact captions, Rating sort and Apply beneath Author.

## Current features

- Published remote catalog with categories, collections, tags, authors, New Arrivals, favorites, search and wallpaper history.
- Static and animated wallpaper downloads with progress, HTTPS size bounds and SHA-256 checks; downloaded content is retained for offline use.
- Catalog metadata is publisher-managed. Personal imports keep editable titles, categories and up to five tags.
- Local image/video imports and file drops. Originals are preserved and imported copies are managed in Aether's local library.
- Wallpaper Studio for media inspection, loop trimming, poster export, display previews and Apply controls.
- Native AVFoundation video playback with looping and playback speeds from 0.5× to 2×.
- Per-display assignments, Fill/Fit presentation, crop positioning, portrait-aware variants and display classification.
- Battery, Low Power Mode, full-screen and manual playback pausing.
- Playlists, shuffle, numeric Minutes/Hours/Days rotation intervals, schedules and local-time day/night profiles.
- Menu-bar controls, Dock reopening, launch at login, saved settings and restored assignments.
- System-following, Light and Dark appearance, optional wallpaper-derived interface colors and reduced-motion support.
- Aggregate five-star ratings on catalog cards, rating submission and private reports. Personal imports have no community controls.
- StoreKit Support This Art one-time purchase, visible Restore Purchases and watermark removal for catalog wallpapers.
- Optional usage sharing, off by default, and deletion of community participation data.
- Local diagnostics, storage management, recoverable Trash deletion and bounded preview caching.
- Experimental Metal atmosphere layers for static artwork, with optional microphone-loudness reactivity. Audio is not recorded or uploaded; input requires explicit opt-in.

The scene editor provides procedural atmosphere layers; it does not generate depth maps. Playback uses original video frames rather than frame interpolation.

## Video compatibility

Imports inspect actual media rather than relying only on filename extensions. Aether first tries native decoding, then an AVFoundation MP4 playback copy when needed. Unsupported, damaged or protected media produces a recoverable error while preserving the original and active wallpaper.

An optional signed extended decoder is supported by the import pipeline but **is not bundled yet**. Universal video-format support is not claimed. Packaging, redistribution and codec testing requirements are documented in [Packaging/VIDEO_COMPATIBILITY.md](Packaging/VIDEO_COMPATIBILITY.md).

## Build and run

1. Open `Package.swift` in Xcode.
2. Select the `Aether` scheme and **My Mac** destination.
3. Run the app, then use **Import Wallpaper** for personal media or browse the published catalog.

For the App Store target, open `AetherEngine.xcodeproj` and select the `AetherEngine` scheme.

On a Mac with Xcode configured:

```sh
python3 Packaging/release-version.py --check
swift test
swift build --configuration release --arch arm64
```

Settings are available through Aether → Settings (⌘,). Closing the main window keeps wallpapers and schedules running. Use the Dock or menu-bar Open Aether action to return; Quit Aether exits the app.

## Validation and release status

0.52 validation generated 80 responsive Light/Dark captures plus eight focused toolbar and inspector captures. Narrow/wide gallery and sheet/inline inspector screenshots were reviewed, including a long title with Apply visible beneath Author. Runner captures use isolated fixture media and do not certify every physical display, scaling mode or playback format.

The minimum main window is 820 × 560 macOS points. Gallery columns adapt to width; details use a sheet when an inline inspector would squeeze the browser.

App Store Connect state (versions in review, in-app purchase, privacy label) is recorded in [RELEASE_STATUS.md](RELEASE_STATUS.md#app-store-connect-status).

Physical Apple Silicon acceptance, extended decoder packaging, production signing/distribution, content-rights evidence, App Store privacy/purchase checks and final Monogram collateral remain tracked in [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md). Completing a test build does not submit or release the app through Apple.

## Project workflow

Read [AGENTS.md](AGENTS.md) before starting a development task. It is the source of truth for owner approval, branch/PR review, CI and release permissions, documentation updates, data protection, versioning and Aether Monogram rules. Start with [architecture](Docs/ARCHITECTURE.md), the relevant [module](Docs/modules/app-ui.md) and [testing](Docs/TESTING.md); see [context audit](Docs/CONTEXT_AUDIT.md) for discrepancies in historical release documents.

Interface guidance is in [DESIGN_GUIDELINES.md](DESIGN_GUIDELINES.md), category mappings in [CATEGORIES.md](CATEGORIES.md), and physical-Mac test guidance in [QA_CHECKLIST.md](QA_CHECKLIST.md).


## Catalog title update — 16 November 2026

Six character-specific display titles have been changed to neutral descriptive titles in both catalog source copies. See [Content/TITLE_RENAMES.md](Content/TITLE_RENAMES.md) for the exact stable-ID mapping. Asset URLs, original files, checksums, provenance and collection attribution are retained. This is a metadata update, not an artwork redesign or a content-rights clearance. The App Store content-rights declaration remains unresolved; do not use these renames as evidence that existing character likenesses are original or licensed.

The live app reads the public R2 catalog. The renamed titles become live only after the matching catalog.json is published to R2; changing GitHub alone does not update that object. No Apple upload or submission is included.

## Creator rights and moderation

The public [copyright policy](https://aetherart.app/copyright.html) and [content terms](https://aetherart.app/content-terms.html) explain the reporting and manual contribution workflow. The existing Report action includes Copyright or ownership, with private admin review. See [Docs/CONTENT_RIGHTS_WORKFLOW.md](Docs/CONTENT_RIGHTS_WORKFLOW.md), [Docs/CREATOR_PERMISSION_TEMPLATE.md](Docs/CREATOR_PERMISSION_TEMPLATE.md) and [Content/rights-review.json](Content/rights-review.json).

The register records the publisher's AI-generation statement and pending review for each stable content ID; it does not mark existing material licensed or cleared. Keep creator/generation provenance intact and complete the evidence review before making the App Store Content Rights declaration. This documentation update does not change the app binary, catalog publication or Apple submission state.

