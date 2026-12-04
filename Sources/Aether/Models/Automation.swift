import Foundation
import CoreGraphics

enum PerformanceMode: String, Codable, CaseIterable, Identifiable {
    case efficient = "Efficient"
    case balanced = "Balanced"
    case maximum = "Maximum"
    var id: Self { self }

    var description: String {
        switch self {
        case .efficient: String(localized: "Lower resolution and power use")
        case .balanced: String(localized: "Good quality with lower power use")
        case .maximum: String(localized: "Native quality for connected displays")
        }
    }

    var maximumResolution: CGSize {
        switch self {
        case .efficient: CGSize(width: 1920, height: 1080)
        case .balanced: CGSize(width: 3840, height: 2160)
        case .maximum: .zero
        }
    }
}

/// Keep persisted playlists in minutes; units are only an editing/presentation choice.
enum RotationIntervalUnit: String, CaseIterable, Identifiable {
    case minutes = "Minutes", hours = "Hours", days = "Days"
    var id: Self { self }
    var minuteMultiplier: Int {
        switch self { case .minutes: 1; case .hours: 60; case .days: 1440 }
    }
    static func preferred(for minutes: Int) -> Self {
        if minutes > 0 && minutes.isMultiple(of: 1440) { return .days }
        if minutes > 0 && minutes.isMultiple(of: 60) { return .hours }
        return .minutes
    }
    func minutes(from text: String) -> Int? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && $0.isNumber }),
              let amount = Int(text), amount > 0 else { return nil }
        let (minutes, overflow) = amount.multipliedReportingOverflow(by: minuteMultiplier)
        guard !overflow, minutes <= RotationInterval.maximumMinutes else { return nil }
        return minutes
    }
}

enum RotationInterval {
    static let maximumMinutes = 365 * 24 * 60
    static func clampedMinutes(_ value: Int) -> Int { min(maximumMinutes, max(1, value)) }
    static func seconds(_ minutes: Int) -> TimeInterval { TimeInterval(clampedMinutes(minutes)) * 60 }
    static func description(_ minutes: Int) -> String {
        let safe = clampedMinutes(minutes)
        let unit = RotationIntervalUnit.preferred(for: safe)
        let amount = safe / unit.minuteMultiplier
        let label: String
        switch unit {
        case .minutes: label = amount == 1 ? "minute" : "minutes"
        case .hours: label = amount == 1 ? "hour" : "hours"
        case .days: label = amount == 1 ? "day" : "days"
        }
        return "\(amount) \(label)"
    }
}

struct WallpaperPlaylist: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var wallpaperIDs: [UUID]
    var intervalMinutes: Int = 30
    var shuffles = true
    var usesFavorites: Bool? = nil
    var displayID: String? = nil

    func availableWallpapers(in library: [Wallpaper]) -> [Wallpaper] {
        let selected = usesFavorites == true ? library.filter(\.isFavorite)
            : wallpaperIDs.compactMap { id in library.first { $0.id == id } }
        return selected.filter { $0.playableURL != nil }
    }
}

struct WallpaperSchedule: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var playlistID: UUID
    var hour: Int
    var minute: Int
    var weekdays: Set<Int> = Set(1...7)
    var isEnabled = true
    var lastTriggeredDay: String?
}

struct AutomationState: Codable {
    var dayNight: DayNightProfile? = nil
    var playlists: [WallpaperPlaylist] = []
    var schedules: [WallpaperSchedule] = []
    var activePlaylistID: UUID?
    var nextRotationDate: Date?
    /// Displays where the person chose a wallpaper by hand, so automatic changes wait there.
    /// Optional so files saved by earlier versions still load.
    var pausedDisplayIDs: [String]? = nil
}

