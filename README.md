# Aether Engine

A native macOS wallpaper engine for Apple Silicon, with static artwork, animated video, personal media imports and controls for each connected display.

**Requirements:** macOS 14 or later on Apple Silicon. For development, use Xcode 15.3 or later with the macOS SDK.

Website: [aetherart.app](https://aetherart.app) · Business and support: [contact@aetherart.app](mailto:contact@aetherart.app)

## Current test build

**0.52 (44)** — [Download from the successful macOS build](https://github.com/bahja90/Aether/actions/runs/43788529628). In the run's Artifacts section, select `Aether-0.52-44-arm64`.

This build is merged into `main`. The build passed all 89 Swift tests, the Xcode archive and Apple Silicon release build, packaged-app launch checks, and native layout capture generation. Private test builds use ad-hoc signing and are not notarized production releases.

When downloading through GitHub Actions, extract the artifact ZIP and the versioned app ZIP inside it. Quit the older app before moving `Aether.app` into Applications. GitHub artifact downloads require repository access and expire according to the run's retention period; if expired, use a newer successful versioned build.

See [CHANGELOG.md](CHANGELOG.md) for changes and [VERSIONING.md](VERSIONING.md) for version/build rules.

## What's new in 0.52

- Native top toolbar with section title, gallery search/sort, catalog refresh and Settings.
- Responsive gallery columns constrained to the available window width, with compact three-line card captions.
- Rating sort using live average ratings; unrated entries follow rated ones, with stable title/ID ordering for ties.
- Apply or Download & Apply immediately below Author. Preview height adapts to short detail panels so the action remains visible.
- A single Community Report action for catalog wallpapers; the obsolete bottom report link and email form are removed.
- Preserves the 0.51 footer alignment and empty/populated Wallpaper Studio repairs.

## Current features

- Published remote catalog with categories, collections, tags, authors, New Arrivals, favorites, search and wallpaper history.
- Static and animated wallpaper downloads with progress, HTTPS size bounds and SHA-256 checks; downloaded content is retained for offline use.
- Catalog metadata is publisher-managed. Personal imports keep editable titles, categories and up to five tags.
- Local image/video imports and file drops. Originals are preserved and imported copies are managed in Aether's local library.
- Wallpaper Studio for media inspection, loop trimming, poster export, display previews and Apply controls.
- Native AVFoundation video playback with looping and playback speeds from 0.5× to 2×.
- Per-display assignments, Fill/Fit presentation, crop positioning, portrait-aware variants and display classification.
- Battery, Low Power Mode, full-screen and manual playback pausing.
- Playlists, shuffle, rotation intervals, schedules and local-time day/night profiles.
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

Physical Apple Silicon acceptance, extended decoder packaging, production signing/distribution, content-rights evidence, App Store privacy/purchase checks and final Monogram collateral remain tracked in [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md). Completing a test build does not submit or release the app through Apple.

## Project workflow

- Update this README with each user-facing app update: current version/build, download run, features, validation and remaining limitations.
- Advance product version and build together according to [VERSIONING.md](VERSIONING.md), and update the changelog.
- Merge tested app changes into GitHub `main` by default and provide the resulting compiled download. Keep failures and unresolved release gates explicit.
- Respect task-specific preview-only or do-not-publish instructions. The separate website is outside an app-only update.
- Keep the approved **Aether Monogram** identity consistent across app assets and future documents, websites, videos, watermark and store collateral; do not substitute Glass Ribbon.

Interface guidance is in [DESIGN_GUIDELINES.md](DESIGN_GUIDELINES.md), category mappings in [CATEGORIES.md](CATEGORIES.md), and physical-Mac test guidance in [QA_CHECKLIST.md](QA_CHECKLIST.md).
