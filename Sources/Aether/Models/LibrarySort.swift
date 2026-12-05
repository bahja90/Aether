import Foundation

/// Gallery order. Raw values are stored in preferences, so they never change; `title` is what people see.
enum LibrarySort: String, CaseIterable, Identifiable {
    case newest = "Newest First", popular = "Popular", rating = "Rating", name = "Name", resolution = "Resolution"
    var id: Self { self }

    var title: String {
        switch self {
        case .newest: String(localized: "Newest")
        case .popular: String(localized: "Popular")
        case .rating: String(localized: "Top Rated")
        case .name: String(localized: "Name")
        case .resolution: String(localized: "Resolution")
        }
    }

    /// - Parameters:
    ///   - ratings: average stars per wallpaper (1–5); missing means unrated.
    ///   - ratingCounts: how many people rated each wallpaper, used for Popular.
    ///   - keepCounts: how many installations kept each wallpaper for a day; Popular's first key
    ///     (0.64). Without it, Popular orders by ratings as before.
    func sorted(_ wallpapers: [Wallpaper], ratings: [UUID: Double] = [:], ratingCounts: [UUID: Int] = [:],
                keepCounts: [UUID: Int] = [:]) -> [Wallpaper] {
        wallpapers.sorted { a, b in
            switch self {
            case .newest:
                if a.importedAt != b.importedAt { return (a.importedAt ?? .distantPast) > (b.importedAt ?? .distantPast) }
            case .popular:
                let ka = max(0, keepCounts[a.id] ?? 0), kb = max(0, keepCounts[b.id] ?? 0)
                if ka != kb { return ka > kb }
                let aa = max(0, ratingCounts[a.id] ?? 0), bb = max(0, ratingCounts[b.id] ?? 0)
                if aa != bb { return aa > bb }
                let ra = Self.validRating(ratings[a.id]) ?? 0, rb = Self.validRating(ratings[b.id]) ?? 0
                if ra != rb { return ra > rb }
            case .rating:
                // Missing/offline ratings are unrated, never fabricated as zero-star votes.
                let aa = Self.validRating(ratings[a.id])
                let bb = Self.validRating(ratings[b.id])
                if aa != bb { return (aa ?? 0) > (bb ?? 0) }
            case .name: break
            case .resolution:
                let aa = a.variants.map { Double($0.pixelWidth) * Double($0.pixelHeight) }.max() ?? 0
                let bb = b.variants.map { Double($0.pixelWidth) * Double($0.pixelHeight) }.max() ?? 0
                if aa != bb { return aa > bb }
            }
            let comparison = a.title.localizedStandardCompare(b.title)
            return comparison == .orderedSame ? a.id.uuidString < b.id.uuidString : comparison == .orderedAscending
        }
    }

    private static func validRating(_ value: Double?) -> Double? {
        value.flatMap { $0.isFinite && (1...5).contains($0) ? $0 : nil }
    }
}
