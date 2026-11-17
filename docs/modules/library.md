# Library and imports
Purpose: keep catalog metadata and personally imported media usable across launches.
Key files: Sources/Aether/Services/WallpaperLibrary.swift, WallpaperAssetInspector.swift, VideoCompatibility.swift, WallpaperPackInstaller.swift, ProtectedCatalogCache.swift; Models/Wallpaper.swift and WallpaperPack.swift.
Interfaces: WallpaperLibrary importWallpaper, downloadWallpaper, rename, setTags, delete and wallpaper(id:); inspect actual declarations before calling. Library state feeds gallery, studio, engine and automation.
Gotchas: catalog metadata stays publisher-managed even after download; local metadata has up to five normalized tags. Imports copy rather than modify original files. Deletion verifies managed ownership and symlink resolution. Corrupt/duplicate state is backed up. Changed media hashes must not inherit old asset metadata.
If changing import, also check decoding, playback copy cleanup, permission panels, failed-operation state and offline restart. If changing IDs/storage, check migration, favorites, history, assignments, playlists and recovery.
Tests: ProductPolishTests, PipelineTests, ContentProtectionTests, WatermarkTests. Physical sandbox and Keychain lifecycle remain manual.
