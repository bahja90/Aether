# Library, imports and protected media

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

Owns local library state and validates readable media before accepting it. Imports copy into Wallpapers; unsupported native media can be normalized with AVFoundation. Catalog media is validated and AES-GCM encrypted with a device-only Keychain key, then materialized into private session files.

## Import type check, download queue and cleanup (0.56)
- `ImportFileType.classify` runs before any decoding. Known non-media types are refused with a clear message; known image or video extensions are accepted when the type is unknown.
- The download queue (`enqueueDownloads`) downloads one item at a time through `downloadWallpaper`. Pausing cancels the running item and puts it first in the queue; partial data is not resumed.
- `StorageCleanup.candidates` only ever selects catalog downloads (re-downloadable) that are not applied, not in a playlist, not favourites, and unused for 30 days. Download dates live in `Aether.CatalogDownloadDates.v1`. Downloads that existed before 0.56 get a full 30 days from first check.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: WallpaperLibrary.swift, ProtectedCatalogCache.swift, VideoCompatibility.swift, WallpaperAssetInspector.swift, PreviewImageCache.swift.

`WallpaperLibrary.importWallpaper`, `acceptCatalog`, `downloadWallpaper`, metadata setters and `delete`; `ProtectedCatalogCache.store/materialize/beginSession/finishSession`; `VideoCompatibility.prepare`.

## Dependencies

Views, engine restoration, automation and pack installation depend on stable wallpaper IDs and playable URLs.

## Gotchas

JSON backup must succeed before corrupt-state recovery writes. Session files are recreated on launch; never persist them as portable backups. Catalog metadata stays locked even if origin is forged. Deletion checks resolved parent ownership; personal copies go to Trash. Preview caches downsample rather than retaining full 6K images. Rediscovery after a missing/corrupt library runs at launch on the main actor, so it reads image headers only; exact video dimensions and palettes are refreshed asynchronously (`refreshRediscoveredMetadata`). Palettes always sample a ≤512-pixel thumbnail.

## Change together

If changing Codable fields, check legacy round trips, duplicate recovery, offline catalog merges and favorites. If changing storage or crypto, obtain an approved migration plan and verify Keychain, sandbox and failure paths. See ProductPolish, Pipeline, ContentProtection and Watermark tests.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.


## Files from other people (0.65.6)

`UntrustedMedia` opens every picture and video: allowed picture formats by content (JPEG, PNG, HEIC/HEIF, TIFF, WebP, GIF, BMP, AVIF), at most 300 megapixels, movies without references to other files or addresses. Symbolic links are followed before the checks. `SceneArchive.validate` refuses repeated names and bounds each size before adding them up. `BackupService` reads at most 32 MB and never restores consent, sync, login or upgrade state. See [security rules](../SECURITY.md).

## 0.61 additions

- **Scenes:** `SceneArchive` reads and writes `.aetherscene` packages (ADR 0009). Import goes through `importWallpaper(from:)`; Studio exports with a preview still and checks the 4K community rule.
- **Duplicates:** `DuplicateFinder` (size, then SHA-256 of size + first/last MB). Importing an identical file opens the existing wallpaper; Storage → Select Duplicates selects extra copies.
- **Backup:** `BackupService` (`.aetherbackup` property list). Never includes media or this Mac's identity.
- **Several at once:** `WallpaperLibrary.multiSelection` drives favourite, add to playlist and remove for a selection.
- **Search:** colour words and the colour filter use `ColorFamily` from each palette; recent searches are kept in `Aether.RecentSearches`.

## 0.63 additions

- `PreviewImageCache`: tiers 480/960/1600/2400 px (`tier(forPixels:)`), async `image(at:maxPixel:)`, bounded caches keyed by path and tier, `clear()` when the main window closes. `ScrollActivity` tells views when the gallery is scrolling.
- `WallpaperEngineImport` (File → Import Wallpaper Folder…): imports video items from folders whose wallpapers each carry a `project.json` (one item or a folder of items, two levels deep) and, since 0.65, videos placed straight in the chosen folder; refuses paths with `..` or absolute paths, renames imports to their titles, skips scene/web/application items. The app names no third-party product for this import (owner's choice, 10 December 2026).
- `Wallpaper.focusPoint` (optional) is the artwork's preferred crop for other screen shapes; marking it on the website and admin is not built yet.

## 0.63.3 additions

- `.aetherscene` may hold one `clip` file (MP4/MOV/M4V, ≤ 40 MB), written after the preview and returned as `Extracted.clip`.
- `ScenePreviewClip.recordStill` (offscreen Metal + AVAssetWriter) and `recordVideo` (first 6 seconds) make the clip during Studio's "Export Scene…".

## Two versions of a download (0.66)

`WallpaperLibrary.openCopy` gets one version of a catalog wallpaper, from the encrypted cache or by download; `downloadWallpaper` chooses the original when there is a signed purchase and falls back to the marked copy. `matchCopies` swaps downloaded files after a purchase or refund. The old playback file is deleted 30 seconds after the swap, its encrypted copy at once. `hasBurnedInMark` says which version `sourceURL` is and is never saved: every property of `Wallpaper` that must be saved is listed in `Wallpaper.CodingKeys`.
