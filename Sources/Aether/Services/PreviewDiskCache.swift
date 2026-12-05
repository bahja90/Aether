import Foundation
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

/// Small copies of the pictures of the user's own wallpapers (and video posters), kept in
/// Caches/Aether/Previews at the size a card or panel shows (0.64.9). Opening Library then reads
/// a 100 KB file instead of decoding a 20 MB 5K original each time the window opens, which took
/// about a second for a full page. Copies are made again if the folder is cleared (Settings →
/// Storage → Free Up Space) or the original file changes; nothing leaves the Mac.
enum PreviewDiskCache {
    /// At most this many copies are kept; the oldest go first.
    static let limit = 600

    static var folder: URL? {
        guard let caches = try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                                        appropriateFor: nil, create: true) else { return nil }
        let folder = caches.appendingPathComponent("Aether/Previews", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The copy's file for `source` at `tier`, or nil when the source can't be read. The name
    /// includes the file's size and modification date, so an edited file gets a new copy.
    static func file(for source: URL, tier: Int, kind: String = "p") -> URL? {
        // Read the size and date from the file system each time: `URL.resourceValues` caches them on
        // the URL value, so an original edited while Aether runs kept its old (stale) copy.
        guard source.isFileURL,
              let attributes = try? FileManager.default.attributesOfItem(atPath: source.path),
              let folder else { return nil }
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let stamp = "\(source.path)|\(size)|\(modified)|\(tier)|\(kind)"
        let name = SHA256.hash(data: Data(stamp.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(name).appendingPathExtension("jpg")
    }

    /// Reads a stored copy, decoded at no more than `maxPixel`.
    static func read(_ file: URL, maxPixel: Int) -> CGImage? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return PreviewImageCache.downsample(url: file, maxPixel: maxPixel)
    }

    /// Stores `image` as a JPEG. Pictures with transparency are not stored (JPEG has none).
    static func write(_ image: CGImage, to file: URL) {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: break
        default: return
        }
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        if !CGImageDestinationFinalize(destination) { try? FileManager.default.removeItem(at: file) }
    }

    /// Keeps the newest `limit` copies.
    static func prune() {
        guard let folder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]),
              files.count > limit else { return }
        let dated = files.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        for (file, _) in dated.sorted(by: { $0.1 > $1.1 }).dropFirst(limit) { try? FileManager.default.removeItem(at: file) }
    }
}
