import AppKit
import UserNotifications

/// Optional macOS notifications: new catalog wallpapers and finished downloads.
/// Off until the user turns them on; macOS then asks for permission once.
@MainActor
final class NotificationService: ObservableObject {
    static let shared = NotificationService()

    @Published var notifyNewWallpapers: Bool {
        didSet { UserDefaults.standard.set(notifyNewWallpapers, forKey: Self.newKey); if notifyNewWallpapers { requestPermission() } }
    }
    @Published var notifyDownloads: Bool {
        didSet { UserDefaults.standard.set(notifyDownloads, forKey: Self.downloadsKey); if notifyDownloads { requestPermission() } }
    }
    @Published private(set) var permissionDenied = false

    private static let newKey = "Aether.Notify.NewWallpapers"
    private static let downloadsKey = "Aether.Notify.Downloads"

    private init() {
        notifyNewWallpapers = UserDefaults.standard.bool(forKey: Self.newKey)
        notifyDownloads = UserDefaults.standard.bool(forKey: Self.downloadsKey)
    }

    func requestPermission() {
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            permissionDenied = !granted
        }
    }

    func announceArrivals(_ items: [Wallpaper]) {
        guard notifyNewWallpapers, !items.isEmpty else { return }
        let body = NotificationText.arrivals(items.map(\.title), community: items.filter(\.isCommunity).count)
        post(id: "arrivals-\(Date().timeIntervalSince1970)", title: String(localized: "New wallpapers in Aether"), body: body)
    }

    /// Only when Aether is not in front, so it never interrupts someone watching the progress.
    func announceDownloadsFinished(count: Int) {
        guard notifyDownloads, count > 0, !NSApp.isActive else { return }
        post(id: "downloads-\(Date().timeIntervalSince1970)", title: String(localized: "Downloads finished"),
             body: count == 1 ? String(localized: "1 wallpaper is ready to use offline.")
                              : String(localized: "\(count) wallpapers are ready to use offline."))
    }

    private func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}

enum NotificationText {
    static func arrivals(_ titles: [String], community: Int) -> String {
        let named = titles.prefix(2).map { "“\($0)”" }.joined(separator: ", ")
        let rest = titles.count - min(2, titles.count)
        var text = rest > 0 ? String(localized: "\(named) and \(rest) more") : named
        if community > 0 { text += " · " + String(localized: "\(community) from community artists") }
        return text
    }
}
