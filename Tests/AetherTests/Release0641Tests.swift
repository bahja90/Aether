import XCTest
@testable import Aether

/// 0.64.1 (stage 2 of 0.64): moods, size and artist filters, seasonal collections,
/// Popular by who keeps a wallpaper, and the Focus filter resuming playlists.
final class Release0641Tests: XCTestCase {
    private func wallpaper(_ title: String, primary: String, secondary: String, accent: String,
                           tags: [String] = [], size: (Int, Int) = (3840, 2160)) -> Wallpaper {
        var item = Wallpaper(title: title, collection: "C", category: .abstract, kind: .staticImage,
                             palette: WallpaperPalette(primary: primary, secondary: secondary, accent: accent),
                             variants: [WallpaperVariant(pixelWidth: size.0, pixelHeight: size.1, label: "")])
        item.tags = tags
        return item
    }

    // MARK: Filters

    func testMoodsComeFromColoursAndWords() {
        let night = wallpaper("City", primary: "101018", secondary: "15152A", accent: "202040")
        XCTAssertTrue(WallpaperMood.moods(of: night).contains(.moody))
        let pastel = wallpaper("Morning", primary: "F4EFE8", secondary: "E8E2D8", accent: "DCD6CC")
        XCTAssertTrue(WallpaperMood.moods(of: pastel).isSuperset(of: [.bright, .calm]))
        let ember = wallpaper("Coals", primary: "E0401A", secondary: "F08A20", accent: "C02810")
        XCTAssertTrue(WallpaperMood.moods(of: ember).contains(.warm))
        XCTAssertFalse(WallpaperMood.moods(of: ember).contains(.cool))
        let tagged = wallpaper("Streets", primary: "808080", secondary: "808080", accent: "808080", tags: ["Neon"])
        XCTAssertTrue(WallpaperMood.moods(of: tagged).contains(.vivid), "tags count too")
    }

    func testSizeAndShapeFilters() {
        let fourK = wallpaper("A", primary: "000000", secondary: "000000", accent: "000000")
        let fiveK = wallpaper("B", primary: "000000", secondary: "000000", accent: "000000", size: (5120, 2880))
        let wide = wallpaper("C", primary: "000000", secondary: "000000", accent: "000000", size: (5120, 1440))
        let tall = wallpaper("D", primary: "000000", secondary: "000000", accent: "000000", size: (2160, 3840))
        XCTAssertTrue(ResolutionFilter.fourK.matches(fourK))
        XCTAssertFalse(ResolutionFilter.fiveK.matches(fourK))
        XCTAssertTrue(ResolutionFilter.fiveK.matches(fiveK))
        XCTAssertTrue(ResolutionFilter.ultrawide.matches(wide))
        XCTAssertFalse(ResolutionFilter.ultrawide.matches(fiveK))
        XCTAssertTrue(ResolutionFilter.portrait.matches(tall))
        XCTAssertTrue(ResolutionFilter.fourK.matches(tall), "4K counts the long side")
    }

    // MARK: Collections

    func testSeasonFollowsTheMonthAndHemisphere() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let december = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 5)))
        let july = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 7, day: 1)))
        XCTAssertEqual(CuratedCollections.season(on: december, region: "DE", calendar: calendar), .winter)
        XCTAssertEqual(CuratedCollections.season(on: december, region: "AU", calendar: calendar), .summer)
        XCTAssertEqual(CuratedCollections.season(on: july, region: nil, calendar: calendar), .summer)
        XCTAssertEqual(CuratedCollections.season(on: july, region: "nz", calendar: calendar), .winter)
        let snow = wallpaper("Quiet Peaks", primary: "FFFFFF", secondary: "DDDDDD", accent: "AAAAAA", tags: ["Snow"])
        XCTAssertTrue(CuratedCollections.matches(snow, season: .winter))
        XCTAssertFalse(CuratedCollections.matches(snow, season: .summer))
    }

    func testNewThisWeekKeepsOnlyTheLastSevenDays() {
        let now = Date()
        let fresh = wallpaper("Fresh", primary: "000000", secondary: "000000", accent: "000000")
        let old = wallpaper("Old", primary: "000000", secondary: "000000", accent: "000000")
        let seen = [fresh.id.uuidString: now.addingTimeInterval(-2 * 86400), old.id.uuidString: now.addingTimeInterval(-9 * 86400)]
        XCTAssertEqual(CuratedCollections.newThisWeek([fresh, old], firstSeen: seen, now: now).map(\.id), [fresh.id])
    }

    // MARK: Popular by keeps

    func testPopularPutsWhatPeopleKeepFirst() {
        let a = wallpaper("A", primary: "000000", secondary: "000000", accent: "000000")
        let b = wallpaper("B", primary: "000000", secondary: "000000", accent: "000000")
        let ratingCounts = [a.id: 10, b.id: 1]
        XCTAssertEqual(LibrarySort.popular.sorted([b, a], ratingCounts: ratingCounts).map(\.title), ["A", "B"],
                       "without keeps, Popular is unchanged")
        XCTAssertEqual(LibrarySort.popular.sorted([a, b], ratingCounts: ratingCounts, keepCounts: [b.id: 3]).map(\.title), ["B", "A"])
    }

    @MainActor
    func testAWallpaperCountsAsKeptAfterADayOnScreenOnce() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "KeepTallyTests-\(UUID().uuidString)"))
        let id = UUID()
        XCTAssertEqual(KeepTally.add(12 * 3600, to: [id], defaults: defaults), [])
        XCTAssertEqual(KeepTally.add(12 * 3600, to: [id], defaults: defaults), [id], "24 hours in total, not in one go")
        XCTAssertEqual(KeepTally.seconds(for: id, defaults: defaults), KeepTally.keptAfter)
        XCTAssertEqual(KeepTally.add(60, to: [id], defaults: defaults), [id], "stays ready until it is reported")
        KeepTally.markReported(id, defaults: defaults)
        XCTAssertEqual(KeepTally.seconds(for: id, defaults: defaults), 0, "reported entries are cleared")
        XCTAssertEqual(KeepTally.add(48 * 3600, to: [id], defaults: defaults), [], "reported once, never again")
        KeepTally.forget(defaults: defaults)
        XCTAssertNil(defaults.object(forKey: KeepTally.reportedKey))
        XCTAssertNil(defaults.object(forKey: KeepTally.tallyKey))
    }
}
