import XCTest
@testable import Aether

/// 0.62: one clock, Maximum quality by default, selection, chips, sorting, Scenes and the timeline.
final class Release062Tests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "Release062Tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Quality

    func testBalancedMovesToMaximumOnceAndChosenModesStay() {
        let defaults = freshDefaults()
        XCTAssertEqual(WallpaperEngine.migratedPerformanceMode(stored: .balanced, defaults: defaults), .maximum)
        XCTAssertEqual(WallpaperEngine.migratedPerformanceMode(stored: .balanced, defaults: defaults), .balanced,
                       "after the one-time move, Balanced chosen later is kept")
        let other = freshDefaults()
        XCTAssertEqual(WallpaperEngine.migratedPerformanceMode(stored: .efficient, defaults: other), .efficient)
    }

    // MARK: One clock

    func testArtistClockChoiceIsSavedPerScene() {
        let defaults = freshDefaults()
        let scene = UUID()
        XCTAssertTrue(ArtistClockStore.load(from: defaults).isEmpty)
        ArtistClockStore.setUsesArtistClock(false, for: scene, in: defaults)
        XCTAssertEqual(ArtistClockStore.load(from: defaults), [scene])
        ArtistClockStore.setUsesArtistClock(true, for: scene, in: defaults)
        XCTAssertTrue(ArtistClockStore.load(from: defaults).isEmpty)
    }

    // MARK: Selecting several

    func testShiftClickSelectsTheRangeAndPlainClickToggles() {
        let ids = (0..<5).map { _ in UUID() }
        var picked = WallpaperLibrary.selection(after: ids[1], in: [], order: ids, anchor: nil)
        XCTAssertEqual(picked, [ids[1]])
        picked = WallpaperLibrary.selection(after: ids[3], in: picked, order: ids, anchor: ids[1])
        XCTAssertEqual(picked, Set(ids[1...3]))
        picked = WallpaperLibrary.selection(after: ids[0], in: picked, order: ids, anchor: ids[3])
        XCTAssertEqual(picked, Set(ids[0...3]), "a range backwards works too")
        picked = WallpaperLibrary.selection(after: ids[2], in: picked, order: ids, anchor: nil)
        XCTAssertFalse(picked.contains(ids[2]), "a plain click on a selected card deselects it")
    }

    // MARK: Chip row

    func testChipRowKnowsWhichSidesHaveMore() {
        XCTAssertTrue(ChipScroller.edges(offset: 0, visibleWidth: 300, contentWidth: 300) == (false, false))
        XCTAssertTrue(ChipScroller.edges(offset: 0, visibleWidth: 300, contentWidth: 900) == (false, true))
        XCTAssertTrue(ChipScroller.edges(offset: 600, visibleWidth: 300, contentWidth: 900) == (true, false))
        XCTAssertTrue(ChipScroller.edges(offset: 200, visibleWidth: 300, contentWidth: 900) == (true, true))
        XCTAssertEqual(ChipScroller.clamped(-50, visibleWidth: 300, contentWidth: 900), 0)
        XCTAssertEqual(ChipScroller.clamped(5_000, visibleWidth: 300, contentWidth: 900), 600)
    }

    // MARK: Sorting

    func testPopularSortsByNumberOfRatingsThenStars() {
        let a = Wallpaper.samples[0], b = Wallpaper.samples[1], c = Wallpaper.samples[2]
        let sorted = LibrarySort.popular.sorted([a, b, c], ratings: [a.id: 5, b.id: 3, c.id: 4],
                                                ratingCounts: [a.id: 2, b.id: 10, c.id: 2])
        XCTAssertEqual(sorted.map(\.id), [b.id, a.id, c.id])
        XCTAssertEqual(LibrarySort(rawValue: "Rating"), .rating, "saved sort choices from earlier versions still load")
        XCTAssertEqual(LibrarySort.rating.title, String(localized: "Top Rated"))
    }

    // MARK: Scenes collection

    func testCatalogWallpapersWithYourEffectsAreNotScenes() {
        let palette = WallpaperPalette(primary: "000000", secondary: "111111", accent: "FFFFFF")
        let asset = RemoteWallpaperAsset(url: URL(string: "https://example.com/a.jpg")!,
            thumbnailURL: URL(string: "https://example.com/t.jpg")!, sha256: String(repeating: "a", count: 64), byteCount: 1)
        var catalog = Wallpaper(title: "Still", collection: "C", category: .abstract, kind: .staticImage,
                                palette: palette, variants: [], remoteAsset: asset)
        catalog.sceneLayers = [SceneLayer(kind: .snow)]
        XCTAssertFalse(catalog.isScene)
        var mine = Wallpaper(title: "Mine", collection: "My Wallpapers", category: .unspecified, kind: .staticImage,
                             sourceURL: URL(fileURLWithPath: "/tmp/mine.png"), palette: palette, variants: [])
        XCTAssertFalse(mine.isScene)
        mine.sceneLayers = [SceneLayer(kind: .snow)]
        XCTAssertTrue(mine.isScene, "your own Studio work with effects is a Scene")
        var imported = catalog
        imported.remoteAsset = nil
        imported.collection = "Scenes"
        imported.sceneLayers = nil
        XCTAssertTrue(imported.isScene, "an imported .aetherscene file is a Scene")
    }

    // MARK: Timeline

    func testTimelineCoversTheWholeDayInOrder() {
        var profile = DayNightProfile()
        profile.dayMinute = 7 * 60
        profile.nightMinute = 19 * 60
        XCTAssertEqual(profile.segments.map(\.phase), [.night, .day, .night])
        XCTAssertEqual(profile.segments.map(\.length).reduce(0, +), 1440)
        XCTAssertEqual(profile.segments[1].start, 420)

        profile.dawnWallpaperID = UUID()
        profile.dawnMinute = 6 * 60
        XCTAssertEqual(profile.segments.map(\.phase), [.night, .dawn, .day, .night])
        XCTAssertEqual(profile.segments.map(\.length).reduce(0, +), 1440)
        XCTAssertEqual(profile.handles.map(\.phase), [.day, .night, .dawn])

        profile.dayMinute = 0
        XCTAssertEqual(profile.segments.first?.phase, .day, "a phase starting at midnight has no wrap-around piece")
    }

    func testDraggingSnapsToQuarterHoursInsideTheDay() {
        XCTAssertEqual(DayNightProfile.snappedMinute(x: 0, width: 480), 0)
        XCTAssertEqual(DayNightProfile.snappedMinute(x: 240, width: 480), 720)
        XCTAssertEqual(DayNightProfile.snappedMinute(x: 481, width: 480), 1425, "never past 23:45")
        XCTAssertEqual(DayNightProfile.snappedMinute(x: 100, width: 0), 0)
        var profile = DayNightProfile()
        profile.setStart(.night, minute: 5_000)
        XCTAssertEqual(profile.nightMinute, 1439)
        profile.setStart(.dusk, minute: 1_080)
        XCTAssertEqual(profile.duskMinute, 1_080)
    }

    // MARK: Settings

    func testSettingsSectionsAreInTheRoadmapOrder() {
        XCTAssertEqual(SettingsSection.allCases, [.general, .playback, .screenSaver, .displays, .shortcuts, .backup, .storage, .about])
    }
}
