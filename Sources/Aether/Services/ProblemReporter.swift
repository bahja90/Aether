import AppKit
import Foundation

/// Help → Report a Problem: an email to Aether support with the user's description and,
/// if they agree, an anonymised diagnostics file (no titles, names, file paths or media).
@MainActor
enum ProblemReporter {
    static let address = "contact@aetherart.app"

    static func appVersion() -> String {
        let marketing = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "local"
        return "\(marketing) (\(build))"
    }

    static func macModel() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "unknown" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }

    /// A plain-text summary. Wallpapers and displays appear only as counts and kinds.
    static func diagnostics(engine: WallpaperEngine, displays: DisplayManager, library: WallpaperLibrary) async -> String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var lines = [
            "Aether Engine \(appVersion())",
            "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) on \(macModel())",
            "Language: \(Locale.preferredLanguages.first ?? "unknown")",
            "Displays: \(displays.displays.count) — " + displays.displays.map { "\($0.pixelWidth)×\($0.pixelHeight)" }.joined(separator: ", "),
            "Running: \(engine.assignments.count) display(s); " + engine.assignments.values.map { assignment in
                let kind = library.wallpaper(id: assignment.wallpaperID)?.kind == .animated ? "video" : "still"
                return "\(kind) \(assignment.scalingMode.rawValue)"
            }.joined(separator: ", "),
            "Status: \(engine.status)",
            "Paused: manual=\(engine.isManuallyPaused) reason=\(engine.suspensionReason ?? "none") covered=\(engine.coveredScreens.count)",
            "Playback quality: \(engine.performanceMode.rawValue)",
            "Effects: depth=\(engine.livingScene.depthEnabled) trail=\(engine.livingScene.trailEnabled) light=\(engine.livingScene.pointerLight) clock=\(engine.livingScene.clock.isEnabled) onVideos=\(engine.livingScene.effectsOnVideos)",
            "Library: \(library.wallpapers.filter { $0.sourceURL != nil && $0.remoteAsset == nil }.count) imports, \(library.wallpapers.filter { $0.remoteAsset != nil && $0.sourceURL != nil }.count) downloads",
            "Problem: \(engine.playbackIssue?.message ?? "none")",
            "",
            "Recent events (anonymised):"
        ]
        let log = await DiagnosticsService.shared.exportText()
        lines.append(contentsOf: log.split(separator: "\n").suffix(200).map(String.init))
        return lines.joined(separator: "\n")
    }

    /// Opens a new email in the user's mail app. Returns false when no mail app can send it;
    /// the caller then offers to copy the text instead.
    static func compose(description: String, diagnostics: String?) -> Bool {
        let subject = "Aether problem report — \(appVersion())"
        var body = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty { body = String(localized: "(No description)") }
        var items: [Any] = [body]
        if let diagnostics {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-Diagnostics.txt")
            if (try? diagnostics.write(to: url, atomically: true, encoding: .utf8)) != nil { items.append(url) }
        }
        if let service = NSSharingService(named: .composeEmail), service.canPerform(withItems: items) {
            service.recipients = [address]
            service.subject = subject
            service.perform(withItems: items)
            return true
        }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = address
        components.queryItems = [URLQueryItem(name: "subject", value: subject),
                                 URLQueryItem(name: "body", value: String(body.prefix(1500)))]
        if let url = components.url, NSWorkspace.shared.open(url) {
            if let diagnostics {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(diagnostics, forType: .string)
            }
            return true
        }
        return false
    }
}
