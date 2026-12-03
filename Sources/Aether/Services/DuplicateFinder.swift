import CryptoKit
import Foundation

/// Finds identical files among imports. Files are compared by size first, then by a SHA-256 of
/// their first and last megabyte plus the size; only same-size files are ever read.
enum DuplicateFinder {
    static let sampleBytes = 1024 * 1024

    static func fingerprint(of url: URL) -> String? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0,
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        hasher.update(data: Data(String(size).utf8))
        guard let head = try? handle.read(upToCount: sampleBytes) else { return nil }
        hasher.update(data: head)
        if size > sampleBytes * 2 {
            try? handle.seek(toOffset: UInt64(size - sampleBytes))
            if let tail = try? handle.read(upToCount: sampleBytes) { hasher.update(data: tail) }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// The first wallpaper whose file is identical to `url`, if any.
    static func match(for url: URL, among wallpapers: [Wallpaper]) -> Wallpaper? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
        let sameSize = wallpapers.filter { item in
            guard let file = item.sourceURL, item.remoteAsset == nil else { return false }
            return (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) == size
        }
        guard !sameSize.isEmpty, let print = fingerprint(of: url) else { return nil }
        return sameSize.first { $0.sourceURL.flatMap(fingerprint(of:)) == print }
    }

    /// Groups of imports with identical files (oldest first in each group). Catalog downloads are
    /// managed by Aether and never reported.
    static func groups(in wallpapers: [Wallpaper]) -> [[Wallpaper]] {
        var bySize: [Int: [Wallpaper]] = [:]
        for item in wallpapers where item.remoteAsset == nil {
            guard let url = item.sourceURL,
                  let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { continue }
            bySize[size, default: []].append(item)
        }
        var result: [[Wallpaper]] = []
        for candidates in bySize.values where candidates.count > 1 {
            var byPrint: [String: [Wallpaper]] = [:]
            for item in candidates {
                guard let print = item.sourceURL.flatMap(fingerprint(of:)) else { continue }
                byPrint[print, default: []].append(item)
            }
            for group in byPrint.values where group.count > 1 {
                result.append(group.sorted { ($0.importedAt ?? .distantPast) < ($1.importedAt ?? .distantPast) })
            }
        }
        return result.sorted { $0[0].title.localizedStandardCompare($1[0].title) == .orderedAscending }
    }
}
