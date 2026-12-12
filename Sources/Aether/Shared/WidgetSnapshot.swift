import Foundation

/// The few values Aether shares with its desktop widget in the app group's defaults.
///
/// This file is compiled into both the app and the widget extension (see the Xcode project), so
/// the two always agree on the keys, and `swift test` covers the widget's reading rules.
///
/// Format history: 0.64 wrote the same keys without `schemaVersion` (read as version 0, which is
/// compatible). 0.65 adds `schemaVersion` and `appVersion`. A widget that finds a newer schema
/// than it knows shows the "Open Aether" state instead of guessing.
struct WidgetSnapshot: Equatable {
    static let currentSchema = 1
    /// The widget asks WidgetKit for a fresh entry this often, so one missed reload heals by
    /// itself (0.64 used `.never`). Reading the snapshot is a few bytes and one small picture.
    static let refreshInterval: TimeInterval = 30 * 60
    static let thumbnailName = "now-showing.jpg"

    enum Key {
        static let title = "title"
        static let animated = "animated"
        static let paused = "paused"
        static let displays = "displays"
        static let updated = "updated"
        static let schemaVersion = "schemaVersion"
        static let appVersion = "appVersion"
    }

    var title: String?
    var animated = false
    var paused = false
    var displays = 0
    var updated: Date?
    var schema = WidgetSnapshot.currentSchema
    var appVersion: String?

    func write(to defaults: UserDefaults) {
        defaults.set(title, forKey: Key.title)
        defaults.set(animated, forKey: Key.animated)
        defaults.set(paused, forKey: Key.paused)
        defaults.set(displays, forKey: Key.displays)
        defaults.set(updated ?? Date(), forKey: Key.updated)
        defaults.set(schema, forKey: Key.schemaVersion)
        defaults.set(appVersion, forKey: Key.appVersion)
    }

    /// What the widget should show. A snapshot from a newer, unknown format, or none at all,
    /// gives the "Open Aether" state (no title, not paused).
    static func read(from defaults: UserDefaults?) -> WidgetSnapshot {
        guard let defaults else { return WidgetSnapshot(title: nil) }
        let schema = defaults.object(forKey: Key.schemaVersion) as? Int ?? 0
        guard schema <= currentSchema else { return WidgetSnapshot(title: nil, schema: schema) }
        let title = defaults.string(forKey: Key.title)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return WidgetSnapshot(title: (title?.isEmpty ?? true) ? nil : title,
                              animated: defaults.bool(forKey: Key.animated),
                              paused: defaults.bool(forKey: Key.paused),
                              displays: defaults.integer(forKey: Key.displays),
                              updated: defaults.object(forKey: Key.updated) as? Date,
                              schema: schema,
                              appVersion: defaults.string(forKey: Key.appVersion))
    }

    /// When the widget's next entry should be made.
    static func nextRefresh(after date: Date) -> Date { date.addingTimeInterval(refreshInterval) }
}
