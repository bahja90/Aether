import Foundation

/// The feel of a wallpaper, worked out from its colours and tags (no network, no new data).
enum WallpaperMood: String, CaseIterable, Identifiable, Sendable {
    case calm, moody, bright, vivid, warm, cool
    var id: Self { self }

    var title: String {
        switch self {
        case .calm: String(localized: "Calm")
        case .moody: String(localized: "Moody")
        case .bright: String(localized: "Bright")
        case .vivid: String(localized: "Vivid")
        case .warm: String(localized: "Warm")
        case .cool: String(localized: "Cool")
        }
    }

    var symbol: String {
        switch self {
        case .calm: "leaf"
        case .moody: "moon"
        case .bright: "sun.max"
        case .vivid: "paintpalette"
        case .warm: "flame"
        case .cool: "snowflake"
        }
    }

    /// Words in titles and tags that also point to a mood.
    private var words: [String] {
        switch self {
        case .calm: ["calm", "quiet", "serene", "still", "mist", "fog", "zen", "soft", "silence", "peace"]
        case .moody: ["night", "dark", "storm", "noir", "midnight", "shadow", "rain"]
        case .bright: ["day", "sunny", "light", "morning", "bright"]
        case .vivid: ["neon", "vivid", "electric", "colorful", "colourful", "synthwave", "cyberpunk"]
        case .warm: ["sunset", "desert", "autumn", "fire", "golden", "warm", "dune"]
        case .cool: ["ice", "snow", "ocean", "sea", "winter", "glacier", "arctic", "cool"]
        }
    }

    /// Every mood that fits. A wallpaper can have several, or none.
    static func moods(of wallpaper: Wallpaper) -> Set<WallpaperMood> {
        let colours = [wallpaper.palette.primary, wallpaper.palette.secondary, wallpaper.palette.accent]
            .compactMap(HSB.init(hex:))
        var result = Set<WallpaperMood>()
        if !colours.isEmpty {
            let brightness = colours.map(\.brightness).reduce(0, +) / Double(colours.count)
            let saturation = colours.map(\.saturation).reduce(0, +) / Double(colours.count)
            let warmth = colours.filter(\.isSaturated).map { $0.isWarm ? 1.0 : -1.0 }.reduce(0, +)
            if brightness < 0.35 { result.insert(.moody) }
            if brightness > 0.7 { result.insert(.bright) }
            if saturation > 0.6, brightness > 0.35 { result.insert(.vivid) }
            if saturation < 0.35, brightness >= 0.3 { result.insert(.calm) }
            if warmth >= 1 { result.insert(.warm) }
            if warmth <= -1 { result.insert(.cool) }
        }
        let text = ([wallpaper.title] + wallpaper.displayTags).joined(separator: " ").lowercased()
        for mood in allCases where mood.words.contains(where: { text.contains($0) }) { result.insert(mood) }
        return result
    }
}

/// Picture size and shape, for Discover's Resolution filter.
enum ResolutionFilter: String, CaseIterable, Identifiable, Sendable {
    case fourK, fiveK, ultrawide, portrait
    var id: Self { self }

    var title: String {
        switch self {
        case .fourK: String(localized: "4K or Larger")
        case .fiveK: String(localized: "5K or Larger")
        case .ultrawide: String(localized: "Ultrawide")
        case .portrait: String(localized: "Portrait")
        }
    }

    func matches(_ wallpaper: Wallpaper) -> Bool {
        guard let largest = wallpaper.variants.max(by: { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }) else {
            return false
        }
        let long = max(largest.pixelWidth, largest.pixelHeight)
        switch self {
        case .fourK: return long >= 3840
        case .fiveK: return long >= 5120
        case .ultrawide: return largest.aspectRatio >= 2.1
        case .portrait: return largest.pixelHeight > largest.pixelWidth
        }
    }
}

