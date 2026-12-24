import XCTest
@testable import Aether

/// 0.65.2: fan art says what it is, and the anonymous download count is stated in Settings
/// (App Review 5.6 / 2.3.1 / 5.2.1, December 2026).
final class Release0652Tests: XCTestCase {
    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func catalog(_ path: String) throws -> CatalogManifest {
        try JSONDecoder().decode(CatalogManifest.self, from: Data(contentsOf: repositoryRoot.appendingPathComponent(path)))
    }

    func testGameArtIsLabelledAsFanArtInBothCatalogs() throws {
        let owners = ["GTA VI": "Rockstar Games", "Elden Ring": "FromSoftware and Bandai Namco",
                      "Phantom Blade Zero": "S-GAME"]
        for path in ["Sources/Aether/Resources/catalog.json", "Content/catalog.json"] {
            let items = try catalog(path).wallpapers
            let fanArt = items.filter { owners[$0.collection] != nil }
            XCTAssertEqual(fanArt.count, 26, path)
            for item in fanArt {
                XCTAssertEqual(item.fanArt?.owner, owners[item.collection], "\(path): \(item.title)")
                XCTAssertFalse(item.fanArt?.work.isEmpty ?? true, item.title)
                XCTAssertEqual(item.displayTags.first, "Fan art", item.title)
            }
            // Original work carries no notice.
            XCTAssertTrue(items.filter { owners[$0.collection] == nil }.allSatisfy { $0.fanArt == nil }, path)
            // The November 2026 neutral titles are gone: the characters are named as what they are.
            let titles = Set(items.map(\.title))
            for disguised in ["Stormbound Colossus — Golden Tempest", "Obsidian Sentinel — Skyward Clash",
                              "Ancient Stormwyrm — Tempest Beyond Time", "Crimson Warlord — Falling Stars",
                              "Scarlet Duelist — Blooming Blade", "Obsidian Sentinel — Ruined Citadel"] {
                XCTAssertFalse(titles.contains(disguised), disguised)
            }
            XCTAssertTrue(titles.contains("Godfrey — Storm of the First Lord"))
        }
        let bundled = try Data(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/Resources/catalog.json"))
        let source = try Data(contentsOf: repositoryRoot.appendingPathComponent("Content/catalog.json"))
        XCTAssertEqual(bundled, source, "keep both catalog copies identical")
    }

    func testFanArtNoticeIsOptionalAndDecodes() throws {
        // A saved library wallpaper always has isFavorite and playbackRate (synthesized Codable needs them).
        let base = #"{"id":"9E102661-4420-58D3-881D-4FB2E3C78AA9","title":"T","collection":"C","category":"Game","kind":"Static","palette":{"primary":"000000","secondary":"000000","accent":"000000"},"variants":[],"isFavorite":false,"playbackRate":1"#
        let plain = try JSONDecoder().decode(Wallpaper.self, from: Data((base + "}").utf8))
        XCTAssertNil(plain.fanArt)
        let labelled = try JSONDecoder().decode(Wallpaper.self, from: Data(
            (base + #","fanArt":{"work":"Elden Ring","owner":"FromSoftware and Bandai Namco"}}"#).utf8))
        XCTAssertEqual(labelled.fanArt, FanArtNotice(work: "Elden Ring", owner: "FromSoftware and Bandai Namco"))
        XCTAssertEqual(labelled.fanArt?.statement,
                       "Unofficial fan art of Elden Ring. Not made, approved or endorsed by FromSoftware and Bandai Namco.")
        // A library saved by this version still opens.
        let reopened = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(labelled))
        XCTAssertEqual(reopened.fanArt, labelled.fanArt)
    }

    func testNoticeAndPrivacyTextAreTranslated() throws {
        let settings = try String(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/Views/SettingsView.swift"), encoding: .utf8)
        XCTAssertTrue(settings.contains("Aether tells its server which wallpaper finished downloading"),
                      "Settings states the download count (since 0.66.1 sent only with consent)")
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
            let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], language)
            XCTAssertNotNil(table["Fan art"], language)
            XCTAssertNotNil(table["Unofficial fan art of %@. Not made, approved or endorsed by %@."], language)
            XCTAssertNotNil(table.keys.first { $0.hasSuffix("so artists can see how often their work is used.") }, language)
        }
    }
}
