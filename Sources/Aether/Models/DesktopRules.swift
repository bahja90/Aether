import CoreGraphics
import Foundation

/// What every display shows, saved under a name so it can come back with one click (0.67).
struct WallpaperSetup: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// Display ID → what it shows there.
    var assignments: [String: DisplayAssignment]

    static let limit = 50
    static let maximumNameLength = 80
    static let maximumDisplays = 32

    /// A name without surrounding spaces, or nil when nothing is left.
    static func cleanName(_ name: String) -> String? {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumNameLength))
        return clean.isEmpty ? nil : clean
    }

    /// Saved data with values inside their limits; nil when it can't be used.
    var checked: WallpaperSetup? {
        guard let clean = Self.cleanName(name), !assignments.isEmpty, assignments.count <= Self.maximumDisplays else { return nil }
        var copy = self
        copy.name = clean
        copy.assignments = assignments.mapValues { value in
            var value = value
            value.playbackRate = Wallpaper.safePlaybackRate(value.playbackRate)
            return value
        }
        return copy
    }
}

/// "While this app is open (or in front), pause, or show this wallpaper or setup" (0.67).
struct AppRule: Codable, Hashable, Identifiable {
    enum Moment: String, Codable, CaseIterable, Identifiable {
        case open = "While it is open", front = "Only in front"
        var id: Self { self }
    }

    enum Action: String, Codable, CaseIterable, Identifiable {
        case pause = "Pause", wallpaper = "Show a wallpaper", setup = "Show a setup"
        var id: Self { self }
    }

    var id = UUID()
    var bundleID: String
    var appName: String
    var moment = Moment.open
    var action = Action.pause
    var wallpaperID: UUID?
    var setupID: UUID?
    var isEnabled = true

    static let limit = 100

    /// Enough is chosen for the rule to do something.
    var isComplete: Bool {
        guard !bundleID.isEmpty else { return false }
        switch action {
        case .pause: return true
        case .wallpaper: return wallpaperID != nil
        case .setup: return setupID != nil
        }
    }

    var checked: AppRule? {
        guard isComplete, bundleID.count <= 255 else { return nil }
        var copy = self
        copy.appName = WallpaperSetup.cleanName(appName) ?? bundleID
        return copy
    }
}

/// Which rules count right now. No AppKit here, so it can be tested without running apps.
enum AppRulePolicy {
    struct Decision: Equatable {
        /// A rule that pauses the animation.
        var pause: AppRule?
        /// A rule that shows a wallpaper or a setup.
        var show: AppRule?
    }

    /// Rules for the app in front come before rules for apps that are only open; otherwise the
    /// first rule in the list wins.
    static func decide(_ rules: [AppRule], running: Set<String>, front: String?) -> Decision {
        let matching = rules.filter { rule in
            guard rule.isEnabled, rule.isComplete else { return false }
            return rule.moment == .front ? rule.bundleID == front : running.contains(rule.bundleID)
        }
        let ordered = matching.filter { $0.bundleID == front } + matching.filter { $0.bundleID != front }
        return Decision(pause: ordered.first { $0.action == .pause }, show: ordered.first { $0.action != .pause })
    }

    /// What returns when a rule ends: the wallpapers from before it, except on displays where the
    /// person chose something else in the meantime.
    static func restored(_ before: [String: DisplayAssignment], current: [String: DisplayAssignment],
                         chosen: Set<String>) -> [String: DisplayAssignment] {
        var result = before
        for id in chosen { result[id] = current[id] }
        return result
    }
}

/// Whether a click landed on the desktop and not on a window, the Dock or the menu bar. Only
/// window positions are read, never titles or contents.
enum DesktopClick {
    /// `point` and the windows use a top-left origin on the primary display. `windows` come from
    /// macOS from front to back, without the desktop's own.
    static func reachesDesktop(_ point: CGPoint, windows: [[String: Any]]) -> Bool {
        !windows.contains { window in
            guard ((window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1) > 0.05,
                  let layer = window[kCGWindowLayer as String] as? Int, layer >= 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            // The Dock keeps an invisible window over the whole screen; only a part of it is the Dock.
            if layer == Int(CGWindowLevelForKey(.dockWindow)), rect.width >= 800, rect.height >= 500 { return false }
            return rect.contains(point)
        }
    }

    /// The Dock's window covers the whole screen, so macOS doesn't tell where the Dock itself is.
    /// It does keep the Dock's strip out of the space for windows; a click there counts as the Dock.
    /// All values use AppKit's bottom-left origin. The strip on top is the menu bar, a window of its own.
    static func isInDockStrip(_ point: CGPoint, screen: CGRect, visible: CGRect) -> Bool {
        screen.contains(point) && (point.y < visible.minY || point.x < visible.minX || point.x > visible.maxX)
    }
}
