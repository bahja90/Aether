import Foundation
import CryptoKit

struct RemoteWallpaperAsset: Hashable, Codable, Sendable {
    var url: URL
    var thumbnailURL: URL
    var sha256: String
    var byteCount: Int64
    /// The original without the watermark (0.66). When it is set, `url`, `sha256` and `byteCount`
    /// describe a public copy with the watermark inside the picture, and the original comes only
    /// from Aether's server, for a purchase it checked (`CleanFileService`).
    var clean: CleanWallpaperFile? = nil
}

struct CleanWallpaperFile: Hashable, Codable, Sendable {
    var sha256: String
    var byteCount: Int64
    var fileExtension: String

    enum CodingKeys: String, CodingKey { case sha256, byteCount, fileExtension = "extension" }
}

extension RemoteWallpaperAsset {
    /// The original, described like a public file so the protected cache and the checksum work the
    /// same way. `url` only carries the file type here; nothing is stored at that address.
    var cleanVersion: RemoteWallpaperAsset? {
        clean.map {
            RemoteWallpaperAsset(url: url.deletingPathExtension().appendingPathExtension($0.fileExtension),
                                 thumbnailURL: thumbnailURL, sha256: $0.sha256, byteCount: $0.byteCount)
        }
    }

    /// Whether the file with this checksum has the watermark inside the picture; nil when it is
    /// neither version of this wallpaper.
    func hasBurnedInMark(inFileWithHash hash: String) -> Bool? {
        if let clean, clean.sha256.lowercased() == hash.lowercased() { return false }
        return sha256.lowercased() == hash.lowercased() ? clean != nil : nil
    }
}

/// Only public objects from the configured bucket are accepted. No R2 credentials ship in Aether.
///
/// The bucket is served from the cached custom domain `cdn.aetherart.app`. The original
/// `r2.dev` development URL stays trusted as a fallback and because published manifests
/// keep using it until 0.54 (which only trusts `r2.dev`) is no longer in use.
enum RemoteWallpaperCatalog {
    static let baseURL = URL(string: "https://cdn.aetherart.app")!
    static let legacyBaseURL = URL(string: "https://pub-d4eb33962237430cb93ba7ef5996bdda.r2.dev")!
    static let trustedHosts: Set<String> = [baseURL.host!, legacyBaseURL.host!]
    static let manifestURL = baseURL.appendingPathComponent("catalog.json")
    /// 0.56 accepts 2 GB assets. Publish anything above 512 MiB only once 0.54/0.55 are rarely used:
    /// those versions reject the whole catalog when one asset is larger.
    static let maximumAssetBytes: Int64 = 2 * 1024 * 1024 * 1024

    static func isAllowed(_ url: URL) -> Bool {
        url.scheme == "https" && url.host.map(trustedHosts.contains) == true && url.port == nil
            && url.user == nil && url.password == nil && url.query == nil && url.fragment == nil
    }

