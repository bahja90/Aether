import Foundation
import CryptoKit
import Security

/// Catalog originals are encrypted at rest. AVFoundation requires a readable local
/// asset, so only the current session has private, randomly named playback copies.
/// This is cache protection, not DRM: public R2 URLs and screen capture remain outside it.
struct ProtectedCatalogCache: Sendable {
    let root: URL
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
    private func key() throws -> SymmetricKey {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.bahja90.aether.catalog-cache",
            kSecAttrAccount as String: "AES-GCM-v1"]
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound else { throw CacheFailure.keychain(status) }
        let generated = SymmetricKey(size: .bits256)
        let bytes = generated.withUnsafeBytes { Data($0) }
        var entry = query
        entry[kSecValueData as String] = bytes
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(entry as CFDictionary, nil)
        if added == errSecDuplicateItem { return try key() }
        guard added == errSecSuccess else { throw CacheFailure.keychain(added) }
        return generated
    }
    private enum CacheFailure: LocalizedError {
        case encryption, keychain(OSStatus)
        var errorDescription: String? {
            switch self {
            case .encryption: String(localized: "Aether couldn’t save this download. Try again.")
            case .keychain: String(localized: "Aether can’t open its downloaded wallpapers while your login keychain is locked. Restart your Mac or unlock the keychain, then try again.")
            }
        }
    }
}
