import CryptoKit
import Foundation

private final class HTTPSRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url.map(WallpaperPack.isRemoteHTTPS) == true ? request : nil)
    }
}

@MainActor
final class WallpaperPackInstaller: ObservableObject {
    @Published private(set) var installing = false
    @Published private(set) var status = String(localized: "Choose a publisher’s pack manifest to review it before downloading.")
    @Published private(set) var completed = false

    func reviewNewPack() {
        guard !installing else { return }
        completed = false
        status = String(localized: "Review the pack’s publisher, license and files before downloading.")
    }

    func install(_ pack: WallpaperPack, library: WallpaperLibrary) async {
        guard !installing, !library.isImporting else { return }
        installing = true; completed = false
        defer { installing = false }
        var imported = 0
        do {
            try pack.validate()
            for (index, asset) in pack.assets.enumerated() {
                try Task.checkCancellation()
                status = String(localized: "Downloading \(index + 1) of \(pack.assets.count): \(asset.title)")
                let file = try await Self.download(asset)
                defer { try? FileManager.default.removeItem(at: file) }
                try Task.checkCancellation()
                guard let item = await library.importWallpaper(from: file, contentOrigin: .downloadedPack) else {
                    let reason = library.importError ?? String(localized: "unreadable media")
                    status = String(localized: "Import failed after \(imported) files: \(reason). Successfully imported files were kept.")
                    return
                }
                library.setImportMetadata(item, title: asset.title, collection: pack.title, category: asset.category)
                imported += 1
            }
            status = String(localized: "Installed \(imported) wallpapers from \(pack.title).")
            completed = true
        } catch is CancellationError {
            status = String(localized: "Download cancelled. \(imported) previously imported files were kept.")
        } catch {
            status = error.localizedDescription + " " + String(localized: "\(imported) previously imported files were kept.")
        }
    }

    nonisolated private static func download(_ asset: WallpaperPackAsset) async throws -> URL {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 180
        let session = URLSession(configuration: configuration, delegate: HTTPSRedirectPolicy(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: asset.url)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200,
              response.url.map(WallpaperPack.isRemoteHTTPS) == true,
              response.expectedContentLength <= asset.byteCount else { throw PackFailure.invalidResponse }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-pack-\(UUID())")
            .appendingPathExtension(asset.url.pathExtension)
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        var keep = false
        defer { if !keep { try? FileManager.default.removeItem(at: url) } }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        var total: Int64 = 0
        var chunk = Data()
        var hash = SHA256()
        for try await byte in bytes {
            total += 1
            guard total <= asset.byteCount else { throw PackFailure.integrityMismatch }
            chunk.append(byte)
            if chunk.count == 65_536 {
                try Task.checkCancellation()
                hash.update(data: chunk)
                try handle.write(contentsOf: chunk)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        hash.update(data: chunk)
        try handle.write(contentsOf: chunk)
        let checksum = hash.finalize().map { String(format: "%02x", $0) }.joined()
        try asset.verifyDownload(checksum: checksum, bytes: total)
        keep = true
        return url
    }
}
