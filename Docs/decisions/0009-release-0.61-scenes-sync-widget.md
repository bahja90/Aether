# ADR 0009: 0.61 scene packages, iCloud sync, widget, screen saver mode and backups

- Status: accepted (owner asked on 2026-12-03 for every remaining roadmap item in one update, "Go for it")
- Date: 2026-12-03

## Context

GitHub Actions minutes on the free plan were at 90% for December, so the owner asked to ship the whole remaining roadmap (0.57 leftovers, the 0.58 "Studio" plan and the quality-of-life list) as one update, 0.61. Several items touch storage, signing or App Store rules and need recorded decisions.

## Decision

1. **Scene package (`.aetherscene`).** One picture or video plus settings: title, credit, up to four built-in effects, an optional clock design and whether depth is suggested, with an optional preview still. Layout: magic `AETHERSCENE1`, a 4-byte big-endian manifest length, a JSON manifest, then the files. Readers check the magic, manifest size (≤ 256 KB), roles (`media` exactly once, `preview` optional), names (letters, digits, `.-_` only), extensions (image/video, JPEG/PNG preview), total size (≤ 2 GB) and every SHA-256 before keeping anything. Packages never contain code; effects are referenced by name and drawn by the app. No zip library and no `Process` are needed.
2. **Imported scenes** become personal wallpapers in the collection "Scenes" and keep the artist's credit (`displayAuthor`). Other personal imports still show "Local".
3. **Screen saver mode instead of a `.saver` bundle.** Apple's DTS confirmed (developer forums thread 805361, guideline 2.4.5(ii)) that screen savers can't be distributed through the Mac App Store. Aether instead raises its own desktop windows to the screen-saver level after the chosen idle time (`CGEventSource.secondsSinceLastEventType`, no permission) and lowers them on the next input. It never starts while an app holds a display-sleep assertion (video, presentations) or is full screen. Off by default.
4. **iCloud sync (off by default).** `NSUbiquitousKeyValueStore` with keys `favorites`, `playlists`, `effects`, `clockPresets`, `wallpaperClocks`. Last change wins per key; favourites merge (union) the first time sync is turned on. Display-specific data (clock position per display, display assignments) never syncs, and playlists from another Mac lose display IDs this Mac doesn't have. Entitlement: `com.apple.developer.ubiquity-kvstore-identifier`. Without iCloud the toggle reports that iCloud isn't available; nothing breaks.
5. **Desktop widget.** New target `AetherWidgets` (`com.bahja90.aether.widgets`), embedded in PlugIns, same version and build as the app (`release-version.py` now checks four configurations). Shared state lives in the app group `$(TeamIdentifierPrefix)com.bahja90.aether.shared` (team-prefixed, so no portal registration is needed on macOS): title, pause state and a 700-pixel JPEG of the current wallpaper. The widget's Next and Pause buttons post data-free Darwin notifications that the running app handles like its global shortcuts.
6. **Backups** are a property list (`.aetherbackup`) the user saves anywhere: `Aether.*` preferences except identity and per-session keys (`Aether.CommunityID`, known displays, timed pause, history, review counters), favourites, effects per wallpaper and the automation file. Restore replaces those values; preferences other than effects take effect after relaunch. Wallpaper files are not included.
7. **Duplicates.** On import, a file identical to an existing import (same size, same SHA-256 of size + first and last MB) is not copied again; the existing wallpaper opens instead. Storage → Select Duplicates selects extra copies (the oldest stays). Nothing is deleted without the existing Move to Trash confirmation.
8. **Focus filter** via `SetFocusFilterIntent`: the chosen wallpaper shows while the Focus is on; the previous assignments return when the system runs the filter again with empty values.
9. **CI minutes.** Pull-request pushes run a Linux gate job; the macOS validation runs only when the newest commit message contains the run marker, or on a manual run. The duplicate playback workflow is manual only.

## Alternatives considered

- A `.saver` bundle or copying one into `~/Library/Screen Savers`: rejected by App Store rules (above).
- CloudKit records for sync: more capable, but needs a container, schema and conflict handling; key-value storage covers the small settings that matter and is free.
- Zip-based scene packages: Foundation can create zips (`NSFileCoordinator`) but not read them; a third-party library or `Process` would be needed.
- Shipping the widget later: possible, but the owner asked for everything in one update.

## Consequences

- Signing: the owner must select the team for both targets in Xcode and enable iCloud (Key-value storage) and App Groups if Xcode asks. Documented in the hand-over message.
- Storage is additive only: new UserDefaults keys (`Aether.ClockPresets.v1`, `Aether.WallpaperClocks.v1`, `Aether.IdleScreen.v1`, `Aether.TransitionStyle`, `Aether.PauseWhenCovered`, `Aether.iCloudSync`, `Aether.RecentSearches`) and new optional fields (`Wallpaper.clockDesign`, dawn/dusk in `DayNightProfile`). Old data decodes unchanged (tests cover it).
- The website must accept `.aetherscene` submissions with the same checks before scenes go public (separate website PR).
- UNVERIFIED until tested on the owner's Macs: widget buttons waking the app, Focus filter timing, screen saver mode with Stage Manager, slide transition on displays with different scales.
