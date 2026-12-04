# 0010: One clock, one place for every setting (0.62)

Status: Accepted (owner, 3–4 December 2026)

## Context

Testing 0.61, the owner found the same settings in several places: a clock in Settings → Effects, a second "Its own clock" per wallpaper in the Effects tab, the cursor trail and light in both, transitions split between General and Effects, and repeated buttons. Effects added in the Effects tab only reached the desktop after the wallpaper was applied again.

## Decision

- **One clock design** for every wallpaper, edited in any wallpaper's Effects tab. The global `LivingSceneSettings.clock` is that design; positions per display stay in `clockPlacementByDisplay`.
- **Artist clocks:** a Scene with a clock design (catalog `scene.clock`, imported `.aetherscene`, Studio `clockDesign`) shows the artist's design until the user chooses Use My Clock. Those Scenes are stored in `Aether.ArtistClockOff.v1` (array of UUID strings) and synced through iCloud as `artistClockOff`.
- **Storage change (written plan):** 0.61 per-wallpaper clocks (`Aether.WallpaperClocks.v1`) are no longer read or synced. The data is left in place, not deleted, so nothing is lost if the decision is reversed. The new key is additive.
- **Settings → Effects removed.** Effects that change how the desktop looks live in the wallpaper's Effects tab; app-wide behaviour lives in Settings → Playback (one transition choice, saving energy, screen saver mode, battery frame rate, microphone) and Storage (caches).
- **Instant effects:** `WallpaperEngine.wallpaperDidChange(_:library:displayManager:)` updates the scene renderer or video overlay of every display showing the wallpaper, and moves a plain still to the renderer when it gains effects.
- **Playback quality defaults to Maximum.** Before 0.62 the default was saved even when never changed, so a saved Balanced moves to Maximum once (`Aether.PerformanceModeMigrated062`); Efficient and Maximum stay.
- **Scenes collection** lists catalog Scenes, imported `.aetherscene` files and the user's own imports with effects or a clock design, but not catalog wallpapers the user only added effects to.

## Consequences

- Users who set a different clock per wallpaper in 0.61 (TestFlight only) see the single clock instead.
- Fewer places to look; the Effects tab is the only place for how a wallpaper looks.
