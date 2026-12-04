# Automation

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

Persists Automation.json and polls on a 30-second main-loop timer. Playlists select available local media, optionally current favorites, and target a display. Schedules and day/night profiles use local Calendar time. Active playlists pause day/night behavior.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: AutomationManager.swift; Models/Automation.swift and Models/DayNightProfile.swift; Views/AutomationView.swift.

`createPlaylist/updatePlaylist/activate/stop/addSchedule/tick/setDayNight`.

## Dependencies

Depends on WallpaperLibrary, WallpaperEngine and DisplayManager; no background server scheduler or missing-media download exists.

## Gotchas

Intervals stay in whole minutes in storage; Minutes/Hours/Days are UI units. Clamp 1 minute to 365 days before arithmetic. Shuffle changes preserve countdown; changing interval reschedules it. Missing display/media is recoverable.

## Change together

If changing persisted fields, test old JSON, ID migration, invalid intervals and overflow. Check active playlist deletion, favorites changes, no immediate shuffle repeats and day/night boundaries. DST and actual sleep/wake timer behavior need physical tests.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.


## 0.61 additions

- **Time of day:** `DayNightProfile` gained optional dawn and dusk wallpapers and start times. `phase(at:)` returns the phase whose start is the latest one not after the time (wrapping past midnight); dawn and dusk count only with a wallpaper. Playlists still follow day and night.
- **Focus filter:** `AetherFocusFilter` (`SetFocusFilterIntent`) shows a wallpaper while a Focus is on and restores the previous assignments (`WallpaperEngine.applyForFocus/endFocus`).
- **Restore and sync:** `replacePlaylists(_:knownDisplayIDs:)`, `restore(from:knownDisplayIDs:)` and `exportedState()` serve backups and iCloud.

## 0.62 additions

- **Page:** `AutomationView` shows `DayTimeline` (phases from `DayNightProfile.segments`, wallpapers, schedule markers and the current time), `PlaylistCard`s and schedules. Page title `navigationTitle("Automation")`.
- **Timeline editing:** the Time of Day editor passes `editable` to `DayTimeline`; handles (`DayNightProfile.handles`) snap to 15 minutes (`snappedMinute(x:width:)`) and set starts with `setStart(_:minute:)`.
- **Playlists:** `PlaylistDetailView` reorders (missing wallpapers keep their place at the end), removes, adds (`AddToPlaylistView`) and edits name, interval and shuffle. A card accepts dropped `WallpaperDrag` payloads; favourites playlists ignore drops.

