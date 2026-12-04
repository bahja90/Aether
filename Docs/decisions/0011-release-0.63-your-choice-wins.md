# 0011: Your choice wins, Playlists, and spanned and mirrored video (0.63)

Status: Accepted (owner, 4 December 2026). Popular-by-keeps: Proposed, waiting for approval.

## Context

Testing 0.62, the owner chose a wallpaper from the store while a playlist was running, and the playlist replaced it at its next change. The word "Automation" did not say what the page does. The details panel's close button was hard to see. The owner also asked for the improvements from the Wallpaper Animator case study (displays, speed, imports) to be merged into 0.63 to save GitHub Actions minutes.

## Decision

- **Your choice wins, per display.** `WallpaperEngine.apply(..., byUser:)` and `applySpanned(..., byUser:)` send the affected display IDs on `userChoices` when the person chose the wallpaper. `AutomationManager` pauses the playlist and Time of Day on those displays only (`pausedDisplayIDs`) and shows a `PauseNotice`. Automatic changes, retries and restored assignments pass `byUser: false` and never pause.
- **Storage change (additive):** the pause is saved in `AutomationState.pausedDisplayIDs` (optional, so older files still decode). Starting or stopping a playlist clears it.
- **Automation is renamed Playlists** in the interface only. Type names (`AutomationManager`, `AutomationView`, `AutomationState`) and saved keys stay, so nothing migrates.
- **Mirrors:** a display can copy another (`mirrorSources`, UserDefaults `Aether.MirrorSources.v1`, additive). Choosing a wallpaper for the mirror itself removes its mirror.
- **Spanned video:** each display gets an `AVPlayer` with its own frame (`SpanLayout.videoFrames`), started together with `setRate(_:time:atHostTime:)`. Known limit: if one display pauses (covered) and resumes, it can drift out of step until the next span.
- **Intro at login** (`Aether.IntroWallpaper`) plays only when launch at login is on and the system has been up less than 10 minutes; the previous assignments are restored afterwards.
- **Previews decode at shown size** in four tiers (480, 960, 1600, 2400 px) with bounded caches.
- **Wallpaper Engine import** reads only `project.json` items of type video. Scene, web and application items are skipped because Aether does not run third-party code; this keeps the 0.61 rule that Scenes are media and settings only.
- **Popular by keeps** needs a new D1 table and endpoint. It is written as a plan (`Docs/plans/popular-by-keeps.md`) and not built until the owner approves it.

## Consequences

- A playlist never overrides a wallpaper the person just chose; the person resumes it when they want.
- Mirrors and the intro add two UserDefaults keys; nothing existing changes shape.
- The release is split into stage 1 (0.63 (57)) and stage 2 (0.63.1 (58)); the owner compiles each in Xcode, and one paid macOS check runs at the end.
