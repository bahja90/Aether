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

Persistent hardware display UUIDs support reconnect and legacy numeric-ID migration. Preserve disconnected assignments. React to display changes through `DisplayManager.displaysChanged`, which fires after `displays` holds the new list; `$displays` fires before it, so a reconcile driven by it used the previous screens (the 0.65.2 lid-close bug). Count running displays with `connectedAssignments(on:)`, never `assignments.count`. Next and Previous change every display that shows a wallpaper inside `WallpaperEngine.together`, which holds each display's change until all are ready (at most `batchWait`) and tells the widget once; keep new apply paths going through `show(on:)` so they join it. What Next would show is decoded ahead by `PreparedWallpapers` (AppServices asks after changes settle); a still must be decoded exactly as `desktopPicture`/`SceneRenderer` would, or the prepared copy differs from a normal change. Original frames are timed at 0.5×–2×; there is no interpolation. Scene pacing follows each display; effect time progression must not depend on frame count. Pause conditions compose rather than allowing one resume to override another.

## Change together

If changing apply readiness or cancellation, check failed-apply preservation, repeated pending requests, player/window teardown and source-rate tests. If changing crop/display IDs, check history, automation, portrait pixels, scales and reconnect. Physical OS desktop behavior needs manual acceptance.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.

## Desktop window placement

`WallpaperEngine.makeDesktopWindow(frame:screen:)` creates each desktop-level window at a screen-relative origin and then sets the display's **global** frame with `setFrame`. `NSWindow(contentRect:…screen:)` interprets `contentRect` relative to the given screen, so passing `screen.frame` there double-offsets every display not at (0,0) and hides the wallpaper off-screen (bug in 0.53/0.54 on multi-display Macs). `DesktopWindowPlacementTests` guards this; CI runners have one display, so a physical two-display check is still required before release.

## Living Scenes (0.57)

When any Living Scenes feature is on, still wallpapers (not spanned slices) render through `MetalSceneView` instead of `ImageDesktopView`. The settings live in `LivingSceneSettings` (UserDefaults `Aether.LivingScene.v1`), and `WallpaperEngine.setLivingScene` applies them. Stills are re-applied only when the renderer requirement changes; otherwise open scene views are updated in place.

- Depth: `DepthMapService` (actor) makes and caches an 8-bit nearness map per image in Caches, see [ADR 0008](../decisions/0008-living-scenes-depth.md). The shader shifts each pixel by `tilt × (depth − 0.5)` with a small zoom so edges never show. The tilt follows the pointer with an eased spring (`TiltFollower`).
- Cursor trail and sparks: `CursorTrail` and `SparkField` simulate on the CPU and draw as an additive triangle strip and point sprites. They appear on desktop windows only, never in previews.
- Clock: `ClockFace` renders the text with AppKit into a small texture when the text changes. The shader composites it at a fixed depth (0.62), and nearer pixels hide it when "behind subject" is on. Placement uses the screen's visible frame and safe-area insets.
- Frames are presented only when something changed. Pause rules (`setPlaying(false)`) and Reduce Motion stop motion. A paused desktop keeps its last frame, so the clock also waits until playback resumes.


## 0.61 additions

