# 0002 — Catalog integrity and local cache
Status: observed. Evidence: RemoteWallpaperCatalog.swift, WallpaperLibrary.swift, ProtectedCatalogCache.swift; title-renaming commit 837b51d.
Context: remote content changes must not corrupt personal imports or bind cached bytes to the wrong asset.
Decision: stable IDs, validated HTTPS manifest/download sizes and SHA-256, last-valid cache, AES-GCM at rest with device-only Keychain key and session plaintext.
Alternatives considered: plaintext permanent cache or trusting filenames are retrospective comparisons, not documented historical deliberations.
Consequences: offline playback and integrity checks, key-loss/migration tradeoffs; public URLs remain accessible. Renames preserve provenance and do not establish rights.
