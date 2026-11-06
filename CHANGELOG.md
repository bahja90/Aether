# Changelog

All notable Aether changes are recorded here. Development releases follow the owner-defined sequence in `VERSIONING.md`.

## [Unreleased]

### Planned

- Signed distribution, notarization, and production update hosting
- Accounts, payments, cloud sync, and an online premium catalog

## [0.35] - Unreleased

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
