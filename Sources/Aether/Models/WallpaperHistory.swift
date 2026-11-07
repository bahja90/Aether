import Foundation

struct WallpaperHistoryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var assignment: DisplayAssignment
}

enum WallpaperHistory {
    static let limit = 50
    static func recording(_ assignment: DisplayAssignment, in entries: [WallpaperHistoryEntry]) -> [WallpaperHistoryEntry] {
        var result = entries
        // Changing only speed/crop should not drown out actual wallpaper changes.
        result.removeAll { $0.assignment == assignment }
        result.insert(WallpaperHistoryEntry(assignment: assignment), at: 0)
        return Array(result.prefix(limit))
    }
}
