# Changelog

All notable Aether changes are recorded here. Development releases follow the owner-defined sequence in `VERSIONING.md`.

## [Unreleased]

### Planned

- Signed distribution, notarization, and production update hosting
- Accounts, payments, cloud sync, and an online premium catalog

## [0.41] - Unreleased

### Fixed

- Portrait displays use oriented display-mode pixels and classify 4K/5K/6K using their long edge.
- Wallpaper variants prefer matching orientation when available; portrait previews use the target display shape.
- Imported portrait assets use orientation-independent resolution labels and validation thresholds.
- Dock reopen and menu-bar Open Aether share a registered main-window route: restore an existing window or recreate the closed SwiftUI window scene.
- Closing the last app window explicitly preserves background wallpaper playback.
- Reopening the main window no longer repeats startup wallpaper restoration or automation initialization.

### Added

- Original folded-aurora A icon source and macOS ICNS packaging for Finder and Dock.
- Per-display crop positioning for static images, video and Metal previews/rendering, saved with each assignment.
- Persistent My Library sorting by newest, name or resolution, alongside trimmed search.
- Local-time day/night profiles with separate wallpapers and a display target; active playlists take priority.
- Background automation independent of the main window and System/Light/Dark appearance guidance.
- Power and sleep protection continue updating through the system monitor with the main window closed.
- Crop layout, legacy-state decoding, sorting, time-boundary and theme mapping tests.
- Portrait-display classification, rotation and variant-selection regression tests.
- Native window-coordinator tests for reusing a hidden window and recreating a closed window.

## [0.40] - 2026-11-07

### Changed

- Replace the SwiftUI MenuBarExtra scene with an AppKit status item; rebuild its menu only on opening.
- Scope observable model updates to window views and commands rather than the App scene owner.
- Apply appearance directly to each native window with equality guards instead of scene preference propagation.
- Require a main-run-loop heartbeat during packaged-app launch tests; an alive but hung process fails.

### Investigation

- The supplied macOS 27.2 sample of 0.39 shows a busy SwiftUI graph/menu update loop and 2.3 GB footprint. These changes remove implicated integration paths; confirmation on the affected OS is pending.

## [0.39] - 2026-11-07

### Fixed

- Isolate preference observation and color-scheme changes from App scene construction to address the recursive SwiftUI scene-update crash reported on macOS 27.2.
- Use AppStorage for MenuBarExtra insertion and ignore duplicate menu-visibility writes.
- Use the openSettings action from a regular button instead of SettingsLink in the playback panel.

### Added

- A regression test for repeated visibility writes and packaged-app launch smoke tests with visible/hidden menu bar before artifact upload.

## [0.38] - 2026-11-07

### Added

- Persistent theme, wallpaper-color, animated-preview, startup-restoration and menu-bar preferences.
- Configurable 15/30/60 fps scene limit with a 15 fps ceiling in Efficient mode.
- Connected-display Settings tab and per-display Stop controls.
- Expandable playback status with per-display wallpaper names and pause reasons.
- Recovery panel with Retry, alternate wallpaper choices and import replacement actions.
- Preference persistence, invalid-value fallback and non-destructive reset tests.

### Improved

- Reachable Settings control with an accessibility label in the playback panel.
- Confirmation before resetting interface preferences and errors reported during diagnostic export.
- Diagnostics privacy copy reflects wallpaper titles and display names in logs.

## [0.37] - 2026-11-06

### Added

- Apply bundled concepts directly, restore them after launch, and use them in playlists and the menu bar.
- Persistent Done control in wallpaper details and actual concept resolution notices.
- First Metal scene prototype: drifting fog and embers with adjustable speed over static artwork.
- Persistent scene choices, live preview, per-display application and quality-dependent frame rates.
- Reduce Motion pauses desktop animations as well as previews.
- Developer ID signing/notarization helper and TestFlight feasibility checklist.

## [0.36] - 2026-11-06

### Added

- Automatic desktop animation pausing during display sleep and serious thermal pressure, with wake reconciliation.
- Pause-policy regression tests covering all 64 combinations of pause conditions.
- Media validation before import, including empty files and invalid video dimensions or duration.