- **Effects over videos:** `PlayerDesktopView.overlay` is a transparent `MetalSceneView` (`makeOverlay()`, shader flag `u[1].w`) drawing the trail, sparks, pointer light, clock and particle effects. Picture effects (`SceneLayerKind.needsPicture`: ripple, shimmer, sway, pulse, bloom, vignette) need a still and are skipped. Controlled by `LivingSceneSettings.effectsOnVideos`.
- **Effects library:** water ripple, heat shimmer and gentle sway move where the picture is read; lightning, colour pulse, soft bloom and vignette colour it. Shader indices 9–15.
- **Transitions:** `WallpaperEngine.transitionStyle` (fade, slow dissolve, slide) applies to every kind when `crossfadeEnabled`; slide moves the content view inside its own window so it never crosses displays.
- **Pause when covered:** `SystemStateMonitor.coveredScreens` (one layer-0 window over ≥97% of a screen's visible area; only window bounds are read). The engine pauses just that display (`playingState`, `applyPlaybackStates`).
- **Battery frame rate:** effects cap at 30 fps on battery (`lowerFrameRateOnBattery`).
- **Screen saver mode:** `idleScreen`, `showIdleScreenNow()`, `IdleActivity`. See ADR 0009.
- **Clocks (0.62, ADR 0010):** one clock design (`LivingSceneSettings.clock`) for every wallpaper, edited in any wallpaper's Effects tab, with colours and gradients, greeting, presets (`ClockPreset`) and a position per display (`clockPlacementByDisplay`). A Scene's author design (`Wallpaper.authorClock`) replaces it unless the Scene is in `ArtistClockStore` (Use My Clock). The global switch always decides whether a clock shows. 0.61 per-wallpaper clocks (`Aether.WallpaperClocks.v1`) are no longer read.
- **Instant effects (0.62):** `wallpaperDidChange(_:library:displayManager:)` pushes new layers, clock and author design to every display showing that wallpaper, and moves a plain still to the scene renderer when it gains effects. Call it after any change to a wallpaper's effects or clock design.
- **Quality (0.62):** Maximum by default; `migratedPerformanceMode(stored:defaults:)` moves a saved Balanced to Maximum once.
- **Memory (0.64.4):** desktop stills load at the size their display needs (`MetalSceneView.desktopPixelLimit`: covering size for Fill, fitting size for Fit, plus 8% for depth tilt), and the file is checked from its header (`WallpaperEngine.pictureSize(at:)`). The scene shader is compiled once per GPU and shared. Effect views keep two drawables. `DepthMapService` releases the Core ML model when no map is being made.
- **Measuring (0.64.3):** Help → Measure Performance (`PerformanceCheck`, `PerformanceCheckView`) samples memory (`ProcessMetrics.footprintBytes`, Activity Monitor's figure) and processor use once a second for three minutes, and counts skipped frames with a display link on the main window (`FrameClock`) while it is visible. `PerformanceSummary` splits window-open from wallpaper-only time and checks the targets: under 500 MB with the window, under 250 MB without, 95% of frames on time. Video decoding (VTDecoderXPCService) is a separate process and not counted. Nothing is sent or stored.

## 0.63 additions

- `apply(..., byUser:)` / `applySpanned(..., byUser:)` wrap `applyCore` / `applySpannedCore`; a user choice is sent on `userChoices` and removes a mirror for that display. Pass `byUser: true` only for a person's choice, never for retries, playlists or restores.
- Spanned video: `SpanLayout.videoFrames`, `PlayerDesktopView.spanFrame`, `applySpannedVideo`, `syncSpannedVideos` (all players start at a shared host time). Scenes can't span. A display that pauses and resumes can drift out of step (known limit).
- Mirrors: `mirrorSources` (`Aether.MirrorSources.v1`), `setMirror`, `mirrorChoices`, `copyToMirrors` at the end of `finishApply`.
- Intro at login: `introWallpaperID` (`Aether.IntroWallpaper`), `isLoginLaunch(uptime:launchAtLoginEnabled:)`, `playIntroIfNeeded`; the first playlist tick waits for it.
- Full screen: `SystemStateMonitor.fullScreenScreens` (per screen, refreshed on Space changes) joins covered screens; `PlaybackPolicy` gets `fullScreen: false` so only that display pauses.
- Quit: `shutDownForQuit()` on `willTerminateNotification`.
- HDR: `VideoSurfaceView` sets `wantsExtendedDynamicRangeContent` when available.
- Crop default: `cropPosition ?? saved crop ?? wallpaper.focusPoint ?? .center`.

## 0.63.3 additions

- Masks: `maskTexture` (r8Unorm, 2D array, one slice per active layer), filled by `uploadMasks` when the active layers' masks change; the shader multiplies each layer's strength by `masks.sample(s, puv, layer)` in picture coordinates.
- Uniforms are built by `sceneUniforms` (indices 0…12; 11 and 12 hold the eight sound bands). `renderOffscreen(into:time:)` draws a frame without a window for `ScenePreviewClip`.
- Visualiser: shader slot 16, after Vignette (15).
- Clock: `ClockFace.Lines.event` is drawn under the date when `showsNextEvent` is on and `CalendarLineBus` has an event.

## 0.64 additions (ADR 0013)

- Startup: `AppServices.start()` (called from `AppLifecycleDelegate` at launch) runs `prepareSession`, `restoreAssignments`, the intro and the first playlist tick, and watches display changes, wake and the pause settings. Nothing about playback depends on the main window any more.
- Covered displays: `SystemStateMonitor.refreshSoon()` runs on `NSWindow.didChangeOcclusionStateNotification` and on apps hiding, showing, deactivating or quitting, then again after 0.45 s and 1.1 s (minimise animations). The 3-second timer stays as a safety net.
- macOS desktop picture: `syncSystemDesktop` ("Match the macOS desktop picture to Aether") uses the user's own stills as they are and `DesktopStandIn.apply` for everything else: a sharp copy at the display's size (≤ 3840 px), watermarked unless removed (0.64.2; 0.64 used a blur). `refreshSystemDesktopPictures` replaces the copies after a purchase.
- Screen savers per display (Screen Saver page in the sidebar since 0.64.2): `IdleScreenSettings.screenSavers` / `screenSaver(for:)` / `setScreenSaver(_:for:)`; `WallpaperEngine.screenSaverPicks()` and `ScreenSaverWindows` show a chosen wallpaper in its own window above everything; other displays raise their desktop window as before. `screenSaverLibrary` and `screenSaverDisplays` are set by `AppServices`.

## 0.67 additions

- **Colors:** `Wallpaper.colorLook` (`ColorLook`, bounded). Stills go through the scene shader or `ColorLookFilter`; videos get an `AVVideoComposition` from `LiveColorLook` only when they have a look, set on every item of the looper. `WallpaperEngine.refreshLook` updates open windows at once and the macOS desktop picture after 600 ms.
- **Water rings:** `ClickRipples` in `MetalSceneView` (at most 4, 2.2 s each); `updateClickMonitor()` starts and stops the global monitor; `DesktopClick.reachesDesktop` decides from window positions.
- **Sound:** `updateSoundNeed()` tells `AudioReactiveMonitor` whether a playing wallpaper has a sound effect; only then does `SystemAudioTap` run.
- **Rules for apps:** `showForApp/endAppRule/setPausedForApp`. The snapshot from before the rule is stored in `Aether.AppRuleSnapshot` and restored at quit or at the next launch.
