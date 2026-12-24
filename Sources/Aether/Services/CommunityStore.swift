import Foundation
import SwiftUI

@MainActor
final class CommunityStore: ObservableObject {
    static let shared = CommunityStore()
    struct Summary: Decodable { let average: Double; let count: Int }
    private struct RatingRow: Decodable { let id: String; let average: Double; let count: Int }
    private struct KeepRow: Decodable { let id: String; let count: Int }
    /// `keeps` is optional so the app still works against a website without it.
    private struct RatingResponse: Decodable { let ratings: [RatingRow]; let keeps: [KeepRow]? }
    @Published private(set) var hasLoaded = false
    @Published private(set) var summaries: [UUID: Summary] = [:] { didSet { revision &+= 1 } }
    /// How many installations kept each Aether wallpaper for a day (Popular order).
    @Published private(set) var keepCounts: [UUID: Int] = [:] { didSet { revision &+= 1 } }
    /// Changes whenever ratings or keep counts change; galleries use it to reuse their sorted list.
    private(set) var revision = 0
    @Published private(set) var ownRatings: [String: Int] = UserDefaults.standard.dictionary(forKey: "Aether.OwnRatings") as? [String: Int] ?? [:]
    @Published var analyticsEnabled = UserDefaults.standard.bool(forKey: "Aether.ShareUsage") {
        didSet { UserDefaults.standard.set(analyticsEnabled, forKey: "Aether.ShareUsage") }
    }
    /// The person's choice in the welcome or in Settings: count finished downloads for artists.
    /// Nothing is counted until they made it (0.66.1, App Review guideline 5.1.1(ii)).
    static let countDownloadsKey = "Aether.CountDownloads"
    @Published var countsDownloads = UserDefaults.standard.bool(forKey: CommunityStore.countDownloadsKey) {
        didSet { UserDefaults.standard.set(countsDownloads, forKey: Self.countDownloadsKey) }
    }
    @Published private(set) var message: String?
    @Published private(set) var busy = false
    private var lastRefresh = Date.distantPast
    private var refreshing = false
    private var clientID: String {
        if let value = UserDefaults.standard.string(forKey: "Aether.CommunityID") { return value }
        let value = UUID().uuidString.lowercased()
        UserDefaults.standard.set(value, forKey: "Aether.CommunityID")
        return value
    }
    /// Aether's website only: no cookies, no cache on disk, and a redirect never leaves the site, so
    /// the installation identifier can't be passed on to another server (0.65.6).
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 60
        return URLSession(configuration: configuration, delegate: SameSiteRedirects(), delegateQueue: nil)
    }()
    private let base = URL(string: "https://aetherart.app/api/")!

    func refresh() async {
        guard !refreshing, Date().timeIntervalSince(lastRefresh) > 60 else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let data = try await request("ratings", method: "GET")
            let result = try JSONDecoder().decode(RatingResponse.self, from: data)
            var next: [UUID: Summary] = [:]
            for row in result.ratings {
                guard let id = UUID(uuidString: row.id), row.count > 0,
                      row.average.isFinite, (1...5).contains(row.average) else { continue }
                next[id] = Summary(average: row.average, count: row.count)
            }
            summaries = next
            var keeps: [UUID: Int] = [:]
            for row in result.keeps ?? [] {
                guard let id = UUID(uuidString: row.id), row.count > 0 else { continue }
                keeps[id] = row.count
            }
            keepCounts = keeps
            hasLoaded = true
            lastRefresh = Date()
        } catch { /* Offline gallery remains usable; never invent aggregate ratings. */ }
    }

    func rate(_ wallpaper: Wallpaper, stars: Int) async {
        guard wallpaper.remoteAsset != nil, (1...5).contains(stars), !busy else { return }
        busy = true; message = nil
        defer { busy = false }
        do {
            let data = try await request("ratings", body: ["wallpaperID": wallpaper.id.uuidString.lowercased(), "stars": stars])
            let result = try JSONDecoder().decode(Summary.self, from: data)
            guard result.count > 0, (1...5).contains(result.average) else { throw URLError(.cannotParseResponse) }
            summaries[wallpaper.id] = result
            ownRatings[wallpaper.id.uuidString] = stars
            UserDefaults.standard.set(ownRatings, forKey: "Aether.OwnRatings")
            message = String(localized: "Your rating was saved. Thank you.")
        } catch { message = String(localized: "Your rating was not saved. Check your connection and try again.") }
    }

    func report(_ wallpaper: Wallpaper, reason: String, details: String) async -> Bool {
        guard wallpaper.remoteAsset != nil, !busy else { return false }
        busy = true; message = nil
        defer { busy = false }
        do {
            _ = try await request("reports", body: ["wallpaperID": wallpaper.id.uuidString.lowercased(), "reason": reason, "details": String(details.prefix(1000))])
            message = String(localized: "Your report was sent to Aether for review.")
            return true
        } catch { message = String(localized: "Your report was not sent. Please try again or contact contact@aetherart.app."); return false }
    }

    /// Counts a finished download so artists can see how often their work is used (0.64.10).
    /// Sent only with the person's consent (0.66.1), with only the wallpaper's ID: no installation
    /// identifier. With usage sharing on, the usage record is also sent, as before.
    func recordDownload(_ id: UUID) async {
        if countsDownloads { _ = try? await Self.session.data(for: Self.downloadCountRequest(wallpaperID: id)) }
        guard analyticsEnabled else { return }
        _ = try? await request("events", body: ["type": "download", "wallpaperID": id.uuidString.lowercased()])
    }

    /// The anonymous download count: the wallpaper's ID and nothing else (no X-Aether-Client).
    nonisolated static func downloadCountRequest(wallpaperID: UUID) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://aetherart.app/api/downloads")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"wallpaperID":"\#(wallpaperID.uuidString.lowercased())"}"#.utf8)
        return request
    }

    /// Reports once that this installation kept an Aether wallpaper for a day (only with usage
    /// sharing on). Returns whether the website accepted it.
    func recordKeep(_ id: UUID) async -> Bool {
        guard analyticsEnabled else { return false }
        return (try? await request("keeps", body: ["wallpaperID": id.uuidString.lowercased()])) != nil
    }

    func recordActiveDay() async {
        guard analyticsEnabled else { return }
        _ = try? await request("events", body: ["type": "active"])
    }

    func deleteParticipation() async {
        guard !busy else { return }
        busy = true; analyticsEnabled = false
        defer { busy = false }
        do {
            _ = try await request("participation", method: "DELETE")
            ownRatings = [:]
            UserDefaults.standard.removeObject(forKey: "Aether.OwnRatings")
            UserDefaults.standard.removeObject(forKey: "Aether.CommunityID")
            KeepTally.forget()
            lastRefresh = .distantPast
            await refresh()
            message = String(localized: "Your ratings, reports and optional usage records were deleted.")
        } catch { message = String(localized: "Not everything could be deleted. Try again. Usage sharing is off.") }
    }

    private func request(_ path: String, method: String = "POST", body: [String: Any]? = nil) async throws -> Data {
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 15)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if method != "GET" { request.setValue(clientID, forHTTPHeaderField: "X-Aether-Client") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await Self.session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200...299).contains(response.statusCode), data.count < 2_000_000 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// Follows a redirect only to the same host over https.
final class SameSiteRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static func allows(_ next: URL?, from original: URL?) -> Bool {
        guard let next, let original else { return false }
        return next.scheme == "https" && next.host == original.host && next.port == original.port
            && next.user == nil && next.password == nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(Self.allows(request.url, from: task.originalRequest?.url) ? request : nil)
    }
}
