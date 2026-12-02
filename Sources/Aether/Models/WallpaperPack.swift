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
        return !NetworkAddressPolicy.isLocalOrPrivate(host: host)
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
        case .invalidManifest: String(localized: "This pack manifest is invalid, too large or uses unsupported URLs/files.")
        case .invalidResponse: String(localized: "The wallpaper server returned an invalid response.")
        case .integrityMismatch: String(localized: "Downloaded media does not match its declared size or SHA-256 checksum. Nothing from this file was imported.")
        }
    }
}


/// Pack downloads may only reach public internet hosts: no loopback, link-local,
/// private (RFC 1918 / ULA), carrier-grade NAT, multicast, or local-only names.
/// Name-based checks cannot stop DNS rebinding; packs are also size- and hash-verified.
enum NetworkAddressPolicy {
    static func isLocalOrPrivate(host rawHost: String) -> Bool {
        var host = rawHost.lowercased()
        if host.hasPrefix("[") && host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        if host.hasSuffix(".") { host.removeLast() }
        guard !host.isEmpty else { return true }
        let localSuffixes = [".local", ".localhost", ".internal", ".lan", ".home", ".home.arpa", ".intranet", ".corp"]
        if host == "localhost" || localSuffixes.contains(where: { host.hasSuffix($0) }) { return true }
        if let v4 = ipv4(host) { return isPrivate(v4) }
        if host.contains(":") { return isPrivateIPv6(host) }
        return !host.contains(".")  // single-label names resolve on the local network
    }

    private static func ipv4(_ host: String) -> [Int]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let octets = parts.compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else { return nil }
        return octets
    }

    private static func isPrivate(_ o: [Int]) -> Bool {
        switch (o[0], o[1]) {
        case (0, _), (10, _), (127, _), (169, 254), (192, 168), (255, _): return true
        case (172, 16...31), (100, 64...127): return true
        case (224...239, _): return true
        default: return false
        }
    }

    private static func isPrivateIPv6(_ host: String) -> Bool {
        if host == "::" || host == "::1" { return true }
        if host.hasPrefix("::ffff:") { return ipv4(String(host.dropFirst(7))).map(isPrivate) ?? true }
        let first = host.split(separator: ":").first.map(String.init) ?? ""
        guard let value = Int(first, radix: 16) else { return true }
        return (value & 0xfe00) == 0xfc00      // fc00::/7 unique local
            || (value & 0xffc0) == 0xfe80      // fe80::/10 link-local
            || (value & 0xff00) == 0xff00      // ff00::/8 multicast
    }
}
