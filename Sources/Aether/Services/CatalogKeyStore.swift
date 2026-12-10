import CryptoKit
import Foundation
import Security

/// The key that encrypts downloaded catalog originals (`ProtectedCatalogCache`).
///
/// Since 0.65 nothing on the launch path asks for it (#37): the library opens downloaded
/// wallpapers off the main thread after launch, so a keychain prompt can never hold up the window
/// or the desktop. Implementations are thread-safe and cache the key for the process.
protocol CatalogKeyStore: Sendable {
    func key() throws -> SymmetricKey
}

/// One keychain lookup's outcome, kept small so the migration logic can be tested without a keychain.
enum KeychainLookup: Equatable {
    case found(Data)
    case notFound
    /// The data-protection keychain needs an application identifier (App Store, TestFlight and
    /// Xcode-signed builds have one; the SwiftPM preview build does not).
    case unavailable
    case failed(OSStatus)
}

/// The two keychains Aether may keep the catalog key in.
protocol CatalogKeychain: Sendable {
    func read(dataProtection: Bool) -> KeychainLookup
    func add(_ key: Data, dataProtection: Bool) -> OSStatus
}

/// Keeps the key in the data-protection keychain, which has no per-binary access list and so never
/// shows a password prompt. 0.64 and earlier kept it in the file-based login keychain; that key is
/// copied over once and left in place (an older version reinstalled over 0.65 still finds it).
final class KeychainCatalogKeyStore: CatalogKeyStore, @unchecked Sendable {
    static let service = "com.bahja90.aether.catalog-cache"
    static let account = "AES-GCM-v1"

    private let keychain: CatalogKeychain
    private let lock = NSLock()
    private var cached: SymmetricKey?

    init(keychain: CatalogKeychain = SystemCatalogKeychain()) {
        self.keychain = keychain
    }

    func key() throws -> SymmetricKey {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let resolved = try resolve()
        cached = resolved
        return resolved
    }

    private func resolve() throws -> SymmetricKey {
        switch keychain.read(dataProtection: true) {
        case .found(let data) where data.count == 32:
            return SymmetricKey(data: data)
        case .found:
            throw CatalogKeyError.damaged
        case .failed(let status):
            throw CatalogKeyError.keychain(status)
        case .unavailable:
            // No application identifier: the login keychain, as before 0.65.
            return try loginKeychainKey()
        case .notFound:
            break
        }
        // First run of 0.65 or later: move the login keychain's key over, or make the first key.
        switch keychain.read(dataProtection: false) {
        case .found(let data) where data.count == 32:
            return try store(data)
        case .found:
            throw CatalogKeyError.damaged
        case .failed(let status):
            // For example the person declined a prompt. Never make a new key here: it would
            // leave every encrypted download unreadable.
            throw CatalogKeyError.keychain(status)
        case .notFound, .unavailable:
            return try store(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
        }
    }

    /// Adds `data` to the data-protection keychain, or returns the key another thread added first.
    private func store(_ data: Data) throws -> SymmetricKey {
        let status = keychain.add(data, dataProtection: true)
        if status == errSecSuccess { return SymmetricKey(data: data) }
        if status == errSecDuplicateItem, case .found(let existing) = keychain.read(dataProtection: true),
           existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        throw CatalogKeyError.keychain(status)
    }

    private func loginKeychainKey() throws -> SymmetricKey {
        switch keychain.read(dataProtection: false) {
        case .found(let data) where data.count == 32:
            return SymmetricKey(data: data)
        case .found:
            throw CatalogKeyError.damaged
        case .failed(let status):
            throw CatalogKeyError.keychain(status)
        case .notFound, .unavailable:
            let data = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            let status = keychain.add(data, dataProtection: false)
            if status == errSecSuccess { return SymmetricKey(data: data) }
            if status == errSecDuplicateItem, case .found(let existing) = keychain.read(dataProtection: false),
               existing.count == 32 {
                return SymmetricKey(data: existing)
            }
            throw CatalogKeyError.keychain(status)
        }
    }
}

enum CatalogKeyError: LocalizedError, Equatable {
    case keychain(OSStatus)
    case damaged

    var errorDescription: String? {
        String(localized: "Aether can’t open its downloaded wallpapers while your login keychain is locked. Restart your Mac or unlock the keychain, then try again.")
    }
}

struct SystemCatalogKeychain: CatalogKeychain {
    private func query(dataProtection: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: KeychainCatalogKeyStore.service,
            kSecAttrAccount as String: KeychainCatalogKeyStore.account
        ]
        if dataProtection { query[kSecUseDataProtectionKeychain as String] = true }
        return query
    }

    func read(dataProtection: Bool) -> KeychainLookup {
        var lookup = query(dataProtection: dataProtection)
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { return .failed(status) }
            return .found(data)
        case errSecItemNotFound: return .notFound
        case errSecMissingEntitlement: return .unavailable
        default: return .failed(status)
        }
    }

    func add(_ key: Data, dataProtection: Bool) -> OSStatus {
        var entry = query(dataProtection: dataProtection)
        entry[kSecValueData as String] = key
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(entry as CFDictionary, nil)
    }
}

#if !APPSTORE
/// SwiftPM builds only: a key that lives for one process, for tests and the launch smoke test
/// (#38), so they never read or prompt for the developer's keychain.
final class InMemoryCatalogKeyStore: CatalogKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private let stored: SymmetricKey
    private(set) var reads = 0

    init(key: SymmetricKey = SymmetricKey(size: .bits256)) { stored = key }

    var readCount: Int { lock.lock(); defer { lock.unlock() }; return reads }

    func key() throws -> SymmetricKey {
        lock.lock(); defer { lock.unlock() }
        reads += 1
        return stored
    }
}
#endif
