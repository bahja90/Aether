import Foundation
import SwiftUI

enum WallpaperKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case staticImage = "Static"
    case animated = "Animated"
    var id: Self { self }
}

enum WallpaperCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case abstract = "Abstract"
    case animal = "Animal"
    case anime = "Anime"
    case cartoon = "Cartoon"
    case cgi = "CGI"
    case cyberpunk = "Cyberpunk"
    case fantasy = "Fantasy"
    case game = "Game"
    case girls = "Girls"
    case guys = "Guys"
    case landscape = "Landscape"
    case medieval = "Medieval"
    case memes = "Memes"
    case mmd = "MMD"
    case music = "Music"
    case nature = "Nature"
    case pixelArt = "Pixel art"
    case relaxing = "Relaxing"
    case retro = "Retro"
    case sciFi = "Sci-Fi"
    case sports = "Sports"
    case technology = "Technology"
    case television = "Television"
    case vehicle = "Vehicle"
    case unspecified = "Unspecified"

    /// Fewer browsing destinations without discarding the original publisher/import classification.
    static let browsingCategories: [Self] = [
        .abstract, .animal, .anime, .girls, .fantasy, .game, .memes,
        .television, .music, .nature, .sciFi, .sports, .vehicle, .unspecified
    ]

    var browsingCategory: Self {
        switch self {
        case .abstract, .cgi, .pixelArt, .retro: .abstract
        case .anime, .cartoon: .anime
        case .girls, .guys, .mmd: .girls
        case .fantasy, .medieval: .fantasy
        case .nature, .landscape, .relaxing: .nature
        case .sciFi, .cyberpunk, .technology: .sciFi
        default: self
        }
    }

    var browsingTitle: String {
        switch browsingCategory {
        case .abstract: "Art & Design"
        case .animal: "Animals"
        case .anime: "Anime & Animation"
        case .girls: "Characters"
        case .game: "Gaming"
        case .memes: "Humor"
        case .television: "Movies & TV"
        case .sciFi: "Sci-Fi & Technology"
        case .vehicle: "Vehicles"
        default: browsingCategory.rawValue
        }
    }

    func includes(_ category: Self) -> Bool { browsingCategory == category.browsingCategory }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        switch value {
        case "Gaming": self = .game
        case "Other": self = .unspecified
        case "Space": self = .sciFi
        case "Minimal": self = .abstract
        default: self = Self(rawValue: value) ?? .unspecified
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    var searchTerms: [String] {
        let aliases: [String] = switch self {
        case .game: [rawValue, "Gaming"]
        case .unspecified: [rawValue, "Other"]
        case .sciFi: [rawValue, "Space"]
        case .abstract: [rawValue, "Minimal"]
        default: [rawValue]
        }
        return aliases + [browsingTitle]
    }

    var id: Self { self }
    var symbol: String {
        switch self {
        case .nature: "leaf"
        case .abstract: "square.3.layers.3d"
        case .animal: "pawprint"
        case .anime: "face.smiling"
        case .cartoon: "pencil.tip"
        case .cgi: "cube"
        case .cyberpunk: "bolt"
        case .fantasy: "wand.and.stars"
        case .game: "gamecontroller"
        case .girls, .guys: "person.crop.square"
        case .landscape: "mountain.2"
        case .medieval: "shield"
        case .memes: "bubble.left.and.bubble.right"
        case .mmd: "figure.dance"
        case .music: "music.note"
        case .pixelArt: "square.grid.3x3"
        case .relaxing: "water.waves"
        case .retro: "arcade.stick"
        case .sciFi: "sparkles"
        case .sports: "sportscourt"
        case .technology: "cpu"
        case .television: "tv"
        case .vehicle: "car"
        case .unspecified: "rectangle.stack"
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

enum WallpaperOrigin: String, Codable {
    case personal
    case catalog
    case downloadedPack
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
    var contentOrigin: WallpaperOrigin?
    var remoteAsset: RemoteWallpaperAsset?
    // Optional storage keeps older catalogs and personal libraries decodable.
    var tags: [String]?
    var author: String?
    /// Artist's website (https), published with community wallpapers.
    var authorURL: URL? = nil
    /// The author's clock design for this wallpaper (from a scene package). Settings only, never code.
    var clockDesign: ClockSettings? = nil
    /// Effects and clock published with a catalog scene (catalog key `scene`, which older app
    /// versions ignore). Unknown effects from newer catalogs are skipped, never fatal.
    var scene: CatalogScene? = nil
    /// The point the artist marked as the subject (0…1 from the top-left). Fill keeps it in
    /// view on portrait and ultrawide displays when there is no crop of your own. Optional
    /// catalog key `focusPoint`; older catalogs and libraries leave it empty.
    var focusPoint: CropPosition? = nil
    /// Set on unofficial fan art of a game, film or show (catalog key `fanArt`, ignored by older
    /// versions). The app says so openly wherever the wallpaper is described (0.65.2, App Review).
    var fanArt: FanArtNotice? = nil
    /// True while the file at `sourceURL` is the public copy with the watermark inside the picture
    /// (0.66). Known from the file's checksum, set when Aether opens the file, and never read from
    /// a catalog, backup or Library.json (see `CodingKeys`).
    var hasBurnedInMark = false
    /// The colours this person chose for the wallpaper (0.67); nil shows the picture as it is.
    var colorLook: ColorLook? = nil
    /// The look to draw with, or nil when nothing changes.
    var activeLook: ColorLook? { colorLook.flatMap { $0.isNeutral ? nil : $0.normalized } }
    /// The artist's clock: from an imported scene, or from the catalog.
    var authorClock: ClockSettings? { clockDesign ?? scene?.clock }
    /// A wallpaper with built-in effects or their own clock design.
    /// A Scene made by an artist or in Studio: catalog Scenes, imported .aetherscene files and your own
    /// imports with effects or a clock design. Catalog wallpapers you only added effects to are not
    /// Scenes (0.62: they used to fill the Scenes collection).
    var isScene: Bool {
        if scene != nil || collection == "Scenes" { return true }
        guard remoteAsset == nil else { return false }
        return effectiveSceneLayers.contains(where: \.isEnabled) || clockDesign != nil
    }
    /// Published through the artist submission flow (aetherart.app/submit).
    var isCommunity: Bool { remoteAsset != nil && collection == "Community" }

    /// The checksum of the downloaded file: a catalog entry can have two versions of it (0.66).
    var downloadedFileHash: String? {
        guard sourceURL != nil, let asset = remoteAsset else { return nil }
        return hasBurnedInMark ? asset.sha256 : (asset.clean?.sha256 ?? asset.sha256)
    }

    /// Whether the downloaded file is the wrong version for this person: supporters get the clean
    /// file, everyone else the copy with the watermark in it.
    func needsOtherCopy(isSupporter: Bool) -> Bool {
        sourceURL != nil && remoteAsset?.clean != nil && hasBurnedInMark == isSupporter
    }

    static func normalizedTags(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return Array(values.compactMap { value -> String? in
            let clean = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            guard !clean.isEmpty, seen.insert(clean.lowercased()).inserted else { return nil }
            return clean
        }.prefix(5))
    }
    var displayTags: [String] { Self.normalizedTags(tags ?? []) }
    var displayAuthor: String {
        let clean = author?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Your own imports say "Local"; an imported scene keeps its artist's credit.
        guard requiresWatermark else { return collection == "Scenes" && !clean.isEmpty ? String(clean.prefix(100)) : "Local" }
        return clean.isEmpty ? "Aether" : String(clean.prefix(100))
    }
    /// The artist to credit, or nil for your own imports, which used to read "By Local" (#45).
    var creditedAuthor: String? {
        let author = displayAuthor
        return !requiresWatermark && author == "Local" ? nil : author
    }
    static func safePlaybackRate(_ rate: Float) -> Float {
        rate.isFinite ? min(max(rate, 0.5), 2) : 1
    }
    var effectivePlaybackRate: Float { Self.safePlaybackRate(playbackRate) }

    var canEditMetadata: Bool {
        sourceURL != nil && remoteAsset == nil && !requiresWatermark
    }

    var requiresWatermark: Bool {
        let origin = remoteAsset != nil ? WallpaperOrigin.catalog : (contentOrigin ?? (sourceURL == nil ? .catalog : .personal))
        return origin != .personal
    }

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
        if let sceneLayers { return SceneLayer.normalized(sceneLayers) }
        if let layers = scene?.layers, !layers.isEmpty { return SceneLayer.normalized(layers) }
        switch sceneEffect ?? .none {
        case .none: return []
        case .fog: return [SceneLayer(id: id, kind: .fog, intensity: 1)]
        case .embers: return [SceneLayer(id: id, kind: .embers, intensity: 1)]
        }
    }
    /// An effect of this wallpaper moves with sound (0.67).
    var movesWithSound: Bool { effectiveSceneLayers.contains { $0.isEnabled && ($0.reactsToAudio || $0.kind == .visualiser) } }
    var usesScene: Bool { kind == .staticImage && effectiveSceneLayers.contains(where: \.isEnabled) }
    var resolution: String {
        variants.max(by: { $0.pixelWidth < $1.pixelWidth })?.label ?? "Local"
    }

    /// Everything that is saved and published. `hasBurnedInMark` is left out on purpose: a file
    /// must never be able to say that a picture already carries its watermark. A new stored
    /// property needs a line here (`Release066Tests` compares the two).
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, title, collection, category, kind, sourceURL, previewResource, sceneEffect, sceneLayers,
             cropPosition, palette, variants, isFavorite, playbackRate, loopStart, loopEnd, importedAt,
             contentOrigin, remoteAsset, tags, author, authorURL, clockDesign, scene, focusPoint, fanArt, colorLook
    }

    init(
        id: UUID = UUID(), title: String, collection: String,
        category: WallpaperCategory, kind: WallpaperKind,
        sourceURL: URL? = nil, previewResource: String? = nil,
        palette: WallpaperPalette,
        variants: [WallpaperVariant], isFavorite: Bool = false,
        playbackRate: Float = 1, loopStart: Double? = nil,
        loopEnd: Double? = nil, importedAt: Date? = nil,
        contentOrigin: WallpaperOrigin? = nil, remoteAsset: RemoteWallpaperAsset? = nil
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
        self.contentOrigin = contentOrigin
        self.remoteAsset = remoteAsset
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

/// Where a fan-art wallpaper comes from: the original work and who owns it.
struct FanArtNotice: Codable, Hashable, Sendable {
    var work: String
    var owner: String

    /// The sentence shown in Details, e.g. "Unofficial fan art of Elden Ring. Not made, approved or
    /// endorsed by FromSoftware and Bandai Namco."
    var statement: String {
        String(localized: "Unofficial fan art of \(work). Not made, approved or endorsed by \(owner).")
    }
}

/// Scene settings carried by a catalog entry.
struct CatalogScene: Codable, Hashable, Sendable {
    var layers: [SceneLayer] = []
    var clock: ClockSettings?

    init(layers: [SceneLayer] = [], clock: ClockSettings? = nil) {
        self.layers = layers
        self.clock = clock
    }

    private struct Skip: Decodable { init(from decoder: Decoder) throws {} }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var result: [SceneLayer] = []
        if var list = try? container.nestedUnkeyedContainer(forKey: .layers) {
            while !list.isAtEnd {
                if let layer = try? list.decode(SceneLayer.self) {
                    result.append(layer)
                } else if (try? list.decode(Skip.self)) == nil {
                    break
                }
            }
        }
        layers = Array(result.prefix(SceneLayer.limit))
        clock = try? container.decode(ClockSettings.self, forKey: .clock)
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
        Wallpaper(id: sampleID(3), title: "Neon Current", collection: "Electric Dreams", category: .game, kind: .animated, palette: .init(primary: "071023", secondary: "155ED8", accent: "F23AAE"), variants: [mac5K, external4K, ultrawide]),
        Wallpaper(id: sampleID(4), title: "Dune Light", collection: "Solitude", category: .abstract, kind: .staticImage, palette: .init(primary: "4A2818", secondary: "BA6836", accent: "F4BE73"), variants: [mac6K, external4K]),
        Wallpaper(id: sampleID(5), title: "Cloud Temple", collection: "Elsewhere", category: .sciFi, kind: .animated, palette: .init(primary: "272B65", secondary: "5E9FC7", accent: "E9E7DD"), variants: [mac5K, external4K, ultrawide]),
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




extension WallpaperCategory {
    /// Display name in the user's language; `browsingTitle` stays the stable English key.
    var localizedBrowsingTitle: String {
        String(localized: String.LocalizationValue(browsingTitle))
    }
}


enum AetherLinks {
    static let submitArt = URL(string: "https://aetherart.app/submit.html")!
    /// Where artists see their submissions and how each wallpaper is doing (0.64.10).
    static let artistPage = URL(string: "https://aetherart.app/artist.html")!
    static let website = URL(string: "https://aetherart.app")!
    static let support = URL(string: "https://aetherart.app/support.html")!
    static let privacyPolicy = URL(string: "https://aetherart.app/privacy.html")!
    /// Release notes for every version; the fragment jumps to one version (`#v0.57`).
    static func releaseNotes(for version: String) -> URL {
        let safe = version.filter { $0.isNumber || $0 == "." }
        return URL(string: "https://aetherart.app/changelog.html" + (safe.isEmpty ? "" : "#v\(safe)"))!
    }
}
