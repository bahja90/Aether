import Foundation
import CryptoKit

struct RemoteWallpaperAsset: Hashable, Codable, Sendable {
    var url: URL
    var thumbnailURL: URL
    var sha256: String
    var byteCount: Int64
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
    static let maximumAssetBytes: Int64 = 512 * 1024 * 1024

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
                                              progress: @escaping @Sendable (Double) async -> Void = { _ in }) async throws -> URL {
        var lastError: Error = Failure.download
        for candidate in deliveryCandidates(for: url) {
            do { return try await transfer(candidate, maximum: maximum, expected: expected, progress: progress) }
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
                  (item.tags?.count ?? 0) <= 5, item.tags?.allSatisfy({ $0.count <= 40 }) ?? true,
                  isAllowed(asset.url), isAllowed(asset.thumbnailURL),
                  (1...maximumAssetBytes).contains(asset.byteCount), asset.sha256.count == 64,
                  asset.sha256.allSatisfy({ $0.isHexDigit && $0.isASCII }),
                  asset.thumbnailURL.pathExtension.lowercased() == "jpg",
                  !item.variants.isEmpty, item.variants.count <= 10,
                  item.variants.allSatisfy({ (1...16384).contains($0.pixelWidth) && (1...16384).contains($0.pixelHeight) }),
                  (item.kind == .staticImage ? ["png", "jpg", "jpeg", "heic", "webp"] : ["mp4", "mov", "m4v"]).contains(asset.url.pathExtension.lowercased())
            else { throw Failure.invalidCatalog }
        }
    }

    static func decode(_ data: Data) throws -> CatalogManifest {
        guard !data.isEmpty, data.count <= 2 * 1024 * 1024 else { throw Failure.invalidCatalog }
        let manifest = try JSONDecoder().decode(CatalogManifest.self, from: data)
        try validate(manifest)
        return manifest
    }

    static func fetch() async throws -> (CatalogManifest, Data) {
        let file = try await transferPreferringCDN(manifestURL, maximum: 2 * 1024 * 1024)
        defer { try? FileManager.default.removeItem(at: file) }
        let data = try Data(contentsOf: file)
        return (try decode(data), data)
    }

    static func thumbnail(_ url: URL) async throws -> Data {
        let file = try await transferPreferringCDN(url, maximum: 2 * 1024 * 1024)
        defer { try? FileManager.default.removeItem(at: file) }
        return try Data(contentsOf: file)
    }

    static func download(_ asset: RemoteWallpaperAsset, to folder: URL,
                         progress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        guard isAllowed(asset.url), asset.sha256.count == 64, asset.sha256.allSatisfy({ $0.isHexDigit && $0.isASCII }), (1...maximumAssetBytes).contains(asset.byteCount) else { throw Failure.invalidCatalog }
        let destination = folder.appendingPathComponent(asset.sha256).appendingPathExtension(asset.url.pathExtension)
        if FileManager.default.fileExists(atPath: destination.path), try verify(destination, asset: asset) { return destination }
        let temporary = try await transferPreferringCDN(asset.url, maximum: asset.byteCount, expected: asset, progress: progress)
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

    enum Failure: LocalizedError {
        case invalidCatalog, download, integrity
        var errorDescription: String? {
            switch self {
            case .invalidCatalog: String(localized: "The wallpaper catalog is invalid. Your existing library was preserved.")
            case .download: String(localized: "The wallpaper could not be downloaded. Check your connection and try again.")
            case .integrity: String(localized: "The download was incomplete or changed. Please refresh the catalog and try again.")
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

