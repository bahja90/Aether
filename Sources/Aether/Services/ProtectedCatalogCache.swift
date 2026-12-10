import Foundation
import CryptoKit

/// Catalog originals are encrypted at rest. AVFoundation requires a readable local
/// asset, so only the current session has private, randomly named playback copies.
/// This is cache protection, not DRM: public R2 URLs and screen capture remain outside it.
struct ProtectedCatalogCache: Sendable {
    let root: URL
    var keys: any CatalogKeyStore = ProtectedCatalogCache.sharedKeys

    /// One key store for the process, so the keychain is read at most once.
    static let sharedKeys: any CatalogKeyStore = {
        #if !APPSTORE
        // SwiftPM test and smoke runs never touch the developer's keychain (#38).
        if AppDataLocation.isIsolated { return InMemoryCatalogKeyStore() }
        #endif
        return KeychainCatalogKeyStore()
    }()
    private var vault: URL { root.appendingPathComponent("EncryptedCatalog", isDirectory: true) }
    var session: URL { root.appendingPathComponent("PlaybackSession", isDirectory: true) }

    func beginSession() throws {
        if FileManager.default.fileExists(atPath: session.path) { try FileManager.default.removeItem(at: session) }
        try privateDirectory(session)
    }
    func finishSession() { try? FileManager.default.removeItem(at: session) }

    func contains(_ asset: RemoteWallpaperAsset) -> Bool {
        FileManager.default.fileExists(atPath: encryptedURL(asset).path)
    }

    func store(_ source: URL, asset: RemoteWallpaperAsset) throws -> URL {
        guard try RemoteWallpaperCatalog.verify(source, asset: asset) else {
            throw RemoteWallpaperCatalog.Failure.integrity
        }
        try privateDirectory(vault)
        let data = try Data(contentsOf: source, options: .mappedIfSafe)
        let sealed = try Self.seal(data, key: key())
        try sealed.write(to: encryptedURL(asset), options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: encryptedURL(asset).path)
        return try materialize(asset)
    }

    func materialize(_ asset: RemoteWallpaperAsset) throws -> URL {
        let sealed = try Data(contentsOf: encryptedURL(asset), options: .mappedIfSafe)
        let data = try Self.open(sealed, key: key())
        // Bind cached bytes to this exact manifest revision, even after decryption.
        guard Int64(data.count) == asset.byteCount,
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == asset.sha256.lowercased() else {
            throw RemoteWallpaperCatalog.Failure.integrity
        }
        try privateDirectory(session)
        let url = session.appendingPathComponent(UUID().uuidString).appendingPathExtension(asset.url.pathExtension)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return url
    }

    func remove(_ asset: RemoteWallpaperAsset) throws {
        let url = encryptedURL(asset)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    static func seal(_ data: Data, key: SymmetricKey) throws -> Data {
        guard let combined = try AES.GCM.seal(data, using: key).combined else { throw CacheFailure.encryption }
        return combined
    }
    static func open(_ data: Data, key: SymmetricKey) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
    }
    private func encryptedURL(_ asset: RemoteWallpaperAsset) -> URL {
        // Never accept a path component from an unvalidated manifest.
        let identifier = SHA256.hash(data: Data(asset.sha256.lowercased().utf8))
            .map { String(format: "%02x", $0) }.joined()
        return vault.appendingPathComponent(identifier).appendingPathExtension("aether")
    }
    private func privateDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }
    /// Never called on the launch path (#37); see `CatalogKeyStore`.
    private func key() throws -> SymmetricKey { try keys.key() }
    private enum CacheFailure: LocalizedError {
        case encryption
        var errorDescription: String? { String(localized: "Aether couldn’t save this download. Try again.") }
    }
}
