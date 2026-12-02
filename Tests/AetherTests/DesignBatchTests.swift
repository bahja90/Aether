import XCTest
import SwiftUI
@testable import Aether

/// Batch 2/3: display map geometry, featured selection, theme rules and translations.
final class DesignBatchTests: XCTestCase {
    private func display(_ id: String, _ w: Int, _ h: Int, frame: CGRect?) -> DisplayProfile {
        DisplayProfile(id: id, name: id, pixelWidth: w, pixelHeight: h, scaleFactor: 2, isMain: id == "main", frame: frame)
    }

    func testArrangementFitsCanvasAndKeepsRelativePositions() {
        // Main 1512×982 at origin; external 2560×1440 to its right, raised by 200 points.
        let displays = [
            display("main", 3024, 1964, frame: CGRect(x: 0, y: 0, width: 1512, height: 982)),
            display("ext", 5120, 2880, frame: CGRect(x: 1512, y: 200, width: 2560, height: 1440))
        ]
        let canvas = CGSize(width: 300, height: 120)
        let tiles = DisplayArrangement.layout(displays, in: canvas, spacing: 0)
        XCTAssertEqual(tiles.map(\.id), ["main", "ext"])
        let main = tiles[0].rect, ext = tiles[1].rect
        for tile in tiles {
            XCTAssertGreaterThanOrEqual(tile.rect.minX, -0.001)
            XCTAssertGreaterThanOrEqual(tile.rect.minY, -0.001)
            XCTAssertLessThanOrEqual(tile.rect.maxX, canvas.width + 0.001)
            XCTAssertLessThanOrEqual(tile.rect.maxY, canvas.height + 0.001)
        }
        XCTAssertLessThan(main.maxX, ext.minX + 0.001, "external stays to the right")
        // AppKit y grows upward, so the raised external display must sit higher (smaller SwiftUI y).
        XCTAssertLessThan(ext.minY, main.minY)
        XCTAssertEqual(ext.width / ext.height, 2560.0 / 1440.0, accuracy: 0.01)
        XCTAssertEqual(main.width / main.height, 1512.0 / 982.0, accuracy: 0.01)
    }

    func testArrangementHandlesUnknownFramesAndEmptyInput() {
        XCTAssertTrue(DisplayArrangement.layout([], in: CGSize(width: 100, height: 100)).isEmpty)
        XCTAssertTrue(DisplayArrangement.layout([display("a", 1920, 1080, frame: nil)], in: .zero).isEmpty)
        let tiles = DisplayArrangement.layout([
            display("a", 1920, 1080, frame: nil),
            display("portrait", 2160, 3840, frame: nil)
        ], in: CGSize(width: 400, height: 200), spacing: 0)
        XCTAssertEqual(tiles.count, 2)
        XCTAssertLessThan(tiles[0].rect.maxX, tiles[1].rect.minX + 0.001)
        XCTAssertGreaterThan(tiles[1].rect.height, tiles[1].rect.width, "portrait stays portrait")
    }

    func testDisplayProfileDecodesLegacyDataWithoutFrame() throws {
        let legacy = #"{"id":"x","name":"Old","pixelWidth":1920,"pixelHeight":1080,"scaleFactor":1,"isMain":true}"#
        let decoded = try JSONDecoder().decode(DisplayProfile.self, from: Data(legacy.utf8))
        XCTAssertNil(decoded.frame)
        let roundTrip = try JSONDecoder().decode(DisplayProfile.self,
            from: JSONEncoder().encode(display("y", 100, 50, frame: CGRect(x: 1, y: 2, width: 3, height: 4))))
        XCTAssertEqual(roundTrip.frame, CGRect(x: 1, y: 2, width: 3, height: 4))
    }

    func testFeaturedPrefersCatalogArtworkOverPersonalImports() {
        let palette = WallpaperPalette(primary: "000000", secondary: "111111", accent: "FFFFFF")
        let asset = RemoteWallpaperAsset(url: URL(string: "https://example.com/a.jpg")!,
            thumbnailURL: URL(string: "https://example.com/t.jpg")!, sha256: String(repeating: "a", count: 64), byteCount: 1)
        let personal = Wallpaper(title: "Mine", collection: "My Wallpapers", category: .unspecified, kind: .animated,
            sourceURL: URL(fileURLWithPath: "/tmp/mine.mov"), palette: palette, variants: [])
        let catalogVideo = Wallpaper(title: "Video", collection: "C", category: .abstract, kind: .animated,
            palette: palette, variants: [], remoteAsset: asset)
        let catalogStill = Wallpaper(title: "Still", collection: "C", category: .abstract, kind: .staticImage,
            palette: palette, variants: [], remoteAsset: asset)
        XCTAssertEqual(DiscoverView.featured(from: [personal, catalogVideo, catalogStill])?.title, "Still")
        XCTAssertEqual(DiscoverView.featured(from: [personal, catalogVideo])?.title, "Video")
        XCTAssertEqual(DiscoverView.featured(from: [personal])?.title, "Mine")
        XCTAssertNil(DiscoverView.featured(from: []))
    }

    func testThemeTintStaysSubtleAndRespectsAccessibility() {
        XCTAssertLessThanOrEqual(AetherTheme.tintOpacity(colorScheme: .dark, increasedContrast: false), 0.25)
        XCTAssertLessThanOrEqual(AetherTheme.tintOpacity(colorScheme: .light, increasedContrast: false), 0.25)
        XCTAssertLessThan(AetherTheme.tintOpacity(colorScheme: .dark, increasedContrast: true),
                          AetherTheme.tintOpacity(colorScheme: .dark, increasedContrast: false))
        XCTAssertEqual(AetherTheme.cardHoverScale(reduceMotion: true, hovering: true), 1)
        XCTAssertGreaterThan(AetherTheme.cardHoverScale(reduceMotion: false, hovering: true), 1)
    }

    func testTranslationsAreCompleteAndFormatSafe() throws {
        func table(_ language: String) throws -> [String: String] {
            let url = try XCTUnwrap(AppResources.url(forResource: "Localizable", withExtension: "strings",
                                                     subdirectory: "\(language).lproj"), "\(language) strings missing")
            XCTAssertTrue(url.path.contains("\(language).lproj"))
            return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], "\(language) strings unreadable")
        }
        let german = try table("de"), arabic = try table("ar")
        XCTAssertGreaterThan(german.count, 300)
        XCTAssertEqual(Set(german.keys), Set(arabic.keys))
        let specifier = try NSRegularExpression(pattern: "%(lld|@|lf|d)")
        func specs(_ s: String) -> [String] {
            specifier.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { (s as NSString).substring(with: $0.range) }.sorted()
        }
        for (key, value) in german {
            XCTAssertFalse(value.isEmpty, key)
            XCTAssertEqual(specs(key), specs(value), "de: \(key)")
            XCTAssertEqual(specs(key), specs(arabic[key] ?? ""), "ar: \(key)")
        }
        // Every sidebar category has a translation.
        for category in WallpaperCategory.browsingCategories {
            XCTAssertNotNil(german[category.browsingTitle], category.browsingTitle)
            XCTAssertNotNil(arabic[category.browsingTitle], category.browsingTitle)
        }
        for key in ["Discover", "Apply Wallpaper", "Apply to All Displays", "Restore Purchases"] {
            XCTAssertNotNil(german[key], key)
        }
    }
}
