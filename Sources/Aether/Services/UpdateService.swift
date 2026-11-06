import Foundation
import SwiftUI

struct UpdateManifest: Codable {
    var version: String
    var build: Int
    var minimumSystemVersion: String
    var downloadURL: URL
    var releaseNotesURL: URL?
    var sha256: String
}

@MainActor
final class UpdateService: ObservableObject {
    @Published private(set) var status = "Update service is not configured"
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
            status = "Update service is not configured"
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
            let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
            if manifest.version.compare(current, options: .numeric) == .orderedDescending {
                availableUpdate = manifest
                status = "Aether \(manifest.version) is available"
            } else {
                availableUpdate = nil
                status = "Aether is up to date"
            }
        } catch {
            status = "Update check failed: \(error.localizedDescription)"
        }
    }
}

private enum UpdateFailure: LocalizedError {
    case invalidResponse
    var errorDescription: String? { "The update server returned an invalid response." }
}
