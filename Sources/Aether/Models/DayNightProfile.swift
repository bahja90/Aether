import Foundation

struct DayNightProfile: Codable, Equatable {
    var isEnabled = false
    var dayWallpaperID: UUID?
    var nightWallpaperID: UUID?
    var dayMinute = 7 * 60
    var nightMinute = 19 * 60
    var displayID: String?
    var dayPlaylistID: UUID? = nil
    var nightPlaylistID: UUID? = nil

    func isDay(at minute: Int) -> Bool {
        if dayMinute < nightMinute { return minute >= dayMinute && minute < nightMinute }
        return minute >= dayMinute || minute < nightMinute
    }
    var isValid: Bool {
        (0..<1440).contains(dayMinute) && (0..<1440).contains(nightMinute)
        && dayMinute != nightMinute && (dayWallpaperID != nil || dayPlaylistID != nil)
        && (nightWallpaperID != nil || nightPlaylistID != nil) && displayID != nil
    }
}

