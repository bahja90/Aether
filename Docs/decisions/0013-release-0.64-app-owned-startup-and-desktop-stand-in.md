# 0013: Start with the app, the macOS desktop picture following Aether, screen savers per display (0.64)

Status: Accepted (owner's decisions and "build 0.64", 5 December 2026)

## Context

The owner reported three things after restarting his Mac (5 December 2026):

1. Aether started at login but no wallpaper appeared until he clicked the Dock icon.
2. While restarting, and on the login screen, macOS showed his own (red) desktop picture.
3. There was no way to choose screen savers separately, or per display.

Cause of 1: restoring wallpapers, playlists, the menu-bar icon, shortcuts and widget buttons ran in `.task` blocks of the main window. macOS does not reopen a window that was closed when the Mac restarted, so none of it ran.

Cause of 2: when Aether is not drawing the desktop (quitting, a force quit, restarting) macOS shows its own desktop picture, and the login window always uses it. No app can draw on the login window.

## Decision

- **`AppServices`** owns the app's long-lived objects (library, engine, displays, playlists, system monitor, preferences, launch at login). `AppLifecycleDelegate.applicationDidFinishLaunching` calls `AppServices.shared.start()`, which runs once and does what the window used to do. The window's `.task` calls it too as a fallback; later calls do nothing.
- **`DesktopStandIn`** (owner's choice: blurred copy, not a colour gradient): with "Match the macOS desktop picture to Aether" on (default on), the user's own still images are set as they are (unchanged rule, `SystemDesktopSync.isEligible`) and every other wallpaper as a copy made from a ≤ 360-pixel picture with a Gaussian blur, saved under `Application Support/Aether/DesktopStandIn/` (one file per display; older ones are removed). The blur keeps the colours and mood without leaving a usable copy of an artist's work outside Aether, so it replaces the 0.55 rule "catalog wallpapers are never copied out" with "only a blurred copy leaves".
- **Screen savers per display:** `IdleScreenSettings.screenSavers` is an optional display-ID → wallpaper-ID map (additive; older versions ignore it and older settings decode with none). `ScreenSaverWindows` shows each choice in its own `.screenSaver`-level window, so assignments and the desktop never change. Displays without a choice raise their desktop wallpaper, as before.
- **A real macOS screen saver** (System Settings → Screen Saver) and video on the lock screen are researched separately before anything is built (UNVERIFIED for App Store apps).

## Update, 0.64.2 (owner, 5 December 2026)

- **Clear, not blurred.** The owner saw the blurred copy in macOS's own screen saver and lock screen and asked for it to be clear. `DesktopStandIn` now writes a sharp copy at the display's size (at most 3840 px on the long side). To keep rule 6 (only a verified purchase removes the watermark), the Aether Engine watermark is drawn into the copy unless Support This Art was bought; after a purchase or restore the copies are replaced. The copy stays in Aether's own container and is only used as the desktop picture, which the content terms allow ("let users display it as a personal wallpaper").
- **Screen Saver page** moved from Settings to the main sidebar so people find it.

## Consequences

- Wallpapers come back after a restart without opening the window; reopening the window no longer restores twice.
- Restarts, force quits, the lock and login screens and macOS's screen saver show the wallpaper (sharp since 0.64.2).
- `Application Support/Aether/DesktopStandIn/` holds at most one JPEG per display (up to 4K since 0.64.2).
- App Privacy answers are unchanged: the blurred copy stays on the Mac.

## Update, 0.64.4

The owner chose a screen saver for his display but still saw his wallpaper on the lock screen; he
calls the lock and login screens "the screen saver". Two changes:

- Choosing a screen saver on the Screen Saver page switches "Start the screen saver when the Mac
  is idle" on (it was off by default, so Aether's own screen saver never started).
- While the Mac is locked or macOS's own screen saver runs, Aether sets the macOS desktop picture
  of each display that has a screen saver of its own to that screen saver (a still copy, made like
  the desktop copy and kept apart from it), and puts the wallpaper's copy back on unlock. It
  listens to macOS's public distributed notifications `com.apple.screenIsLocked`,
  `com.apple.screenIsUnlocked`, `com.apple.screensaver.didstart` and `com.apple.screensaver.didstop`;
  no permission is needed. The "macOS Desktop Picture" setting turns this off with the rest.

Not done: the login screen after a restart. Aether isn't running then, so macOS shows the last
desktop picture, which is the wallpaper. Whether the lock screen redraws with a picture set after
it locked: UNVERIFIED until tested on the owner's Mac.