/// Curated rows that change by themselves over the year: the season's picks and the week's
/// new arrivals. Worked out on this Mac from tags and dates, so they need no catalog change.
enum CuratedCollections {
    enum Season: String, CaseIterable, Sendable {
        case winter, spring, summer, autumn

        var title: String {
            switch self {
            case .winter: String(localized: "Winter Picks")
            case .spring: String(localized: "Spring Picks")
            case .summer: String(localized: "Summer Picks")
            case .autumn: String(localized: "Autumn Picks")
            }
        }

        var subtitle: String {
            switch self {
            case .winter: String(localized: "Snow, ice and long nights")
            case .spring: String(localized: "Blossom, gardens and fresh light")
            case .summer: String(localized: "Sun, sea and warm evenings")
            case .autumn: String(localized: "Golden leaves and misty forests")
            }
        }

        var words: [String] {
            switch self {
            case .winter: ["winter", "snow", "ice", "frost", "glacier", "arctic", "christmas", "aurora", "cold"]
            case .spring: ["spring", "blossom", "cherry", "flower", "bloom", "garden", "meadow", "sakura"]
            case .summer: ["summer", "beach", "sea", "ocean", "sun", "tropical", "island", "coast", "wave"]
            case .autumn: ["autumn", "fall", "leaves", "harvest", "maple", "golden", "forest", "mist"]
            }
        }
    }

    /// Countries in the southern hemisphere, where the seasons are the other way round.
    private static let southern: Set<String> = ["AU", "NZ", "ZA", "AR", "CL", "UY", "PY", "BR", "PE", "BO", "NA", "BW", "LS", "SZ", "MZ", "MG", "ZW", "ZM", "MU", "FJ", "PG"]

    static func season(on date: Date, region: String?, calendar: Calendar = Calendar(identifier: .gregorian)) -> Season {
        let month = calendar.component(.month, from: date)
        let north: Season
        switch month {
        case 12, 1, 2: north = .winter
        case 3, 4, 5: north = .spring
        case 6, 7, 8: north = .summer
        default: north = .autumn
        }
        guard let region, southern.contains(region.uppercased()) else { return north }
        switch north {
        case .winter: return .summer
        case .spring: return .autumn
        case .summer: return .winter
        case .autumn: return .spring
        }
    }

    static func matches(_ wallpaper: Wallpaper, season: Season) -> Bool {
        let text = ([wallpaper.title, wallpaper.collection] + wallpaper.displayTags + wallpaper.category.searchTerms)
            .joined(separator: " ").lowercased()
        return season.words.contains { text.contains($0) }
    }

    /// Aether wallpapers first seen on this Mac in the last seven days, newest first.
    static func newThisWeek(_ recent: [Wallpaper], firstSeen: [String: Date], now: Date = Date()) -> [Wallpaper] {
        let start = now.addingTimeInterval(-7 * 24 * 3600)
        return recent.filter { (firstSeen[$0.id.uuidString] ?? .distantPast) >= start }
    }
}

/// Hue, saturation and brightness of a hex colour such as "261E46".
struct HSB: Sendable {
    let hue: Double, saturation: Double, brightness: Double

    init?(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard clean.count == 6, let value = UInt32(clean, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        let maxC = max(r, g, b), minC = min(r, g, b), delta = maxC - minC
        brightness = maxC
        saturation = maxC == 0 ? 0 : delta / maxC
        var h = 0.0
        if delta > 0 {
            if maxC == r { h = 60 * ((g - b) / delta).truncatingRemainder(dividingBy: 6) }
            else if maxC == g { h = 60 * ((b - r) / delta + 2) }
            else { h = 60 * ((r - g) / delta + 4) }
        }
        hue = h < 0 ? h + 360 : h
    }

    var isSaturated: Bool { saturation >= 0.25 && brightness >= 0.2 }
    /// Reds, oranges and yellows count as warm; greens, blues and purples as cool.
    var isWarm: Bool { hue < 70 || hue >= 330 }
}
