import XCTest
@testable import Aether

final class PipelineTests: XCTestCase {
    private func catalog() throws -> CatalogManifest {
        let url = try XCTUnwrap(AppResources.url(forResource: "catalog", withExtension: "json"))
        return try RemoteWallpaperCatalog.decode(Data(contentsOf: url))
    }

    func testEveryPublishedWallpaperHasBoundedDistinctTags() throws {
        let manifest = try catalog()
        XCTAssertEqual(manifest.wallpapers.count, 49)
        for item in manifest.wallpapers {
            XCTAssertTrue((1...5).contains(item.displayTags.count), item.title)
            XCTAssertEqual(item.tags, item.displayTags, item.title)
            XCTAssertFalse(item.canEditMetadata)
        }
    }

    @MainActor
    func testBadRefreshPreservesDiskCacheAndVisibleLibrary() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = WallpaperLibrary(storageDirectory: folder)
        let data = try JSONEncoder().encode(catalog())
        try library.acceptCatalog(data)
        let ids = library.wallpapers.map(\.id)
        let cache = folder.appendingPathComponent("Catalog-cache.json")
        var unsupported = try catalog(); unsupported.version = 999
        var duplicate = try catalog(); duplicate.wallpapers.append(duplicate.wallpapers[0])
        for invalid in [Data("not json".utf8), Data(repeating: 32, count: 2 * 1024 * 1024 + 1),
                        try JSONEncoder().encode(unsupported), try JSONEncoder().encode(duplicate)] {
            XCTAssertThrowsError(try library.acceptCatalog(invalid))
            XCTAssertEqual(library.wallpapers.map(\.id), ids)
            XCTAssertEqual(try Data(contentsOf: cache), data)
        }
    }

    @MainActor
    func testViewedStateAndLegacyPublisherTagsSurviveOfflineRestart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = WallpaperLibrary(storageDirectory: folder)
        let first = try XCTUnwrap(library.wallpapers.first)
        XCTAssertTrue(library.isNew(first))
        library.select(first)
        let firstSeen = library.firstSeenCatalogDates
        var legacy = try catalog()
        for index in legacy.wallpapers.indices { legacy.wallpapers[index].tags = nil }
        try library.acceptCatalog(JSONEncoder().encode(legacy))
        let restored = WallpaperLibrary(storageDirectory: folder)
        XCTAssertFalse(restored.isNew(first))
        XCTAssertEqual(restored.firstSeenCatalogDates, firstSeen)
        XCTAssertEqual(restored.wallpaper(id: first.id)?.displayTags, first.displayTags)
        XCTAssertTrue(restored.wallpapers.allSatisfy { !$0.displayTags.isEmpty })
    }

    @MainActor
    func testChangedAssetDoesNotInheritOldPublisherTags() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = WallpaperLibrary(storageDirectory: folder)
        var manifest = try catalog()
        let id = manifest.wallpapers[0].id
        manifest.wallpapers[0].tags = nil
        manifest.wallpapers[0].remoteAsset?.sha256 = String(repeating: "0", count: 64)
        try library.acceptCatalog(JSONEncoder().encode(manifest))
        XCTAssertEqual(library.wallpaper(id: id)?.displayTags, [])
    }

    @MainActor
    func testLocalMetadataEditsPersistAndCatalogCannotClaimLocalID() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("personal.png")
        try Data([0]).write(to: source)
        var personal = Wallpaper.samples[0]
        personal.sourceURL = source; personal.previewResource = nil
        personal.contentOrigin = .personal; personal.remoteAsset = nil
        let state: [String: Any] = [
            "imported": try JSONSerialization.jsonObject(with: JSONEncoder().encode([personal])),
            "favoriteIDs": [], "playbackRates": [:]
        ]
        try JSONSerialization.data(withJSONObject: state).write(to: folder.appendingPathComponent("Library.json"))
        let library = WallpaperLibrary(storageDirectory: folder)
        library.setTags(["Mine", "Night"], for: personal)
        library.setCategory(.nature, for: personal)
        let restored = WallpaperLibrary(storageDirectory: folder)
        XCTAssertEqual(restored.wallpaper(id: personal.id)?.displayTags, ["Mine", "Night"])
        XCTAssertEqual(restored.wallpaper(id: personal.id)?.category, .nature)
        var manifest = try catalog()
        var collision = personal
        collision.sourceURL = nil; collision.contentOrigin = .catalog
        collision.remoteAsset = manifest.wallpapers[0].remoteAsset
        manifest.wallpapers.append(collision)
        XCTAssertThrowsError(try restored.acceptCatalog(JSONEncoder().encode(manifest)))
        XCTAssertEqual(restored.wallpaper(id: personal.id)?.displayTags, ["Mine", "Night"])
    }

    func testFavoritesRotationTracksCurrentFavoritesAndSkipsUndownloadedAssets() {
        var one = Wallpaper.samples[0]
        one.sourceURL = URL(fileURLWithPath: "/tmp/one.png"); one.isFavorite = true
        var two = Wallpaper.samples[1]
        two.sourceURL = URL(fileURLWithPath: "/tmp/two.png"); two.isFavorite = false
        var three = Wallpaper.samples[2]
        three.sourceURL = nil; three.previewResource = nil; three.isFavorite = true
        let playlist = WallpaperPlaylist(name: "Favorites", wallpaperIDs: [], usesFavorites: true)
        XCTAssertEqual(playlist.availableWallpapers(in: [one, two, three]).map(\.id), [one.id])
        one.isFavorite = false; two.isFavorite = true
        XCTAssertEqual(playlist.availableWallpapers(in: [one, two, three]).map(\.id), [two.id])
    }

    func testLegacyPlaylistDecodesAndDayNightCollectionsValidate() throws {
        let old = Data(#"{"id":"00000000-0000-0000-0000-000000000001","name":"Old","wallpaperIDs":[],"intervalMinutes":30,"shuffles":true}"#.utf8)
        let playlist = try JSONDecoder().decode(WallpaperPlaylist.self, from: old)
        XCTAssertNil(playlist.usesFavorites)
        XCTAssertNil(playlist.displayID)
        var profile = DayNightProfile()
        profile.displayID = "display-uuid"
        profile.dayPlaylistID = UUID(); profile.nightPlaylistID = UUID()
        XCTAssertTrue(profile.isValid)
        profile.nightMinute = profile.dayMinute
        XCTAssertFalse(profile.isValid)
    }
}
