# Plan: updates that repair themselves (proposed for 0.65, batch 1)

Status: **approved 10 December 2026, built in 0.65.0 (81)** (preflight passed on the owner's Mac on
10 December 2026, 288 tests). Differences from the plan: the widget data is a shared `WidgetSnapshot` file in
both targets instead of an `AetherWidgetCore` target, and there is no XCUITest target yet (window
and Settings checks stay manual QA rows). See [ADR 0015](../decisions/0015-release-0.65-update-safety.md)
and [saved data](../modules/saved-data.md).

## Problem

Two problems in 0.64 appeared only after an update, on the owner's Mac:

1. After installing 0.64.13 and logging in, Aether started without a window and the Dock icon
   did not open one (fixed in 0.64.14, with a unit test for the window check).
2. After installing 0.64.15 the desktop widgets stayed on the grey placeholder. On the owner's
   Mac the widget extension itself was healthy (it drew all three sizes successfully); the
   desktop could not look it up ("could not be looked up", bundleStubNotSupported) because
   Launch Services still held records of 17 deleted Xcode copies, one with the same version
   and build. That is a developer-Mac problem, caught from now on by
   `preflight.sh --install-check`, which reads `lsregister -dump` (pluginkit listed only the
   right copy). Users who update from the App Store don't have those copies, but they can
   still end up with a widget that never refreshed or saved data written by an older version.
   The changes below are that second line of defence; they would not have fixed the
   Launch Services case.

Today the app has no idea it was just updated (only What's New compares versions), so nothing
re-checks widgets, the login item or saved data after an update.

## Changes

### 1. Update check on every launch (`UpdateCoordinator`, new)

Runs once, early in `applicationDidFinishLaunching`, before the window or wallpapers start.

- Reads the version and build that last ran (`Aether.LastRunVersion`, `Aether.LastRunBuild`).
  Fresh install, same version and update are three separate paths.
- On an update: runs numbered, repeatable migration steps (`Aether.MigrationLevel`). A step that
  changes the library or playlists first makes a backup with the existing backup service. A
  failing step keeps the old data, records the failure in local diagnostics and is retried on the
  next launch; the app still starts.
- Refreshes the widget (below) and the login item (below).
- Records the new version and build only after everything above finished.
- No network, no environment variables, no remote switches: the same code runs for reviewers and
  users (guideline 5.6).

### 2. Widgets that cannot stay stale

- On every launch (not only on updates), `WidgetBridge` writes its shared state again, makes a
  new picture and reloads all widget timelines, even when the wallpaper did not change. Today it
  skips that when nothing changed since the last publish in the same run.
- The shared data gets a `schemaVersion` and the app's version, so a future widget can tell old
  data from new and fall back to the "Open Aether" state instead of showing something wrong.
- The widget asks to be refreshed again after 30 minutes (`.after`) instead of never
  (`.never`), so one missed reload heals by itself. Reading the shared data is a few bytes and a
  small picture, so this costs nothing measurable.

### 3. Launch at login stays on

- The app remembers that the user turned launch at login on (`Aether.LaunchAtLoginWanted`), since
  macOS's own status is the only record today.
- After an update, if the user wanted it but macOS reports it off, the app registers it again;
  if macOS needs the user's approval, Settings → General shows a short note with a button to open
  Login Items. It never turns it on for someone who didn't ask.

### 4. Launch never waits on the keychain (#37)

Found in the first preflight run: the catalog cache key is read from the file-based login
keychain on the main thread during launch. A binary that is not on the item's access list (a
development build, or any future signing change) gets a password prompt before any window or
wallpaper appears. Move the key to the data-protection keychain with the app's access group,
migrate it once, and read it lazily off the main thread when a protected download first needs it.
The smoke test gets an isolated data folder and key in the SwiftPM build (#38).

### 5. A written contract for saved data

`Docs/modules/` gets one page listing every place Aether keeps data (library file, playlists,
display assignments, standard settings, shared widget data, iCloud keys, caches) with its owner
and format version. Every PR that changes one of them must say so (the PR template asks).

## Automated tests

| Test | Where | Catches |
| --- | --- | --- |
| Update paths: fresh install, same version, update from 0.64.15, failed step retried, running twice changes nothing | `swift test` (new `UpdateCoordinatorTests`) | Lost settings, repeated migrations, a failed update blocking launch |
| Migration from a saved 0.64.15 data set (synthetic library, playlists, settings and widget data in `Tests/Fixtures/0.64.15/`, no real user data) | `swift test` | Data written by the previous App Store version not loading |
| Widget: entries for empty, paused and full shared data; widget refreshed on launch; `schemaVersion` mismatch falls back to the "Open Aether" state | `swift test`, after moving the widget's provider and views into a small `AetherWidgetCore` target that both Xcode and SwiftPM build | Widgets stuck or showing old data |
| Widget layout at small, medium and large with short and very long titles: title, status and buttons stay inside the widget | `swift test` (renders the views off screen) | The clipped "etaway" / "ume" controls |
| Login item: wanted + off after update → registered again; not wanted → untouched; approval needed → note shown | `swift test` with the system call behind a small protocol | Launch at login silently lost |
| Dock reopen after a login launch that never created a window | `swift test` (extends the 0.64.14 window tests) | The 0.64.13 Dock bug |
| UI tests: launch, close and reopen the window, smallest window size with every main page reachable, onboarding skip, every Settings page | New `AetherEngineUITests` target (XCUITest), run by `preflight.sh` on the Mac only | Clipped or unreachable controls, window lifecycle |
| Launch does not touch the keychain; the key is migrated once to the data-protection keychain | `swift test` with the keychain behind a small protocol | Launch blocked by a password prompt (#37) |
| App Store compliance | `appstore-compliance-check.py` (exists) in preflight and the Linux PR check | Hidden or environment-switched code |

UI tests run against a separate **Testing** build configuration. The App Store Release
configuration stays free of any test hooks, and the compliance check keeps verifying that.

## Not in this plan

- Cleaning up Launch Services records on users' Macs: an App Store app can't and shouldn't do
  that. `preflight.sh --install-check` covers the developer Mac, where the problem came from.
- Any change to purchases, prices or the products.

## Size

About one release's development stage: the update check and widget changes are small; most of
the work is the tests, the widget code split and the UI test target. It is meant to ship as the
first part of 0.65 so every later release is checked by it.
