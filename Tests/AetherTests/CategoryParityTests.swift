import XCTest
@testable import Aether

final class CategoryParityTests: XCTestCase {
    func testMatchesWorkshopGenreListExactly() {
        let expected = ["Abstract", "Animal", "Anime", "Cartoon", "CGI", "Cyberpunk", "Fantasy",
            "Game", "Girls", "Guys", "Landscape", "Medieval", "Memes", "MMD", "Music", "Nature",
            "Pixel art", "Relaxing", "Retro", "Sci-Fi", "Sports", "Technology", "Television", "Vehicle", "Unspecified"]
        XCTAssertEqual(WallpaperCategory.allCases.map(\.rawValue), expected)
        XCTAssertEqual(Set(WallpaperCategory.allCases.map(\.id)).count, 25)
    }

    func testEveryCategoryPersistsAndHasNavigation() throws {
        for category in WallpaperCategory.allCases {
            let data = try JSONEncoder().encode(category)
            XCTAssertEqual(try JSONDecoder().decode(WallpaperCategory.self, from: data), category)
            XCTAssertEqual(SidebarSection.category(category).title, category.browsingTitle)
            XCTAssertFalse(category.symbol.isEmpty)
        }
    }

    func testLegacyCategoryNamesMigrateWithoutLosingWallpaper() throws {
        for (legacy, expected) in [("Gaming", WallpaperCategory.game), ("Other", .unspecified),
                                    ("Space", .sciFi), ("Minimal", .abstract)] {
            let data = try JSONEncoder().encode(Wallpaper.samples[1])
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            json["category"] = legacy
            let wallpaper = try JSONDecoder().decode(Wallpaper.self, from: JSONSerialization.data(withJSONObject: json))
            XCTAssertEqual(wallpaper.id, Wallpaper.samples[1].id)
            XCTAssertEqual(wallpaper.category, expected)
            XCTAssertTrue(expected.searchTerms.contains(legacy))
            let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(wallpaper)) as? [String: Any])
            XCTAssertEqual(saved["category"] as? String, expected.rawValue)
        }
    }

    func testUnknownCategoryDoesNotInvalidateFutureImports() throws {
        let data = try JSONEncoder().encode("A future category")
        XCTAssertEqual(try JSONDecoder().decode(WallpaperCategory.self, from: data), .unspecified)
    }

    func testCompactBrowsingGroupsCoverEveryReferenceGenreExactlyOnce() {
        let groups = WallpaperCategory.browsingCategories
        XCTAssertEqual(groups.map(\.browsingTitle), ["Art & Design", "Animals", "Anime & Animation", "Characters",
            "Fantasy", "Gaming", "Humor", "Movies & TV", "Music", "Nature", "Sci-Fi & Technology", "Sports", "Vehicles", "Unspecified"])
        XCTAssertEqual(Set(groups).count, 14)
        for category in WallpaperCategory.allCases {
            XCTAssertEqual(groups.filter { $0.includes(category) }.count, 1)
            XCTAssertEqual(category.browsingCategory.browsingCategory, category.browsingCategory)
            XCTAssertTrue(category.searchTerms.contains(category.browsingTitle))
        }
    }

    func testMergedBrowsingDoesNotDiscardOriginalStyleMetadata() throws {
        for (group, children) in [(WallpaperCategory.abstract, [.abstract, .cgi, .pixelArt, .retro]),
            (.anime, [.anime, .cartoon]), (.girls, [.girls, .guys, .mmd]),
            (.fantasy, [.fantasy, .medieval]), (.nature, [.nature, .landscape, .relaxing]),
            (.sciFi, [.sciFi, .cyberpunk, .technology])] as [(WallpaperCategory, [WallpaperCategory])] {
            for category in children {
                XCTAssertTrue(group.includes(category))
                XCTAssertEqual(try JSONDecoder().decode(WallpaperCategory.self, from: JSONEncoder().encode(category)), category)
                XCTAssertTrue(category.searchTerms.contains(category.rawValue))
            }
        }
        XCTAssertFalse(WallpaperCategory.nature.includes(.game))
        XCTAssertFalse(WallpaperCategory.anime.includes(.vehicle))
    }
}
