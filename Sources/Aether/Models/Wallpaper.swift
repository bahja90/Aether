import Foundation
import SwiftUI

enum WallpaperKind: String, Codable, CaseIterable {
    case staticImage = "Static"
    case animated = "Animated"
}

struct Wallpaper: Identifiable, Hashable {
    let id: UUID
    var title: String
    var collection: String
    var kind: WallpaperKind
    var sourceURL: URL?
    var colors: [Color]
    var resolution: String
    var isFavorite: Bool = false

    init(
        id: UUID = UUID(), title: String, collection: String,
        kind: WallpaperKind, sourceURL: URL? = nil,
        colors: [Color], resolution: String = "6K"
    ) {
        self.id = id
        self.title = title
        self.collection = collection
        self.kind = kind
        self.sourceURL = sourceURL
        self.colors = colors
        self.resolution = resolution
    }
}

extension Wallpaper {
    static let samples: [Wallpaper] = [
        Wallpaper(title: "Velvet Horizon", collection: "Afterglow", kind: .animated,
                  colors: [.indigo, .purple, .orange]),
        Wallpaper(title: "Alpine Silence", collection: "Still Earth", kind: .staticImage,
                  colors: [.black, .teal, .white]),
        Wallpaper(title: "Neon Current", collection: "Electric Dreams", kind: .animated,
                  colors: [.black, .blue, .pink]),
        Wallpaper(title: "Dune Light", collection: "Solitude", kind: .staticImage,
                  colors: [.brown, .orange, .yellow]),
        Wallpaper(title: "Cloud Temple", collection: "Elsewhere", kind: .animated,
                  colors: [.indigo, .cyan, .white]),
        Wallpaper(title: "Midnight Bloom", collection: "Botanica", kind: .animated,
                  colors: [.black, .purple, .pink])
    ]
}
