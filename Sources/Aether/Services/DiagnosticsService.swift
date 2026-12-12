import Foundation
import CryptoKit

actor DiagnosticsService {
    static let shared = DiagnosticsService()
    private let logURL: URL

    init() {
        let logs = (try? FileManager.default.url(
            for: .libraryDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("Logs/Aether", isDirectory: true)) ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        logURL = logs.appendingPathComponent("Aether.log")
    }

    func record(_ event: String) {
        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(event)\n"
        guard let data = line.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: logURL.path),
           let handle = try? FileHandle(forWritingTo: logURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: logURL, options: .atomic)
        }
        trimIfNeeded()
    }

    func exportText() -> String {
        Self.redactPaths((try? String(contentsOf: logURL, encoding: .utf8)) ?? "No diagnostic events recorded.")
    }

    /// Stable, non-reversible short token so logs can correlate events without
    /// recording wallpaper titles (personal file names) or display names.
    nonisolated static func token(_ value: String, kind: String) -> String {
        let digest = SHA256.hash(data: Data((kind + ":" + value).utf8))
        return kind + "#" + digest.prefix(3).map { String(format: "%02x", $0) }.joined()
    }

    /// Replaces every display name with "a display", longest first so that one name inside
    /// another ("Studio Display" in "Studio Display (2)") is removed whole.
    nonisolated static func redactDisplayNames(_ text: String, names: [String]) -> String {
        Set(names.map { $0.trimmingCharacters(in: .whitespaces) }).filter { $0.count >= 2 }
            .sorted { $0.count > $1.count }
            .reduce(text) { result, name in result.replacingOccurrences(of: name, with: "a display") }
    }

    /// Replace the user's home folder in any path with "~".
    nonisolated static func redactPaths(_ text: String) -> String {
        text.replacingOccurrences(of: #"/Users/[^/\s]+"#, with: "~", options: .regularExpression)
    }

    private func trimIfNeeded() {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: logURL.path),
              let size = attributes[.size] as? Int,
              size > 1_000_000,
              let data = try? Data(contentsOf: logURL) else { return }
        try? Data(data.suffix(500_000)).write(to: logURL, options: .atomic)
    }
}
