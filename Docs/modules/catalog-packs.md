# Catalog and publisher packs

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

Pinned R2 catalog is schema v3, bounded to 2 MiB and 1–1000 unique entries; assets require exact hashes/sizes, allowed HTTPS origin and media extensions. Assets are capped at 512 MiB. Both checked-in catalogs currently contain 49 entries. Packs instead use reviewed local JSON, bounded HTTPS downloads and import one file at a time.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: RemoteWallpaperCatalog.swift, WallpaperPackInstaller.swift; Models/Wallpaper.swift and Models/WallpaperPack.swift.

`RemoteWallpaperCatalog.decode/validate/fetch/download/verify`; `WallpaperPack.validate`; `WallpaperPackInstaller.install`.

## Dependencies

WallpaperLibrary consumes catalog data; browsing depends on stable IDs, author/tags/category; app resources provide offline bootstrap. Content/inventory.mjs and Packaging/prepare-r2-catalog.py are publisher tooling.

## Gotchas

Changing GitHub does not publish the R2 catalog. Uploading an object alone does not add an entry. Pack failure preserves prior successful imports; it is not transactional. Pack license text and manifest hashes do not prove publisher identity or permissions.

## Change together

If changing asset bytes, update size/hash/dimensions and both catalog copies together; preserve IDs and provenance and review rights separately. Check host/redirect policies, bad refresh preservation, local-ID collisions and pack partial failures. Read ../CONTENT_RIGHTS_WORKFLOW.md and ../CONTEXT_AUDIT.md.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.

## 0.56 catalog fields and limits
- `authorURL` (optional, https only, ≤ 200 characters) credits a community artist's website. An invalid value rejects the manifest, as with any other field.
- Community wallpapers use `collection: "Community"`; the app shows them in the Community section and on artist pages.
- `maximumAssetBytes` is 2 GB in 0.56, but 0.54 and 0.55 still allow 512 MiB and reject the **whole** manifest above that. Keep every asset ≤ 512 MiB until those versions are rarely used.

## Card pictures (0.64.7)

Library card pictures (`thumbnailURL`) are downloaded once and kept in `Caches/RemoteThumbnails` (SHA-256 of the address as file name, newest 400 kept, 2 MB limit per picture). macOS may clear the folder; Aether then downloads them again. In memory they are decoded at the card's size (`PreviewImageCache.pixelTiers`, 640 px for a card on a Retina screen) in a 48 MB cache keyed by address and size.

Pictures of the user's own wallpapers and video posters are kept as small JPEG copies in `Caches/Aether/Previews` at the size shown (`PreviewDiskCache`, 0.64.9): the file name is a SHA-256 of the path, file size, modification date and size, so an edited file gets a new copy; at most 600 are kept (oldest removed at launch); pictures with transparency are not copied. Settings → Storage → Free Up Space empties this folder, `Caches/RemoteThumbnails` and the depth maps.

## Fan art (0.65.2)

Catalog art that shows a third-party game, film or show carries `"fanArt": {"work": "...", "owner": "..."}`. The app shows "Fan art" and "Unofficial fan art of <work>. Not made, approved or endorsed by <owner>." in Details, and the entry is tagged "Fan art". Never give such art a neutral title to hide what it shows (App Review 5.2.1/5.6). `Packaging/appstore-compliance-check.py` enforces the notice for known franchises and keeps `Content/catalog.json` identical to the bundled copy. Labelling does not grant rights: the art is still unlicensed (UNVERIFIED rights), which App Review may reject under 5.2.1.

## Watermarked copies and originals (0.66)

`remoteAsset.clean` (`sha256`, `byteCount`, `extension`) is optional. With it, the public file has the watermark inside the picture and the original comes only from Aether's server (ADR 0017). `validate` refuses an entry whose two versions have the same checksum. Without it an entry works as before. The Observatory on the website writes this key; `Packaging/prepare-r2-catalog.py` refuses a catalog that has it, because the script reads originals from a folder and would publish their checksums as the public file.
