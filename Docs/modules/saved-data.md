# Saved data: what Aether keeps, where, and how it is upgraded

Every place Aether keeps data between launches. A pull request that changes the format or meaning
of anything here must say so (the PR template asks), add an upgrade step to `UpdateCoordinator`
when existing data needs changing, and keep `Tests/Fixtures/0.64.15/` loading.

Rules (from the [update safety plan](../plans/update-safety.md), approved 10 December 2026):

- New fields are optional; old files must keep loading. Never delete or rewrite user data
  without an owner-approved written plan.
- Upgrade steps live in `UpdateCoordinator.standardSteps`, numbered, run once each, in order.
  The level reached is `Aether.MigrationLevel`. A failing step is recorded in
  `Aether.MigrationFailure` and retried at the next launch; later steps wait for it.
- A fresh install (no `Aether.CompletedOnboarding` and no `Library.json`) starts at the latest
  level and runs no steps.
- SwiftPM test and smoke runs use an isolated folder (`AppDataLocation.isIsolated`) and an
  in-memory catalog key, never the real ones.

## Files in `~/Library/Application Support/Aether/` (`AppDataLocation.supportFolder`)

| File | Owner | Format | Notes |
| --- | --- | --- | --- |
| `Library.json` | `WallpaperLibrary` | JSON `LibraryState` (imported wallpapers, favourites, tags, playback rates, Scene effects and layers, colors per wallpaper (`colorLooks`, 0.67, optional), first-seen catalog dates) | Optional fields since 0.5x. `contentOrigin` of an import that is an exact copy of a catalog wallpaper is `catalog` (0.65.6; the file itself is untouched, older versions read it). Downloads that were not opened at launch are written back unchanged. An unreadable file is copied to `Library-recovery-<uuid>.json` before anything is written |
| `Wallpapers/` | `WallpaperLibrary` | Imported copies of the user's pictures and videos | Originals outside this folder are never moved or deleted |
| Protected downloads | `ProtectedCatalogCache` | Encrypted catalog wallpapers (AES-GCM with the catalog key) | Opened on first use after launch, off the main thread. Named by checksum, so since 0.66 the copy with the watermark and the original are separate files; the one that doesn't fit the purchase is removed once the other has arrived |
| `Catalog-cache.json` | `WallpaperLibrary` | Last catalog manifest | Can be rebuilt from the network |
| `Automation.json` | `AutomationManager` | JSON playlists and schedules | Synced to iCloud when iCloud sync is on |
| `DesktopStandIn/` | `DesktopStandIn` | macOS desktop picture copies (clean or watermarked) | Rebuilt as needed |
| `ActiveSession` | `AppLifecycleDelegate` | Marker for crash recovery | Removed on a normal quit |

## Standard settings (`UserDefaults.standard`, keys start with `Aether.`)

| Keys | Owner |
| --- | --- |
| `DisplayAssignments.v1`, `MirrorSources.v1`, `KnownDisplays.v1`, `WallpaperHistory.v1`, `PauseUntil`, `PerformanceMode`, `Muted`, `PauseOnBattery`, `PauseForFullScreen`, `PauseWhenCovered`, `MirrorToNewDisplays`, `Crossfade`, `TransitionStyle`, `SyncSystemDesktop`, `IntroWallpaper` | `WallpaperEngine` |
| `CompletedOnboarding`, `LastSeenVersion` | onboarding, What's New |
| `LastRunVersion`, `LastRunBuild`, `MigrationLevel`, `MigrationFailure` | `UpdateCoordinator` |
| `LaunchAtLoginWanted` | `LaunchAtLoginManager` (the user's choice, kept apart from macOS's registration) |
| `ShowMenuBar`, `RestoreOnLaunch`, `Appearance`, `AnimatePreviews`, `WallpaperColors`, `LibrarySort`, `RecentSearches`, `AutoCleanDownloads`, `SceneFPS`, `LivingSceneSettingsChanged`, `GlobalHotKeys.Enabled`, `Notify.*`, `Review.*` | Settings and views |
| `ShareUsage`, `CountDownloads` (0.66.1, not in backups), `CommunityID`, `OwnRatings` | `CommunityStore` (anonymous) |
| `DisplaySetups.v1`, `AppRules.v1` (0.67, JSON lists, in backups; entries that can't be read are skipped) | `DesktopRules` |
| `AppRuleSnapshot` (0.67, not in backups: the wallpapers to bring back when a rule ends) | `WallpaperEngine` |
| `MacSoundEffects.v1`, `SoundSource.v1` (0.67, not in backups) | `AudioReactiveMonitor` |
| `iCloudSync` | `CloudSyncService` |
| `LastSection` | Removed by upgrade step 2 (0.65): the app opens on Discover |

## Shared with the widget (app group `<team prefix>com.bahja90.aether.shared`)

`WidgetSnapshot` (file `Sources/Aether/Shared/WidgetSnapshot.swift`, built into both targets):
keys `title`, `animated`, `paused`, `displays`, `updated`, `schemaVersion` (now 1; missing = 0,
still read), `appVersion`, plus `now-showing.jpg` in the group container. A snapshot with a newer
schema than the widget knows shows the "Open Aether" state. The app writes it again at every launch.

## iCloud key-value store (only with iCloud sync on)

`favorites`, `playlists`, `effects`, `clockPresets`, `artistClockOff` (`CloudSyncService`).

## Keychain

The catalog key (service `com.bahja90.aether.catalog-cache`, account `AES-GCM-v1`): since 0.65 in the
data-protection keychain. A key found only in the login keychain is copied over once and left in
place; a new key is created only when neither has one. Read lazily, never at launch.

## Caches (`~/Library/Caches/`, safe to delete)

Card previews (`PreviewDiskCache`), catalog thumbnails (`RemoteWallpaperCatalog`), depth maps
(`DepthMapService`).
