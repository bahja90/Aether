import Foundation

struct WallpaperPack: Codable, Sendable {
    var id: String
    var title: String
    var author: String
    var license: String
    var licenseURL: URL
    var assets: [WallpaperPackAsset]

    func validate() throws {
        guard !id.isEmpty, id.count <= 100, !title.isEmpty, !author.isEmpty, !license.isEmpty,
              Self.isRemoteHTTPS(licenseURL), (1...12).contains(assets.count),
              Set(assets.map(\.id)).count == assets.count else { throw PackFailure.invalidManifest }
        for asset in assets { try asset.validate() }
        guard assets.reduce(Int64(0), { $0 + $1.byteCount }) <= 1_024 * 1_024 * 1_024 else {
            throw PackFailure.invalidManifest
        }
    }

    static func isRemoteHTTPS(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              let host = url.host?.lowercased(), !host.isEmpty else { return false }
        return host != "localhost" && !host.hasSuffix(".local") && host != "127.0.0.1" && host != "::1"
    }

}

struct WallpaperPackAsset: Codable, Identifiable, Sendable {
    var id: String
    var title: String
    var category: WallpaperCategory
    var url: URL
    var sha256: String
    var byteCount: Int64

    func validate() throws {
        let types = ["png", "jpg", "jpeg", "heic", "webp", "tiff", "mp4", "mov", "m4v", "hevc"]
        guard !id.isEmpty, !title.isEmpty, WallpaperPack.isRemoteHTTPS(url),
              types.contains(url.pathExtension.lowercased()), (1...268_435_456).contains(byteCount),
              sha256.count == 64, sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw PackFailure.invalidManifest
        }
    }

    func verifyDownload(checksum: String, bytes: Int64) throws {
        guard checksum == sha256, bytes == byteCount else { throw PackFailure.integrityMismatch }
    }
}

enum PackFailure: LocalizedError {
    case invalidManifest, invalidResponse, integrityMismatch
    var errorDescription: String? {
        switch self {
        case .invalidManifest: "This pack manifest is invalid, too large or uses unsupported URLs/files."
        case .invalidResponse: "The wallpaper server returned an invalid response."
        case .integrityMismatch: "Downloaded media does not match its declared size or SHA-256 checksum. Nothing from this file was imported."
        }
    }
}
