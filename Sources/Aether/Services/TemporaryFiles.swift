import Foundation

/// Files Aether makes again when needed: card pictures, small copies of imports and 3D depth maps. Settings →
/// Storage → Free Up Space shows their size and removes them (0.64.9). Wallpapers, imports,
/// effects and settings are never touched.
enum TemporaryFiles {
    /// The folders that count as temporary.
    static func folders() async -> [URL] {
        var result = [await DepthMapService.shared.cacheDirectory]
        if let thumbnails = RemoteWallpaperCatalog.thumbnailCacheFolder { result.append(thumbnails) }
        if let previews = PreviewDiskCache.folder { result.append(previews) }
        return result
    }

    /// Total size in bytes of the files in `folders`, including subfolders.
    static func size(of folders: [URL]) -> Int64 {
        var total: Int64 = 0
        for folder in folders {
            guard let items = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { continue }
            for case let url as URL in items {
                let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey])
                if values?.isRegularFile == true { total += Int64(values?.totalFileAllocatedSize ?? 0) }
            }
        }
        return total
    }

    static func currentSize() async -> Int64 {
        let folders = await folders()
        return await Task.detached(priority: .utility) { size(of: folders) }.value
    }

    /// Empties every temporary folder (the folders themselves stay) and returns the bytes freed.
    @discardableResult
    static func empty(_ folders: [URL]) -> Int64 {
        let before = size(of: folders)
        for folder in folders {
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for item in items { try? FileManager.default.removeItem(at: item) }
        }
        return max(0, before - size(of: folders))
    }

    /// Frees the preview memory and empties the temporary folders. Returns the bytes freed on disk.
    @MainActor
    static func freeUp() async -> Int64 {
        PreviewImageCache.clear()
        let folders = await folders()
        return await Task.detached(priority: .userInitiated) { empty(folders) }.value
    }

    /// "84 MB", in the user's language.
    static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
