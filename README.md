# Aether

A native macOS application for premium static and animated wallpapers.

The current product target is macOS 14+ on Apple Silicon. Interface decisions follow Apple’s macOS Human Interface Guidelines; see `DESIGN_GUIDELINES.md`.

Current compiled test version: **0.43 (22)**. [Download the Apple Silicon app](https://github.com/bahja90/Aether/actions/runs/42410771528/artifacts/13589476458) from the successful approved build. All 57 tests and both startup responsiveness probes passed; 80 native layout captures were generated for review. Release history is recorded in `CHANGELOG.md`, and the versioning process is defined in `VERSIONING.md`.

Production signing, notarization, and update-hosting requirements are tracked in `RELEASE_CHECKLIST.md`; private test builds remain ad-hoc signed.

Version **0.43** groups the reference's 25 genres into 13 main categories plus Unspecified, preserving granular source genres for search and saved metadata. Existing saved labels migrate: Gaming → Game, Other → Unspecified, Space → Sci-Fi, Minimal → Abstract. See `CATEGORIES.md` for the grouping and compatibility details. Dark-mode contrast fixes, new style-tag editing and new production artwork are not included in this category-focused update.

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
- Multi-file importing and file drop support, visible import progress and recoverable operation errors
- Right-click library actions, recoverable Trash deletion and bounded gallery thumbnail caching
- Bottom playback panel reserves layout space; Studio Apply/Export footer remains visible while controls scroll
- Compact-window details sheet adapts to available height; inline inspector appears only with sufficient width
- Genre-based navigation and separate Static/Animated filtering; 0.43 groups the 25 reference genres into 14 browsing destinations
- Per-display wallpaper history and restore, plus thumbnail-based multi-select storage cleanup
- Draft loop playback and end/start seam comparison; optional static-image crossfades respecting Reduce Motion
- Live process CPU/memory diagnostics in Performance settings
- Experimental ordered Metal atmosphere layers with intensity/speed and explicit opt-in microphone loudness reactivity
- Publisher-manifest pack imports with HTTPS, byte limits and SHA-256 verification; no hosted production catalog yet

The five bundled concept images can be applied directly, with their actual resolution disclosed. Static artwork can optionally use the beta Metal fog or ember effects. These effects preserve the original artwork resolution. Import a production image or video in Wallpaper Studio to inspect it, configure looping and speed, and apply it to the desktop.

See `BATCH_0.42.md` for completed scope and remaining production gates. The scene editor stacks procedural atmosphere; it is not a depth-map/3D editor. Audio response uses optional microphone loudness, not system audio; no audio is recorded or uploaded, and input never starts automatically. Signing/notarization requires the owner's Developer ID credentials. Licensed native-resolution production packs are not supplied by this batch; see `Packaging/PACK_FORMAT.md` for the experimental pack schema.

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

See `QA_CHECKLIST.md` for physical Mac checks and `RELEASE_STATUS.md` for validation status. Existing automated tests cover models, persistence, Metal initialization when a GPU is available, and packaged-app main-loop responsiveness. The 0.42 batch adds library-recovery, source-file protection, thumbnail-decoding and layout-policy regression tests; native execution is pending the next approved macOS build. These tests do not establish visual correctness on every monitor or macOS release.

Window layout uses macOS **points**, independently of wallpaper pixel resolution. The minimum supported main window is 820 × 560 points. Gallery controls stack at narrow widths, Studio switches to a compact picker, and long inspectors scroll. Native visual checks must include macOS scaled-display settings, not only monitor pixel dimensions.

The approved [0.42 build](https://github.com/bahja90/Aether/actions/runs/42407281605) generated an `Aether-0.42-layout-review` artifact containing 80 native Light/Dark captures using a separate temporary library and generated video. The runner constrained requested tall windows to 684 points high and the smallest capture to 598 points high; these are not proof of every requested screen size. Spot-checking flagged Dark-theme contrast for follow-up. Physical Mac visual/interaction review remains required; this is a test build, not production-ready distribution.

## Remaining launch roadmap

1. Complete physical Apple Silicon acceptance testing across Spaces, Stage Manager, and multiple monitors.
2. Complete Developer ID signing, notarization, and production update hosting.
3. Connect the curated catalog and licensed content delivery service.
4. Add accounts and StoreKit only after the commercial model is approved.
5. Expand the beta Metal atmospheric renderer into layered scenes and creator tools; audio-reactive and richer interactive formats remain future work.

`Aether` is a temporary product codename and should undergo trademark clearance before release.
