import Foundation
import CoreGraphics

enum PerformanceMode: String, Codable, CaseIterable, Identifiable {
    case efficient = "Efficient"
    case balanced = "Balanced"
    case maximum = "Maximum"
    var id: Self { self }

    var description: String {
        switch self {
        case .efficient: "Lower resolution and power use"
        case .balanced: "Recommended quality and efficiency"
        case .maximum: "Native quality for connected displays"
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
}

