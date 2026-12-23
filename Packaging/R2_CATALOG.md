# R2 wallpaper library

Aether 0.46 replaces its bundled concept collection with the public R2 library.

- Bucket: `aether-storage`
- Catalog: https://cdn.aetherart.app/catalog.json (custom domain, cached; connected 2 Dec 2026, minimum TLS 1.2)
- Legacy development URL, still enabled: https://pub-d4eb33962237430cb93ba7ef5996bdda.r2.dev/catalog.json
- Current collection: 16 stills (5504 × 3072) and Sakura Sanctuary video (3840 × 2160).
- Original objects remain in R2. Only catalog metadata ships in the application; gallery previews are small JPEGs.
- Download & Apply verifies the expected byte count and SHA-256 before saving the original in the app's `CatalogMedia` folder. Subsequent playback is local. Personal imports are retained separately.
- Refresh Library fetches the manifest; a validated cached copy and the bundled bootstrap support offline browsing. Downloaded media remains playable offline.
- Catalog downloads retain catalog watermark/purchase rules. Personal imports retain their existing rules.

## Watermarked copies (0.66)

Once the catalog is switched over, the public bucket holds only copies with the watermark inside the picture, and thumbnails. The originals are in the private bucket. Add and change wallpapers in the Observatory (`aetherart.app/admin`): it makes the marked copy of a still. For a video run

```sh
swift Packaging/mark-wallpaper.swift original.mp4 marked.mp4
```

on a Mac, look at the result, and choose it under "Watermarked copy". **Never upload an original to the public bucket**, and don't use the script below on a catalog that has `clean` entries (it refuses).

## Adding or changing wallpapers

Uploading a new object alone does not add it to Aether. Update `catalog.json` too. Keep existing wallpaper IDs stable. Each entry must use `contentOrigin: "catalog"`, have no `sourceURL` or `previewResource`, and provide a `remoteAsset` object with the exact public URL, thumbnail URL, original SHA-256 and original byte count. Variants must record the original pixel dimensions. Use an actual JPEG poster for videos, not the MP4 as its thumbnail.

Generate a matching catalog and previews from a local copy of the originals:

```sh
python3 -m pip install Pillow
# ffmpeg and ffprobe must also be installed for video posters.
python3 Packaging/prepare-r2-catalog.py --assets-folder /path/to/originals --output /path/to/publish
```

The script uses `Sources/Aether/Resources/catalog.json` as the metadata list. To add an entry, copy one in that file, set a new stable UUID, title/category/kind and exact remote filename first. The script recalculates dimensions, checksums, byte counts, variant IDs and poster URLs. Supported categories are defined in `WallpaperCategory`. Check the resulting images and JSON, then upload all generated previews and `catalog.json` to the bucket root, replacing the previous manifest only after its objects are available. Refresh Library in Aether. No app update is needed for additions using the same manifest schema and host.

## Production hosting

The bucket is served from the custom domain `cdn.aetherart.app`. From 0.55 the app trusts both hosts, fetches from the CDN first and falls back to `r2.dev` for the same object path; integrity is always checked by size and SHA-256.

**Migration rule:** 0.54 and earlier trust only the `r2.dev` host. Keep the published manifest's asset URLs on `r2.dev` and keep the `r2.dev` development URL enabled until 0.54 is no longer in use; then publish manifests with `cdn.aetherart.app` URLs and disable `r2.dev`. Do not put S3 API tokens or secret keys in the app. Native macOS downloads do not require a CORS rule.

## Updating Xcode and TestFlight

Pull the latest `main` source (or download the repository ZIP and open its `.xcodeproj`). Confirm version 0.46 and use a build number higher than every previous upload. Keep bundle ID `com.bahja90.aether` and your enrolled developer team. Product → Archive → Distribute App → App Store Connect → Upload. Wait for processing, then add the new build to the relevant TestFlight group. An already installed 0.45 build will not read the R2 catalog until the updated app is installed.
