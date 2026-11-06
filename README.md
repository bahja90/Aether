# Aether

A native macOS prototype for premium static and animated wallpapers.

The current product target is macOS 14+ on Apple Silicon. Interface decisions follow Apple’s macOS Human Interface Guidelines; see `DESIGN_GUIDELINES.md`.

Current development version: **0.2.0**. Release history is recorded in `CHANGELOG.md`, and the versioning process is defined in `VERSIONING.md`.

## Current prototype

- Premium SwiftUI discovery gallery and wallpaper detail experience
- Static image and animated video imports
- Imported wallpapers are copied into a persistent local Aether library
- Real image and seamless looping video previews
- Animated playback speed from 0.25× to 2×
- Seamless video looping with AVFoundation
- Desktop-level wallpaper windows on every connected display
- Settings foundations for battery and full-screen pausing
- Theme-based navigation with Static and Animated filters
- Connected-display detection and resolution classification
- Fill/Fit and separate per-display assignments
- Persistent favorites, speed, imports, and display assignments
- Wallpaper-derived interface theming and a native inspector

The included catalog cards are visual placeholders. Import a local image or video, preview it, adjust its speed, and apply it to the desktop.

## Run on macOS

Requirements: macOS 14+, Xcode 15.3+.

1. Open `Package.swift` in Xcode.
2. Select the `Aether` scheme and **My Mac** destination.
3. Run the app.
4. Choose **Import Wallpaper** and select an image, MP4, MOV, M4V, or HEVC file.

## Product roadmap

1. Validate desktop placement across macOS versions, Spaces, Stage Manager, and multiple monitors.
2. Add security-scoped bookmark persistence for imported files.
3. Implement full-screen detection, battery policy, and frame-rate/quality modes.
4. Add local downloads, playlists, schedules, favorites persistence, and launch at login.
5. Connect the curated catalog and licensed content delivery service.
6. Add Metal shader and interactive wallpaper formats.

`Aether` is a temporary product codename and should undergo trademark clearance before release.
