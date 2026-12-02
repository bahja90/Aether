import Foundation
import CryptoKit
import SwiftUI

struct UpdateManifest: Codable {
    var version: String
    var build: Int
    var minimumSystemVersion: String
    var downloadURL: URL
    var releaseNotesURL: URL?
    var sha256: String
    /// Base64 Ed25519 signature over `signedPayload`, made with the publisher's private key.
    var signature: String?

    var signedPayload: Data {
        Data([version, String(build), minimumSystemVersion, downloadURL.absoluteString, sha256.lowercased()]
            .joined(separator: "\n").utf8)
    }

    /// Accept a manifest only with a valid signature from the embedded public key and an
    /// HTTPS download. Without a configured key, every manifest is rejected.
    func isTrusted(publicKeyBase64: String?) -> Bool {
        guard let publicKeyBase64, let keyData = Data(base64Encoded: publicKeyBase64),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
              let signature, let signatureData = Data(base64Encoded: signature),
              downloadURL.scheme == "https", sha256.count == 64,
              sha256.allSatisfy({ $0.isHexDigit && $0.isASCII }) else { return false }
        return key.isValidSignature(signatureData, for: signedPayload)
    }
}

@MainActor
final class UpdateService: ObservableObject {
    @Published private(set) var status = String(localized: "Update service is not configured")
    @Published private(set) var availableUpdate: UpdateManifest?
    @Published private(set) var isChecking = false

    var isConfigured: Bool { feedURL != nil }

    private var feedURL: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "AetherUpdateFeedURL") as? String,
              !value.isEmpty else { return nil }
        return URL(string: value)
    }

    func checkForUpdates() async {
        guard let feedURL else {
            status = String(localized: "Update service is not configured")
            return
        }
        isChecking = true
        defer { isChecking = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: feedURL)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
                throw UpdateFailure.invalidResponse
            }
            let manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
            let publicKey = Bundle.main.object(forInfoDictionaryKey: "AetherUpdatePublicKey") as? String
            guard manifest.isTrusted(publicKeyBase64: publicKey) else { throw UpdateFailure.untrusted }
            let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
            if manifest.version.compare(current, options: .numeric) == .orderedDescending {
                availableUpdate = manifest
                status = String(localized: "Aether \(manifest.version) is available")
            } else {
                availableUpdate = nil
                status = String(localized: "Aether is up to date")
            }
        } catch {
            status = String(localized: "Update check failed: \(error.localizedDescription)")
        }
    }
}

private enum UpdateFailure: LocalizedError {
    case invalidResponse, untrusted
    var errorDescription: String? {
        switch self {
        case .invalidResponse: String(localized: "The update server returned an invalid response.")
        case .untrusted: String(localized: "The update information is not signed by Aether and was ignored.")
        }
    }
}
