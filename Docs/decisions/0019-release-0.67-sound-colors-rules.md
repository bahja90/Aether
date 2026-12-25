# 0019 — Sound from the Mac, colors, desktop clicks, app rules and saved setups

Status: Accepted
Date: 24 December 2026
Evidence / owner approval: the owner asked on 24 December 2026 to look at the best wallpaper apps, see what Aether is missing and add it. He approved the merge on 25 December 2026 (pull request 66).

## Context

The comparison covered the best-known wallpaper apps on Windows and the Mac. Aether already had scenes, effects, playlists, per-display wallpapers, screen savers and clocks. What several of them have and Aether missed: effects that follow the computer's own sound (Aether knew only the microphone), wallpapers that answer to a click, colors the person can change, rules per app, and saved arrangements for all displays.

## Decision

- **Sound:** a private Core Audio process tap (macOS 14.2) with a private aggregate device that contains only the tap. It stays off until the person turns it on, needs macOS's own permission, runs only while a sound effect is visible and playing, and keeps only a loudness and eight levels. It uses the existing audio-input entitlement.
- **Clicks:** a global mouse-down monitor, which needs no permission, runs only while a renderer that shows rings is playing. Window positions decide whether the click reached the desktop; titles and contents are never read.
- **Colors:** one bounded 3 × 4 color matrix (`ColorLook`) used by the scene shader, the video filter and the picture filter, so all places look the same. Videos without a look keep the direct path from the decoder. The watermark is drawn after the look everywhere.
- **Rules:** the running and frontmost apps come from `NSWorkspace`. A Focus filter goes before a rule, a rule before playlists, and the person's own choice stays. The wallpapers from before a rule are saved, so they return after a crash or quit too.
- **Setups** store display assignments under a name; displays that are missing are skipped.

## Alternatives considered

- Web pages as wallpapers: left out. Security rule 5 forbids web views and scripts; changing it is the owner's decision.
- Screen recording to get the sound: rejected, it asks for far more than the sound.
- Live video on the lock screen, album art of the playing song, hiding desktop icons: macOS has no public way for an App Store app, or has its own setting.
- Weather: needs a paid service or the owner's Apple Developer account.

## Consequences

- Mac owners on macOS 14.0 and 14.1 see only the microphone.
- A video with a look costs more energy than one without, because each frame passes the filter, and an HDR video plays in standard range while it has one.
- App Review must hear about the sound permission; the notes are in `Packaging/MONETIZATION_AND_TESTFLIGHT.md`.
