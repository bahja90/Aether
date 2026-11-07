import Foundation

enum LibrarySort: String, CaseIterable, Identifiable {
    case newest = "Newest First", name = "Name", resolution = "Resolution"
    var id: Self { self }
    func sorted(_ wallpapers: [Wallpaper]) -> [Wallpaper] {
        wallpapers.sorted { a, b in
            switch self {
            case .newest:
                if a.importedAt != b.importedAt { return (a.importedAt ?? .distantPast) > (b.importedAt ?? .distantPast) }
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
