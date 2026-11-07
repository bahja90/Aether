# Wallpaper pack manifests (0.42 experimental)

Aether → Wallpaper Packs opens a local JSON manifest, displays publisher/rights metadata, and downloads media only after the user clicks Download and Import Pack. There is no built-in production catalog endpoint yet.

Schema example only: these example URLs, byte count and checksum do not identify real downloadable artwork. Replace every value with publisher-controlled, authorized content before distributing a manifest.

```json
{
  "id": "publisher.original-anime-pack.v1",
  "title": "Original Anime Landscapes",
  "author": "Your studio",
  "license": "Personal wallpaper use; see publisher terms",
  "licenseURL": "https://example.com/wallpapers/license",
  "assets": [
    {
      "id": "moonlit-station",
      "title": "Moonlit Station",
      "category": "Anime",
      "url": "https://example.com/wallpapers/moonlit-station.png",
      "sha256": "0000000000000000000000000000000000000000000000000000000000000000",
      "byteCount": 1234
    }
  ]
}
```

- Maximum manifest size: 256 KiB; 1–12 uniquely identified assets; 256 MiB per file; 1 GiB total declared media.
- Assets and license links must use HTTPS without embedded credentials. Redirects are rechecked for HTTPS; localhost/.local destinations are rejected.
- Supported media: PNG/JPEG/HEIC/WebP/TIFF and MP4/MOV/M4V/HEVC. There are no ZIP archives or executable scene scripts.
- Downloads stream to temporary files with a byte limit. Exact byte count and lowercase SHA-256 must match before media inspection/import.
- Metadata/checksums do not authenticate a publisher or establish content rights. Open manifests only from trusted sources.
- Cancel/error preserves earlier successful imports and reports the partial result; it is not an all-or-nothing transaction. Each imported media file is app-owned and can be moved to Trash.
- Current importer does not retain pack-install receipts across launches or deduplicate re-imports. Distribution hosting, verified publisher identity, premium purchase enforcement and signed pack manifests are not included.
- Test redirects, cancellation, interrupted downloads, wrong hashes, content-length mismatch, unsupported/corrupt media and disk-full conditions with a controlled HTTPS host before production use.

Production artwork must have explicit distribution rights. Ship actual source dimensions and orientation-specific compositions; do not label the bundled 1672 × 941 concepts as native 6K art.
