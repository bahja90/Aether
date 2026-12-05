import XCTest
@testable import Aether

/// 0.64.8: fixes from the full walkthrough of 0.64.7 — whole-word moods and seasons, American
/// spelling, translated labels and the names of effects.
final class Release0648Tests: XCTestCase {
    private func wallpaper(_ title: String, tags: [String] = [], palette: (String, String, String) = ("808080", "707070", "909090")) -> Wallpaper {
        var item = Wallpaper(title: title, collection: "C", category: .abstract, kind: .staticImage,
                             palette: WallpaperPalette(primary: palette.0, secondary: palette.1, accent: palette.2),
                             variants: [WallpaperVariant(pixelWidth: 3840, pixelHeight: 2160, label: "")])
        item.tags = tags
        return item
    }

    // MARK: Seasons and moods match whole words

    func testWinterNoLongerMatchesWordsThatOnlyContainIce() {
        XCTAssertFalse(CuratedCollections.matches(wallpaper("Vice City Nights"), season: .winter), "\"Vice\" is not ice")
        XCTAssertFalse(CuratedCollections.matches(wallpaper("Police Chase"), season: .winter))
        XCTAssertTrue(CuratedCollections.matches(wallpaper("Frozen Peaks"), season: .winter))
        XCTAssertTrue(CuratedCollections.matches(wallpaper("Icy Harbour"), season: .winter))
        XCTAssertTrue(CuratedCollections.matches(wallpaper("Lanterns", tags: ["Flowers"]), season: .spring), "plurals count")
        XCTAssertFalse(CuratedCollections.matches(wallpaper("Hidden Waterfall"), season: .autumn), "\"fall\" is not autumn")
        XCTAssertTrue(CuratedCollections.matches(wallpaper("Maple Leaf Road"), season: .autumn))
    }

    func testFightsAreNeverCalm() {
        let muted = ("8A8580", "7D7873", "96918C")
        XCTAssertTrue(WallpaperMood.moods(of: wallpaper("Misty Lake", palette: muted)).contains(.calm))
        XCTAssertFalse(WallpaperMood.moods(of: wallpaper("Warlord Duel", palette: muted)).contains(.calm))
        XCTAssertFalse(WallpaperMood.moods(of: wallpaper("Rooftop", tags: ["Battle"], palette: muted)).contains(.calm))
        XCTAssertFalse(WallpaperMood.moods(of: wallpaper("The Getaway", palette: muted)).contains(.calm))
    }

    func testMoodWordsNoLongerMatchInsideOtherWords() {
        let purple = ("5A2A8A", "3A1A6A", "7A3AAA")
        let red = ("801808", "702010", "902818")
        XCTAssertFalse(WallpaperMood.moods(of: wallpaper("Holiday Spirit", palette: purple)).contains(.bright), "\"Holiday\" is not day")
        XCTAssertFalse(WallpaperMood.moods(of: wallpaper("Searchlight", palette: red)).contains(.cool), "\"Searchlight\" is not sea")
        XCTAssertTrue(WallpaperMood.moods(of: wallpaper("Rainy Street", palette: purple)).contains(.moody))
    }

    func testDiscoveryWordsFoldCaseAndAccents() {
        let words = DiscoveryWords.words(in: ["Café Night—Neon", "SNOW-capped"])
        XCTAssertEqual(words, ["cafe", "night", "neon", "snow", "capped"])
        XCTAssertTrue(DiscoveryWords.matches(["storm"], in: ["storms"]))
        XCTAssertTrue(DiscoveryWords.matches(["beach"], in: ["beaches"]))
        XCTAssertFalse(DiscoveryWords.matches(["ice"], in: ["vice"]))
    }

    // MARK: Names and spelling

    func testEffectNamesUseAmericanSpellingButKeepSavedValues() {
        XCTAssertEqual(SceneLayerKind.pulse.title, "Color Pulse")
        XCTAssertEqual(SceneLayerKind.visualiser.title, "Sound Visualizer")
        XCTAssertEqual(SceneLayerKind.pulse.rawValue, "Colour Pulse", "saved settings keep decoding")
        XCTAssertEqual(SceneLayerKind(rawValue: "Sound Visualiser"), .visualiser)
        XCTAssertEqual(SceneLayerKind.fog.title, SceneLayerKind.fog.rawValue)
    }

    private func strings(_ language: String) throws -> [String: String] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
    }

    func testEnglishKeysUseAmericanSpellingAndTypographicApostrophes() throws {
        let keys = try strings("de").keys
        let british = keys.filter { $0.range(of: #"[Cc]olour|[Ff]avourite|anonymised|Visualiser"#, options: .regularExpression) != nil }
        XCTAssertEqual(british, [], "UI text is American English")
        XCTAssertTrue(keys.contains("Do not include passwords or personal information. Reports are visible only to Aether’s administrator."))
    }

    func testNewLabelsAreTranslatedInEveryLanguage() throws {
        let new = ["Open Aether Window", "Show Welcome Again", "Your display", "Filters (%lld)", "Sort",
                   "No Community Wallpapers Yet", "Choose an Imported Wallpaper",
                   "Import an image or video, or drop files into this window.",
                   "Try another search or category, or change the color and Filters menus above."]
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let table = try strings(language)
            for key in new { XCTAssertNotNil(table[key], "\(language): \(key)") }
        }
        XCTAssertEqual(Set(try strings("de").keys), Set(try strings("ar").keys), "German and Arabic cover the same text")
    }
}
