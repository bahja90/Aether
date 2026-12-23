import Foundation

/// Recognises an exact copy of an Aether wallpaper among the person's own files (0.65.6).
///
/// Catalog art carries the Aether Engine watermark until Support This Art removes it; personal
/// imports don't. Importing a copy of a catalog file must not turn it into a personal import, so
/// a file with the same size as a catalog wallpaper is compared with that wallpaper's SHA-256.
/// The size is compared first, so a person's own files are practically never read for this, and
/// only identical files count, so a person's own picture is never marked by mistake.
enum CatalogArtMatcher {
    struct Asset: Sendable, Equatable {
        let id: UUID
        let byteCount: Int64
        let sha256: String
        /// The public copy with the watermark inside the picture (0.66), not the original.
        var hasBurnedInMark = false
    }

    struct Candidate: Sendable {
        let id: UUID
        let url: URL
    }

    static func assets(in wallpapers: [Wallpaper]) -> [Asset] {
        wallpapers.flatMap { item -> [Asset] in
            guard let asset = item.remoteAsset else { return [] }
            let published = Asset(id: item.id, byteCount: asset.byteCount, sha256: asset.sha256.lowercased(),
                                  hasBurnedInMark: asset.clean != nil)
            guard let clean = asset.clean else { return [published] }
            return [published, Asset(id: item.id, byteCount: clean.byteCount, sha256: clean.sha256.lowercased())]
        }
    }

    /// The catalog file (either version) that is identical to `url`, or nil. Throws when the file has a
    /// catalog wallpaper's size but can't be read, so "unknown" is never taken for "personal".
    static func match(_ url: URL, among assets: [Asset]) throws -> Asset? {
        let size = try SceneArchive.size(of: url)
        let sameSize = assets.filter { $0.byteCount == size }
        guard !sameSize.isEmpty else { return nil }
        let digest = try SceneArchive.sha256(of: url)
        return sameSize.first { $0.sha256 == digest }
    }

    struct Result: Sendable, Equatable {
        /// Import → the catalog file it is a copy of.
        var copies: [UUID: Asset] = [:]
        /// Imports that were read and are not copies.
        var ownFiles: Set<UUID> = []
    }

    /// Checks many files. A file that can't be read is in neither list, so it keeps its state.
    static func check(_ files: [Candidate], among assets: [Asset]) -> Result {
        var result = Result()
        for file in files {
            do {
                if let original = try match(file.url, among: assets) { result.copies[file.id] = original }
                else { result.ownFiles.insert(file.id) }
            } catch { continue }
        }
        return result
    }
}