    /// The same object on the CDN first, then on the other trusted host. Integrity is
    /// verified by SHA-256 and size, so either host yields identical bytes or an error.
    static func deliveryCandidates(for url: URL) -> [URL] {
        guard isAllowed(url), var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [url] }
        components.host = baseURL.host
        let cdn = components.url
        components.host = legacyBaseURL.host
        let legacy = components.url
        return [cdn, legacy].compactMap { $0 }
    }

    private static func transferPreferringCDN(_ url: URL, maximum: Int64, expected: RemoteWallpaperAsset? = nil,
                                              resumeFile: URL? = nil,
                                              progress: @escaping @Sendable (Double) async -> Void = { _ in }) async throws -> URL {
        guard isAllowed(url) else { throw Failure.invalidCatalog }
        var lastError: Error = Failure.download
        for candidate in deliveryCandidates(for: url) {
            do {
                if let resumeFile, let expected {
                    return try await resumableTransfer(URLRequest(url: candidate), expected: expected, partial: resumeFile,
                                                       delegate: CatalogRedirectPolicy(), isTrusted: isAllowed, progress: progress)
                }
                return try await transfer(candidate, maximum: maximum, expected: expected, progress: progress)
            }
            catch is CancellationError { throw CancellationError() }
            catch { lastError = error }
        }
        throw lastError
    }

    static func validate(_ manifest: CatalogManifest) throws {
        guard manifest.version == 3, !manifest.wallpapers.isEmpty, manifest.wallpapers.count <= 1000,
              Set(manifest.wallpapers.map(\.id)).count == manifest.wallpapers.count else { throw Failure.invalidCatalog }
        for item in manifest.wallpapers {
            guard let asset = item.remoteAsset, item.sourceURL == nil, item.previewResource == nil,
                  item.contentOrigin == .catalog, !item.title.isEmpty, item.title.count <= 200,
                  item.collection.count <= 200, (item.author?.count ?? 0) <= 100,
                  item.authorURL.map({ $0.scheme == "https" && $0.host != nil && $0.absoluteString.count <= 200 }) ?? true,
                  (item.tags?.count ?? 0) <= 5, item.tags?.allSatisfy({ $0.count <= 40 }) ?? true,
                  isAllowed(asset.url), isAllowed(asset.thumbnailURL),
                  (1...maximumAssetBytes).contains(asset.byteCount), asset.sha256.count == 64,
                  asset.sha256.allSatisfy({ $0.isHexDigit && $0.isASCII }),
                  asset.thumbnailURL.pathExtension.lowercased() == "jpg",
                  !item.variants.isEmpty, item.variants.count <= 10,
                  item.variants.allSatisfy({ (1...16384).contains($0.pixelWidth) && (1...16384).contains($0.pixelHeight) }),
                  allowedExtensions(for: item.kind).contains(asset.url.pathExtension.lowercased()),
                  asset.clean.map({ isValid($0, besides: asset, kind: item.kind) }) ?? true
            else { throw Failure.invalidCatalog }
        }
    }

    private static func allowedExtensions(for kind: WallpaperKind) -> [String] {
        kind == .staticImage ? ["png", "jpg", "jpeg", "heic", "webp"] : ["mp4", "mov", "m4v"]
    }

    /// The two versions must be different files: with the same checksum the "watermarked" file
    /// would be the original.
    private static func isValid(_ clean: CleanWallpaperFile, besides asset: RemoteWallpaperAsset, kind: WallpaperKind) -> Bool {
        clean.sha256.count == 64 && clean.sha256.allSatisfy { $0.isHexDigit && $0.isASCII }
            && clean.sha256.lowercased() != asset.sha256.lowercased()
            && (1...maximumAssetBytes).contains(clean.byteCount)
            && allowedExtensions(for: kind).contains(clean.fileExtension)
    }

    static func decode(_ data: Data) throws -> CatalogManifest {
        guard !data.isEmpty, data.count <= 2 * 1024 * 1024 else { throw Failure.invalidCatalog }
        var manifest = try JSONDecoder().decode(CatalogManifest.self, from: data)
        try validate(manifest)
        // One misleading artist link is dropped; the rest of the catalog stays usable.
        for index in manifest.wallpapers.indices {
            manifest.wallpapers[index].authorURL = UntrustedMedia.artistLink(manifest.wallpapers[index].authorURL)
        }
        return manifest
    }

    static func fetch() async throws -> (CatalogManifest, Data) {
        let file = try await transferPreferringCDN(manifestURL, maximum: 2 * 1024 * 1024)
        defer { try? FileManager.default.removeItem(at: file) }
        let data = try Data(contentsOf: file)
        return (try decode(data), data)
    }

    /// A card picture from the library. Since 0.64.5 it is kept in Caches/RemoteThumbnails after the
    /// first download, so scrolling back (or the next launch) reads it from disk instead of the
    /// network. Only small preview pictures are kept (at most 2 MB each, newest 400); macOS may
    /// empty the folder at any time and Aether then downloads them again.
    static func thumbnail(_ url: URL) async throws -> Data {
        let cached = thumbnailCacheFile(for: url)
        if let cached, let data = try? Data(contentsOf: cached), !data.isEmpty { return data }
        let file = try await transferPreferringCDN(url, maximum: 2 * 1024 * 1024)
        defer { try? FileManager.default.removeItem(at: file) }
        let data = try Data(contentsOf: file)
        if let cached {
            try? data.write(to: cached, options: .atomic)
            pruneThumbnailCache()
        }
        return data
    }

    static let thumbnailCacheLimit = 400

    static var thumbnailCacheFolder: URL? {
        guard let caches = try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                                        appropriateFor: nil, create: true) else { return nil }
        let folder = caches.appendingPathComponent("RemoteThumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// One file per thumbnail address (a hash, so any address makes a safe file name).
    static func thumbnailCacheFile(for url: URL) -> URL? {
        let name = SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
        return thumbnailCacheFolder?.appendingPathComponent(name).appendingPathExtension("thumb")
    }

    /// Keeps the newest `thumbnailCacheLimit` pictures.
    static func pruneThumbnailCache() {
        guard let folder = thumbnailCacheFolder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]),
              files.count > thumbnailCacheLimit else { return }
        let dated = files.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        for (file, _) in dated.sorted(by: { $0.1 > $1.1 }).dropFirst(thumbnailCacheLimit) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func download(_ asset: RemoteWallpaperAsset, to folder: URL,
                         progress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        guard isAllowed(asset.url), asset.sha256.count == 64, asset.sha256.allSatisfy({ $0.isHexDigit && $0.isASCII }), (1...maximumAssetBytes).contains(asset.byteCount) else { throw Failure.invalidCatalog }
        let destination = folder.appendingPathComponent(asset.sha256).appendingPathExtension(asset.url.pathExtension)
        if FileManager.default.fileExists(atPath: destination.path), try verify(destination, asset: asset) { return destination }
        // Content-addressed partial file: an interrupted or paused download continues where it stopped.
        let partial = folder.appendingPathComponent(asset.sha256).appendingPathExtension("partial")
        let temporary = try await transferPreferringCDN(asset.url, maximum: asset.byteCount, expected: asset,
                                                        resumeFile: partial, progress: progress)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try Task.checkCancellation()
        // Replace only this verified content-addressed cache entry; never a user's import.
        if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }

    static func verify(_ file: URL, asset: RemoteWallpaperAsset) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256(); var count: Int64 = 0
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            count += Int64(data.count)
            if count > asset.byteCount { return false }
            hash.update(data: data)
        }
        return count == asset.byteCount && hash.finalize().map { String(format: "%02x", $0) }.joined() == asset.sha256.lowercased()
    }

    private static func transfer(_ url: URL, maximum: Int64, expected: RemoteWallpaperAsset? = nil,
                                 progress: @escaping @Sendable (Double) async -> Void = { _ in }) async throws -> URL {
        guard isAllowed(url) else { throw Failure.invalidCatalog }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 600
        let session = URLSession(configuration: configuration, delegate: CatalogRedirectPolicy(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200,
              response.url.map(isAllowed) == true, response.expectedContentLength <= maximum else { throw Failure.download }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        var succeeded = false
        defer { try? handle.close(); if !succeeded { try? FileManager.default.removeItem(at: file) } }
        var buffer = Data(); buffer.reserveCapacity(256 * 1024)
        var count: Int64 = 0; var hash = SHA256(); var lastProgress: Int64 = 0
        for try await byte in bytes {
            count += 1
            guard count <= maximum else { throw Failure.integrity }
            buffer.append(byte)
            if buffer.count >= 256 * 1024 {
                try Task.checkCancellation()
                hash.update(data: buffer); try handle.write(contentsOf: buffer); buffer.removeAll(keepingCapacity: true)
                if count - lastProgress >= 1024 * 1024 {
                    lastProgress = count; await progress(Double(count) / Double(maximum))
                }
            }
        }
        if !buffer.isEmpty { hash.update(data: buffer); try handle.write(contentsOf: buffer) }
        if let expected {
            guard count == expected.byteCount, hash.finalize().map({ String(format: "%02x", $0) }).joined() == expected.sha256.lowercased()
            else { throw Failure.integrity }
        }
        try Task.checkCancellation()
        await progress(1); succeeded = true
        return file
    }

    /// Downloads into `partial`, continuing with an HTTP Range request when part of the file exists.
    /// The finished file is verified against the catalog SHA-256; a corrupt partial is discarded.
    /// `refusal` turns an HTTP status that is not a download into an error.
    static func resumableTransfer(_ start: URLRequest, expected: RemoteWallpaperAsset, partial: URL,
                                  delegate: any URLSessionTaskDelegate, isTrusted: (URL) -> Bool,
                                  refusal: (Int) -> any Error = { _ in Failure.download },
                                  progress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        guard start.url.map(isTrusted) == true else { throw Failure.invalidCatalog }
        let total = expected.byteCount
        var existing = Int64((try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        if existing > total { try? FileManager.default.removeItem(at: partial); existing = 0 }
        if existing == total {
            if try verify(partial, asset: expected) { return try handOver(partial) }
            try? FileManager.default.removeItem(at: partial); existing = 0
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 3 * 3600
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = start
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if existing > 0 { request.setValue("bytes=\(existing)-", forHTTPHeaderField: "Range") }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url.map(isTrusted) == true else { throw Failure.download }
        guard let offset = ResumePlan.startOffset(requested: existing, status: http.statusCode,
                                                  contentRange: http.value(forHTTPHeaderField: "Content-Range"), total: total)
        else { throw refusal(http.statusCode) }
        if offset == 0 { FileManager.default.createFile(atPath: partial.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }
        try handle.truncate(atOffset: UInt64(offset))
        try handle.seekToEnd()
        var count = offset; var lastProgress = offset
        var buffer = Data(); buffer.reserveCapacity(1024 * 1024)
        await progress(Double(count) / Double(total))
        for try await byte in bytes {
            count += 1
            guard count <= total else { try? FileManager.default.removeItem(at: partial); throw Failure.integrity }
            buffer.append(byte)
            if buffer.count >= 1024 * 1024 {
                try Task.checkCancellation() // partial data stays on disk for the next attempt
                try handle.write(contentsOf: buffer); buffer.removeAll(keepingCapacity: true)
                if count - lastProgress >= 2 * 1024 * 1024 { lastProgress = count; await progress(Double(count) / Double(total)) }
            }
        }
        if !buffer.isEmpty { try handle.write(contentsOf: buffer) }
        try handle.close()
        guard count == total, try verify(partial, asset: expected) else {
            try? FileManager.default.removeItem(at: partial); throw Failure.integrity
        }
        await progress(1)
        return try handOver(partial)
    }

    /// Moves a verified partial file to a temporary name owned by the caller.
    private static func handOver(_ partial: URL) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.moveItem(at: partial, to: file)
        return file
    }

    enum Failure: LocalizedError {
        case invalidCatalog, download, integrity
        var errorDescription: String? {
            switch self {
            case .invalidCatalog: String(localized: "Aether couldn’t read the latest wallpaper list. Your library is unchanged.")
            case .download: String(localized: "The wallpaper could not be downloaded. Check your connection and try again.")
            case .integrity: String(localized: "The download didn’t finish. Try again.")
            }
        }
    }
}

private final class CatalogRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url.map(RemoteWallpaperCatalog.isAllowed) == true ? request : nil)
    }
}



/// Decides where a (possibly resumed) download continues, from the server's answer.
enum ResumePlan {
    /// Returns the byte offset to write from, or nil if the response cannot be used.
    static func startOffset(requested: Int64, status: Int, contentRange: String?, total: Int64) -> Int64? {
        if status == 200 { return 0 } // server ignored the range: start over
        guard status == 206, requested > 0, let contentRange else { return nil }
        // "bytes 1000-1999/2000"
        let parts = contentRange.replacingOccurrences(of: "bytes ", with: "").split(separator: "/")
        guard parts.count == 2, Int64(parts[1]) == total,
              let start = parts[0].split(separator: "-").first.flatMap({ Int64($0) }), start == requested else { return nil }
        return start
    }
}
