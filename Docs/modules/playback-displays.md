# Playback and displays

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

Desktop NSWindows render native stills, AVQueuePlayer/AVPlayerLayer video or Metal scene effects. Video Apply stages a candidate and waits for display readiness or a decoded poster before replacing the prior wallpaper. A true return from apply can mean preparation was accepted, not completed.

## Undo, trials and timed pauses (0.56)
- `WallpaperEngine` keeps up to 20 snapshots of `assignments`. A snapshot is captured on a user change (`recordHistory: true`); applies within 1.5 s share one snapshot. `undoLastChange` restores a snapshot with history and snapshot capture switched off.
- `startTrial` applies without history and reverts after 15 s unless `keepTrial` is called. Keeping records history and an undo step. Any normal apply during a trial keeps the trial wallpaper.
- `pause(for:)` sets `isManuallyPaused`. Timed pauses persist in `Aether.PauseUntil` and resume through a polling task that survives sleep. "Until next login" is not persisted, so the next launch resumes. Resuming by hand clears the timer.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: WallpaperEngine.swift, OriginalVideoPlayback.swift, DisplayManager.swift, SystemStateMonitor.swift, MetalSceneView.swift; Models/DisplayProfile.swift, CropPosition.swift and PlaybackPolicy.swift.

`WallpaperEngine.apply/restoreAssignments/reconcileDisplays/updatePlaybackPolicy`; `OriginalVideoPlayback.configure/setRate/setPlaying/decodedSourceFrame`; `DisplayManager.profile/screen`.

## Dependencies

App UI and automation call the engine; preferences and StoreKit affect policy/watermarks. Per-display assignment/history are in UserDefaults.

## Gotchas

Persistent hardware display UUIDs support reconnect and legacy numeric-ID migration. Preserve disconnected assignments. Original frames are timed at 0.5×–2×; there is no interpolation. Scene pacing follows each display; effect time progression must not depend on frame count. Pause conditions compose rather than allowing one resume to override another.

## Change together

If changing apply readiness or cancellation, check failed-apply preservation, repeated pending requests, player/window teardown and source-rate tests. If changing crop/display IDs, check history, automation, portrait pixels, scales and reconnect. Physical OS desktop behavior needs manual acceptance.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.

## Desktop window placement

`WallpaperEngine.makeDesktopWindow(frame:screen:)` creates each desktop-level window at a screen-relative origin and then sets the display's **global** frame with `setFrame`. `NSWindow(contentRect:…screen:)` interprets `contentRect` relative to the given screen, so passing `screen.frame` there double-offsets every display not at (0,0) and hides the wallpaper off-screen (bug in 0.53/0.54 on multi-display Macs). `DesktopWindowPlacementTests` guards this; CI runners have one display, so a physical two-display check is still required before release.