### Fixed

- Studio previews use the selected display aspect ratio and accurate Fill/Fit presentation.
- Poster extraction runs asynchronously, shows progress and prevents duplicate export requests.
- Studio updates its selected display when monitors disconnect and disables Apply when inspection fails.
- Saving loop boundaries refreshes matching desktop assignments immediately.
- Deleting assignments for disconnected displays no longer leaves stale saved assignments.
- Maximum playback quality resets prior decoder resolution limits.
- Gallery cards animate only the selected preview and previews pause when the window is inactive.
- Studio uses the full workspace without a duplicate details pane and switches its media list to a picker in narrow windows.
- Studio titles use two-line truncation and a separate recommendations status to avoid filename wrapping.
- Constrain wallpaper media to its allocated bounds so large image dimensions cannot expand the details pane.
- Present wallpaper details in a scrollable sheet when the gallery area is too narrow for two columns.
- Stack display and presentation labels above their controls to preserve usable picker widths.
- Remove duplicated Concept Preview text from wallpaper details.

## [0.35] - 2026-11-06

### Added

- Wallpaper Studio for imported images and videos
- Media inspection for resolution, duration, codec, audio, file size, and compatibility warnings
- Persistent animated loop start and end points
- Poster-frame export, display selection, Fill/Fit preview, speed controls, and direct application
- Five original premium catalog concept previews across Gaming, Nature, Space, Abstract, and Minimal

### Improved

- Packaged-resource validation now requires all five concept preview images
- Catalog tests verify artwork discovery and decoding

## [0.34] - 2026-11-06

### Fixed

- Wallpaper details now use a constrained, interactive macOS split pane with a working close control
- Center-column headings adapt before text collapses into narrow character-by-character wrapping
- Opening wallpaper details preserves a usable minimum width for both content and controls

## [0.33] - 2026-11-06

### Fixed

- SwiftPM debug and XCTest resource discovery used by the packaged-catalog regression test

## [0.32] - 2026-11-06

### Fixed

- Launch crash caused by SwiftPM resource lookup inside the packaged macOS app
- Release packaging now verifies and installs the catalog and privacy manifest in standard app resource locations

### Added

- Regression coverage for locating and decoding the packaged wallpaper catalog

## [0.31] - Unreleased

### Fixed

- Swift 6.1 Core Foundation bridging for battery and full-screen monitoring
- Diagnostic log warning during the macOS test build

## [0.3] - 2026-11-06

### Added

- Menu-bar playback, wallpaper, playlist, and quality controls
- Automatic pausing on battery, in Low Power Mode, and for full-screen applications
- Efficient, Balanced, and Maximum playback quality modes
- Launch-at-login control and automatic desktop restoration
- Persistent playlists, shuffle, rotation intervals, and daily schedules
- Imported-wallpaper rename, category, deletion, and storage-management controls
- First-launch onboarding and local diagnostic export
- Privacy manifest and local-only Core Complete privacy model
- Bundled catalog manifest architecture with resolution variants
- Configurable HTTPS update-manifest client with version and checksum metadata

### Improved

- Display hot-plug reconciliation and window resizing
- Spaces and multi-display window behavior
- Accessibility and Reduce Motion behavior
- Settings organization and status visibility

## [0.2.0] - 2026-11-06

### Added

- Theme-based wallpaper navigation with motion-type filters
- Dynamic interface palettes derived from wallpaper media
- Connected-display discovery and Retina, 4K, 5K, 6K, and ultrawide classification
- Separate Fill or Fit wallpaper assignments for each display
- Persistent imports, favorites, categories, playback speeds, and display assignments
- Native macOS inspector, menu commands, keyboard shortcuts, and Reduce Motion support
- Apple Silicon-only release packaging and model tests

### Changed

- GitHub Actions builds are now manual to conserve macOS runner usage
- Wallpaper controls follow Apple’s macOS Human Interface Guidelines

## [0.1.0] - 2026-11-06

### Added

- Initial SwiftUI gallery prototype
- Local static image and animated video importing
- Seamless animated playback and speed controls
- Initial desktop wallpaper window engine
