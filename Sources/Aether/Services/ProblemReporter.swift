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
        let living = engine.livingScene
        let sizes: [String] = displays.displays.map { display in "\(display.pixelWidth)×\(display.pixelHeight)" }
        var running: [String] = []
        for assignment in engine.assignments.values {
            let isVideo = library.wallpaper(id: assignment.wallpaperID)?.kind == .animated
            running.append((isVideo ? "video " : "still ") + assignment.scalingMode.rawValue)
        }
        let imports: Int = library.wallpapers.filter { $0.sourceURL != nil && $0.remoteAsset == nil }.count
        let downloads: Int = library.wallpapers.filter { $0.remoteAsset != nil && $0.sourceURL != nil }.count
        var lines: [String] = []
        lines.append("Aether Engine \(appVersion())")
        lines.append("macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) on \(macModel())")
        lines.append("Language: \(Locale.preferredLanguages.first ?? "unknown")")
        lines.append("Displays: \(displays.displays.count) — \(sizes.joined(separator: ", "))")
        lines.append("Running: \(engine.assignments.count) display(s); \(running.joined(separator: ", "))")
        lines.append("Status: \(engine.status)")
        lines.append("Paused: manual=\(engine.isManuallyPaused) reason=\(engine.suspensionReason ?? "none") covered=\(engine.coveredScreens.count)")
        lines.append("Playback quality: \(engine.performanceMode.rawValue)")
        lines.append("Effects: depth=\(living.depthEnabled) trail=\(living.trailEnabled) light=\(living.pointerLight) rings=\(living.clickRipples) clock=\(living.clock.isEnabled) onVideos=\(living.effectsOnVideos)")
        lines.append("Library: \(imports) imports, \(downloads) downloads")
        lines.append("Problem: \(engine.playbackIssue?.message ?? "none")")
        lines.append("")
        lines.append("Recent events (anonymized):")
        let log = await DiagnosticsService.shared.exportText()
        lines.append(contentsOf: log.split(separator: "\n").suffix(200).map(String.init))
        // Status lines and events can say "Applied to Built-in Retina Display"; the text promises
        // that display names are never included (#45).
        let names = displays.displays.map(\.name) + NSScreen.screens.map(\.localizedName)
        return DiagnosticsService.redactDisplayNames(lines.joined(separator: "\n"), names: names)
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
