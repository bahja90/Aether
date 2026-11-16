import Foundation

enum LibrarySort: String, CaseIterable, Identifiable {
    case newest = "Newest First", name = "Name", resolution = "Resolution", rating = "Rating"
    var id: Self { self }
    func sorted(_ wallpapers: [Wallpaper], ratings: [UUID: Double] = [:]) -> [Wallpaper] {
        wallpapers.sorted { a, b in
            switch self {
            case .newest:
                if a.importedAt != b.importedAt { return (a.importedAt ?? .distantPast) > (b.importedAt ?? .distantPast) }
            case .rating:
                // Missing/offline ratings are unrated, never fabricated as zero-star votes.
                let aa = ratings[a.id].flatMap { $0.isFinite && (1...5).contains($0) ? $0 : nil }
                let bb = ratings[b.id].flatMap { $0.isFinite && (1...5).contains($0) ? $0 : nil }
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
}

