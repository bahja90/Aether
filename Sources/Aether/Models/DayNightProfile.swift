import Foundation

/// Parts of the day a time-of-day wallpaper can follow. Dawn and dusk are optional.
enum DayPhase: String, Codable, CaseIterable, Identifiable, Sendable {
    case dawn = "Dawn", day = "Day", dusk = "Dusk", night = "Night"
    var id: Self { self }
}

struct DayNightProfile: Codable, Equatable {
    var isEnabled = false
    var dayWallpaperID: UUID?
    var nightWallpaperID: UUID?
    var dayMinute = 7 * 60
    var nightMinute = 19 * 60
    var displayID: String?
    var dayPlaylistID: UUID? = nil
    var nightPlaylistID: UUID? = nil
    // 0.61: optional dawn and dusk. Optional so older saved profiles still decode.
    var dawnWallpaperID: UUID? = nil
    var duskWallpaperID: UUID? = nil
    var dawnMinute: Int? = nil
    var duskMinute: Int? = nil

    func isDay(at minute: Int) -> Bool {
        if dayMinute < nightMinute { return minute >= dayMinute && minute < nightMinute }
        return minute >= dayMinute || minute < nightMinute
    }

    /// One coloured stretch of the 24-hour timeline.
    struct Segment: Equatable {
        let phase: DayPhase
        let start: Int
        let length: Int
    }

    /// The day from midnight to midnight as phases, for the Automation timeline. The phase that
    /// runs past midnight appears twice: at the start of the day and at the end.
    var segments: [Segment] {
        var starts: [(minute: Int, phase: DayPhase)] = [(dayMinute, .day), (nightMinute, .night)]
        if dawnWallpaperID != nil, let dawnMinute, (0..<1440).contains(dawnMinute) { starts.append((dawnMinute, .dawn)) }
        if duskWallpaperID != nil, let duskMinute, (0..<1440).contains(duskMinute) { starts.append((duskMinute, .dusk)) }
        var seen = Set<Int>()
        starts = starts.filter { (0..<1440).contains($0.minute) && seen.insert($0.minute).inserted }.sorted { $0.minute < $1.minute }
        guard let first = starts.first, let last = starts.last else { return [Segment(phase: .day, start: 0, length: 1440)] }
        var result: [Segment] = []
        if first.minute > 0 { result.append(Segment(phase: last.phase, start: 0, length: first.minute)) }
        for (index, item) in starts.enumerated() {
            let end = index + 1 < starts.count ? starts[index + 1].minute : 1440
            if end > item.minute { result.append(Segment(phase: item.phase, start: item.minute, length: end - item.minute)) }
        }
        return result
    }

    /// A draggable start time on the timeline. Dawn and dusk appear once they have a wallpaper.
    struct Handle: Equatable {
        let phase: DayPhase
        let minute: Int
    }

    var handles: [Handle] {
        var result = [Handle(phase: .day, minute: dayMinute), Handle(phase: .night, minute: nightMinute)]
        if dawnWallpaperID != nil { result.append(Handle(phase: .dawn, minute: dawnMinute ?? 6 * 60)) }
        if duskWallpaperID != nil { result.append(Handle(phase: .dusk, minute: duskMinute ?? 18 * 60)) }
        return result
    }

    /// The minute under a point on a timeline `width` wide, rounded to 15 minutes.
    static func snappedMinute(x: CGFloat, width: CGFloat) -> Int {
        guard width > 0, x.isFinite else { return 0 }
        let raw = Double(min(max(x, 0), width) / width) * 1440
        return min(1425, Int((raw / 15).rounded()) * 15)
    }

    /// Moves the start of one phase.
    mutating func setStart(_ phase: DayPhase, minute: Int) {
        let safe = min(max(minute, 0), 1439)
        switch phase {
        case .dawn: dawnMinute = safe
        case .day: dayMinute = safe
        case .dusk: duskMinute = safe
        case .night: nightMinute = safe
        }
    }

    /// Which part of the day `minute` (0..<1440) falls in. Each phase starts at its own time and
    /// lasts until the next phase starts; dawn and dusk count only when they have a wallpaper.
    func phase(at minute: Int) -> DayPhase {
        var starts: [(minute: Int, phase: DayPhase)] = [(dayMinute, .day), (nightMinute, .night)]
        if dawnWallpaperID != nil, let dawnMinute, (0..<1440).contains(dawnMinute) { starts.append((dawnMinute, .dawn)) }
        if duskWallpaperID != nil, let duskMinute, (0..<1440).contains(duskMinute) { starts.append((duskMinute, .dusk)) }
        // Two phases at the same minute: keep the first one listed (day and night win).
        var seen = Set<Int>()
        starts = starts.filter { seen.insert($0.minute).inserted }.sorted { $0.minute < $1.minute }
        return (starts.last { $0.minute <= minute } ?? starts.last)?.phase ?? .day
    }

    func wallpaperID(for phase: DayPhase) -> UUID? {
        switch phase {
        case .dawn: dawnWallpaperID
        case .day: dayWallpaperID
        case .dusk: duskWallpaperID
        case .night: nightWallpaperID
        }
    }

    /// Playlists can follow day and night; dawn and dusk show one wallpaper.
    func playlistID(for phase: DayPhase) -> UUID? {
        switch phase {
        case .day: dayPlaylistID
        case .night: nightPlaylistID
        case .dawn, .dusk: nil
        }
    }

    var isValid: Bool {
        (0..<1440).contains(dayMinute) && (0..<1440).contains(nightMinute)
        && dayMinute != nightMinute && (dayWallpaperID != nil || dayPlaylistID != nil)
        && (nightWallpaperID != nil || nightPlaylistID != nil) && displayID != nil
    }
}
