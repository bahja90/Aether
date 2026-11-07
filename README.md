# Aether

A native macOS application for premium static and animated wallpapers.

The current product target is macOS 14+ on Apple Silicon. Interface decisions follow Apple’s macOS Human Interface Guidelines; see `DESIGN_GUIDELINES.md`.

Current development version: **0.41**. Release history is recorded in `CHANGELOG.md`, and the versioning process is defined in `VERSIONING.md`.

Production signing, notarization, and update-hosting requirements are tracked in `RELEASE_CHECKLIST.md`; private test builds remain ad-hoc signed.

## Current development features

- Premium SwiftUI discovery gallery and wallpaper detail experience
- Static image and animated video imports
- Wallpaper Studio with media inspection, loop trimming, poster export, display preview, and Apply controls
- Imported wallpapers are copied into a persistent local Aether library
- Real image and seamless looping video previews
- Animated playback speed from 0.25× to 2×
- Seamless video looping with AVFoundation
- Desktop-level wallpaper windows on every connected display
- Battery, Low Power Mode, full-screen, and manual pausing
- Efficient, Balanced, and Maximum playback modes
- Theme-based navigation with Static and Animated filters
- Connected-display detection and resolution classification
- Fill/Fit and separate per-display assignments
- Persistent favorites, speed, imports, and display assignments
- Wallpaper-derived interface theming and an interactive resizable details pane
- Menu-bar controls and launch at login
- Playlists, shuffle, rotation intervals, and daily schedules
- Rename, delete, categorize, and storage-management tools
- Onboarding, local diagnostics, privacy manifest, and crash-session detection
- Portrait-aware display classification, per-display crop positioning, and orientation-matched variant selection
- Library sorting by name, newest import, or resolution, with title/category/collection search
- Local-time day/night wallpaper profiles with background scheduling; active playlists take priority
- System-following, Light, and Dark appearance, independent wallpaper colors, and saved preview/frame-rate preferences
- Native menu-bar controls, Dock window reopening, per-display playback status, and recovery actions
- Original Aether app icon packaged for Finder and Dock

The five bundled concept images can be applied directly, with their actual resolution disclosed. Static artwork can optionally use the beta Metal fog or ember effects. These effects preserve the original artwork resolution. Import a production image or video in Wallpaper Studio to inspect it, configure looping and speed, and apply it to the desktop.

## Run on macOS

Requirements: macOS 14+, Xcode 15.3+.

1. Open `Package.swift` in Xcode.
2. Select the `Aether` scheme and **My Mac** destination.
3. Run the app.
4. Choose **Import Wallpaper** and select an image, MP4, MOV, M4V, or HEVC file.

## Download a compiled test build

Open the repository's [GitHub Actions page](https://github.com/bahja90/Aether/actions), select the latest successful release-build run, and download its versioned `arm64` artifact. Extract both ZIP layers and move `Aether.app` into Applications after quitting any older copy. These private test builds use ad-hoc signing; they are not notarized distribution builds.

Settings are available through Aether → Settings (⌘,). System appearance follows macOS automatically. Closing the main window keeps wallpapers and schedules running; use the Dock or menu-bar Open Aether action to return, and Quit Aether to exit.

## Validation and limits

See `QA_CHECKLIST.md` for physical Mac checks and `RELEASE_STATUS.md` for current investigation notes. Automated tests cover models, persistence, Metal initialization when a GPU is available, and packaged-app main-loop responsiveness. They do not establish visual correctness on every monitor or macOS release. The 0.41 batch adds native window-reopen tests, portrait cases, crop/time-boundary tests and icon conversion to release packaging; check the workflow result for the published commit before downloading.

## Remaining launch roadmap

1. Complete physical Apple Silicon acceptance testing across Spaces, Stage Manager, and multiple monitors.
2. Complete Developer ID signing, notarization, and production update hosting.
3. Connect the curated catalog and licensed content delivery service.
4. Add accounts and StoreKit only after the commercial model is approved.
5. Expand the beta Metal atmospheric renderer into layered scenes and creator tools; audio-reactive and richer interactive formats remain future work.

`Aether` is a temporary product codename and should undergo trademark clearance before release.
