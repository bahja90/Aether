import Foundation
import SwiftUI

enum WallpaperKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case staticImage = "Static"
    case animated = "Animated"
    var id: Self { self }
}

enum WallpaperCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case nature = "Nature"
    case space = "Space"
    case abstract = "Abstract"
    case minimal = "Minimal"
    case gaming = "Gaming"
    case anime = "Anime"
    case other = "Other"

    var id: Self { self }
    var symbol: String {
        switch self {
        case .nature: "leaf"
        case .space: "sparkles"
        case .abstract: "square.3.layers.3d"
        case .minimal: "square"
        case .gaming: "gamecontroller"
        case .anime: "face.smiling"
        case .other: "rectangle.stack"
        }
    }
}

enum WallpaperScalingMode: String, Codable, CaseIterable, Identifiable {
    case fill = "Fill"
    case fit = "Fit"
    var id: Self { self }
}

struct WallpaperPalette: Codable, Hashable, Sendable {
    var primary: String
    var secondary: String
    var accent: String
    var colors: [Color] { [Color(hex: primary), Color(hex: secondary), Color(hex: accent)] }
}

struct WallpaperVariant: Codable, Hashable, Identifiable {
    var id = UUID()
    var pixelWidth: Int
    var pixelHeight: Int
    var label: String

    var aspectRatio: Double {
        guard pixelHeight > 0 else { return 16.0 / 9.0 }
        return Double(pixelWidth) / Double(pixelHeight)
    }
}

struct Wallpaper: Identifiable, Hashable, Codable {
    let id: UUID
    var title: String
    var collection: String
    var category: WallpaperCategory
    var kind: WallpaperKind
    var sourceURL: URL?
    var previewResource: String?
    var sceneEffect: SceneEffect?
    var sceneLayers: [SceneLayer]?
    var cropPosition: CropPosition?
    var palette: WallpaperPalette
    var variants: [WallpaperVariant]
    var isFavorite = false
    var playbackRate: Float = 1
    var loopStart: Double?
    var loopEnd: Double?
    var importedAt: Date?

    var colors: [Color] { palette.colors }
    var playableURL: URL? {
        if let sourceURL { return sourceURL }
        guard let previewResource else { return nil }
        let resource = previewResource as NSString
        return AppResources.url(
            forResource: (resource.lastPathComponent as NSString).deletingPathExtension,
            withExtension: resource.pathExtension,
            subdirectory: resource.deletingLastPathComponent
        )
    }
    var effectiveSceneLayers: [SceneLayer] {
        if let sceneLayers { return Array(sceneLayers.prefix(SceneLayer.limit)) }
        switch sceneEffect ?? .none {
        case .none: return []
        case .fog: return [SceneLayer(id: id, kind: .fog, intensity: 1)]
        case .embers: return [SceneLayer(id: id, kind: .embers, intensity: 1)]
        }
    }
    var usesScene: Bool { kind == .staticImage && effectiveSceneLayers.contains(where: \.isEnabled) }
    var resolution: String {
        variants.max(by: { $0.pixelWidth < $1.pixelWidth })?.label ?? "Local"
    }

    init(
        id: UUID = UUID(), title: String, collection: String,
        category: WallpaperCategory, kind: WallpaperKind,
        sourceURL: URL? = nil, previewResource: String? = nil,
        palette: WallpaperPalette,
        variants: [WallpaperVariant], isFavorite: Bool = false,
        playbackRate: Float = 1, loopStart: Double? = nil,
        loopEnd: Double? = nil, importedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.collection = collection
        self.category = category
        self.kind = kind
        self.sourceURL = sourceURL
        self.previewResource = previewResource
        self.palette = palette
        self.variants = variants
        self.isFavorite = isFavorite
        self.playbackRate = playbackRate
        self.loopStart = loopStart
        self.loopEnd = loopEnd
        self.importedAt = importedAt
    }

    func bestVariant(for display: DisplayProfile) -> WallpaperVariant? {
        let valid = variants.filter { $0.pixelWidth > 0 && $0.pixelHeight > 0 }
        let matching = valid.filter { ($0.pixelHeight > $0.pixelWidth) == display.isPortrait }
        return (matching.isEmpty ? valid : matching).min {
            variantScore($0, display: display) < variantScore($1, display: display)
        }
    }

    private func variantScore(_ variant: WallpaperVariant, display: DisplayProfile) -> Double {
        let ratioPenalty = abs(variant.aspectRatio - display.aspectRatio) * 10_000
        let missing = max(0, display.pixelWidth - variant.pixelWidth) + max(0, display.pixelHeight - variant.pixelHeight)
        let excess = max(0, variant.pixelWidth - display.pixelWidth) + max(0, variant.pixelHeight - display.pixelHeight)
        return ratioPenalty + Double(missing * 20 + excess)
    }
}

struct CatalogManifest: Codable {
    var version: Int
    var wallpapers: [Wallpaper]
}

extension Wallpaper {
    private static func sampleID(_ suffix: UInt8) -> UUID {
        UUID(uuid: (0x01, 0xA0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
                    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, suffix))
    }

    private static let mac6K = WallpaperVariant(pixelWidth: 6016, pixelHeight: 3384, label: "6K")
    private static let mac5K = WallpaperVariant(pixelWidth: 5120, pixelHeight: 2880, label: "5K")
    private static let external4K = WallpaperVariant(pixelWidth: 3840, pixelHeight: 2160, label: "4K")
    private static let ultrawide = WallpaperVariant(pixelWidth: 5120, pixelHeight: 2160, label: "5K Ultrawide")

    static let samples: [Wallpaper] = [
        Wallpaper(id: sampleID(1), title: "Velvet Horizon", collection: "Afterglow", category: .abstract, kind: .animated, palette: .init(primary: "5B2AA8", secondary: "C0448F", accent: "F28A55"), variants: [mac5K, external4K]),
        Wallpaper(id: sampleID(2), title: "Alpine Silence", collection: "Still Earth", category: .nature, kind: .staticImage, palette: .init(primary: "152A32", secondary: "318B83", accent: "DDEBE8"), variants: [mac6K, mac5K, external4K]),
        Wallpaper(id: sampleID(3), title: "Neon Current", collection: "Electric Dreams", category: .gaming, kind: .animated, palette: .init(primary: "071023", secondary: "155ED8", accent: "F23AAE"), variants: [mac5K, external4K, ultrawide]),
        Wallpaper(id: sampleID(4), title: "Dune Light", collection: "Solitude", category: .minimal, kind: .staticImage, palette: .init(primary: "4A2818", secondary: "BA6836", accent: "F4BE73"), variants: [mac6K, external4K]),
        Wallpaper(id: sampleID(5), title: "Cloud Temple", collection: "Elsewhere", category: .space, kind: .animated, palette: .init(primary: "272B65", secondary: "5E9FC7", accent: "E9E7DD"), variants: [mac5K, external4K, ultrawide]),
        Wallpaper(id: sampleID(6), title: "Midnight Bloom", collection: "Botanica", category: .nature, kind: .animated, palette: .init(primary: "090B21", secondary: "5927A3", accent: "EE4E9D"), variants: [mac5K, external4K])
    ]
}

extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
