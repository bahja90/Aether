# Automation (the Playlists page)

The page is called **Playlists** in the app since 0.63 (owner's decision, 4 Dec 2026); the code keeps the `Automation*` names.

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

Persists Automation.json and polls on a 30-second main-loop timer. Playlists select available local media, optionally current favorites, and target a display. Schedules and day/night profiles use local Calendar time. Active playlists pause day/night behavior.

**Your choice wins (0.63):** `WallpaperEngine.apply(..., byUser: true)` (and `applySpanned`, and keeping a tried wallpaper) sends the display IDs on `userChoices`. `AutomationManager.personChose(on:)` pauses the active playlist or Time of Day on those displays only (`pausedDisplayIDs`, saved as the optional `pausedDisplayIDs` field in Automation.json), shows a `PauseNotice` with Resume, and marks the playlist card and menu-bar menu "Paused". `resume(displayIDs:)`, starting a playlist (`activate`, also used by Focus filters) or `stop()` clear the pause. Previews, looking at a wallpaper in Quick Look and 15-second tries apply nothing by the person's choice (`byUser: false`), so they never pause anything.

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

- **Page:** `AutomationView` shows `DayTimeline` (phases from `DayNightProfile.segments`, wallpapers, schedule markers and the current time), `PlaylistCard`s and schedules. Page title `navigationTitle("Playlists")`; the playlists section is titled "Your Playlists".
- **Timeline editing:** the Time of Day editor passes `editable` to `DayTimeline`; handles (`DayNightProfile.handles`) snap to 15 minutes (`snappedMinute(x:width:)`) and set starts with `setStart(_:minute:)`.
- **Playlists:** `PlaylistDetailView` reorders (missing wallpapers keep their place at the end), removes, adds (`AddToPlaylistView`) and edits name, interval and shuffle. A card accepts dropped `WallpaperDrag` payloads; favourites playlists ignore drops.

## 0.67 additions

- **Rules for apps and saved setups** are on the Playlists page (`DesktopRulesView`), kept by `DesktopRules` (`Services/DesktopRulesManager.swift`), decided by `AppRulePolicy` (`Models/DesktopRules.swift`). App changes are followed with 0.7 s of delay, so ⌘Tab changes nothing. Order: Focus filter, rule, playlists and time of day; while a rule shows a wallpaper `AutomationManager.tick` waits.
