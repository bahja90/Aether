# Library, imports and protected media

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

Owns local library state and validates readable media before accepting it. Imports copy into Wallpapers; unsupported native media can be normalized with AVFoundation. The extended converter hook is present but its binary is not bundled. Catalog media is validated and AES-GCM encrypted with a device-only Keychain key, then materialized into private session files.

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
