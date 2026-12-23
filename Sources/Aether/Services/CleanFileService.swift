import Foundation

/// Downloads the originals without the watermark from Aether's website (0.66, ADR 0017).
///
/// They are not in public storage. The app sends the purchase that Apple signed; the website checks
/// Apple's signature itself and answers with a pass for one hour, and the pass opens the download.
/// The app can't grant anything here: without a purchase the website accepts there is no file.
actor CleanFileService {
    static let shared = CleanFileService()

    enum Failure: Error, Equatable {
        /// The pass ran out; a new one is fetched once.
        case passExpired
        /// The website doesn't accept the purchase, or today's limit is reached: asking again soon won't help.
        case refused
        case unavailable

        init(status: Int) {
            switch status {
            case 401: self = .passExpired
            case 400, 403, 404, 429: self = .refused
            default: self = .unavailable
            }
        }
    }

    private static let base = URL(string: "https://aetherart.app/api/clean/")!
    private struct Pass { let value: String; let purchase: String; let expires: Date }
    private struct PassAnswer: Decodable { let pass: String; let expiresIn: Double }
    private var pass: Pass?

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 60
        return URLSession(configuration: configuration, delegate: SameSiteRedirects(), delegateQueue: nil)
    }()

    /// A checked file (size and SHA-256 from the catalog) at a temporary place owned by the caller.
    /// An interrupted download continues where it stopped.
    func download(_ asset: RemoteWallpaperAsset, wallpaperID: UUID, purchase: String, to folder: URL,
                  progress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        let partial = folder.appendingPathComponent(asset.sha256.lowercased()).appendingPathExtension("partial")
        do {
            return try await transfer(asset, wallpaperID, pass: currentPass(for: purchase), partial, progress)
        } catch Failure.passExpired {
            pass = nil
            return try await transfer(asset, wallpaperID, pass: currentPass(for: purchase), partial, progress)
        }
    }

    private func transfer(_ asset: RemoteWallpaperAsset, _ id: UUID, pass: String, _ partial: URL,
                          _ progress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        try await RemoteWallpaperCatalog.resumableTransfer(Self.fileRequest(id, pass: pass), expected: asset, partial: partial,
                                                           delegate: SameSiteRedirects(), isTrusted: Self.isTrusted,
                                                           refusal: Failure.init(status:), progress: progress)
    }

    private func currentPass(for purchase: String) async throws -> String {
        if let pass, pass.purchase == purchase, pass.expires > Date() { return pass.value }
        let (data, response) = try await Self.session.data(for: Self.passRequest(purchase))
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw Failure.unavailable }
        guard status == 200 else { throw Failure(status: status) }
        guard data.count < 4_096, let answer = try? JSONDecoder().decode(PassAnswer.self, from: data),
              Self.isPass(answer.pass), answer.expiresIn.isFinite else { throw Failure.unavailable }
        // A minute early, so a pass doesn't run out between the check and the request.
        pass = Pass(value: answer.pass, purchase: purchase,
                    expires: Date().addingTimeInterval(min(max(answer.expiresIn - 60, 0), 3_600)))
        return answer.pass
    }

    // MARK: What is sent

    /// The signed purchase and nothing else: no installation identifier, no cookies.
    nonisolated static func passRequest(_ purchase: String) throws -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent("pass"), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["transaction": purchase])
        return request
    }

    nonisolated static func fileRequest(_ id: UUID, pass: String) -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent(id.uuidString.lowercased()), cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpShouldHandleCookies = false
        request.setValue("Bearer \(pass)", forHTTPHeaderField: "Authorization")
        return request
    }

    nonisolated static func isTrusted(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == base.host && url.port == nil && url.user == nil && url.password == nil
    }

    nonisolated static func isPass(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}
