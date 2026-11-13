import CryptoKit
import XCTest
@testable import Aether

final class ContentProtectionTests: XCTestCase {
    func testEncryptedOriginalRequiresKeyAndRejectsTampering() throws {
        let original = Data("private original pixels".utf8)
        let key = SymmetricKey(size: .bits256)
        let sealed = try ProtectedCatalogCache.seal(original, key: key)
        XCTAssertNotEqual(sealed, original)
        XCTAssertEqual(try ProtectedCatalogCache.open(sealed, key: key), original)
        XCTAssertThrowsError(try ProtectedCatalogCache.open(sealed, key: SymmetricKey(size: .bits256)))
        var corrupt = sealed
        corrupt[corrupt.count - 1] ^= 1
        XCTAssertThrowsError(try ProtectedCatalogCache.open(corrupt, key: key))
    }

    func testTagsAndAuthorsMigrateWithoutBreakingOlderLibraries() throws {
        var item = Wallpaper.samples[0]
        item.tags = ["  night ", "NIGHT", "city", "rain", "car", "neon", "extra"]
        XCTAssertEqual(item.displayTags, ["night", "city", "rain", "car", "neon"])
        item.contentOrigin = .catalog
        XCTAssertEqual(item.displayAuthor, "Aether")
        item.author = "Partner Studio"
        XCTAssertEqual(item.displayAuthor, "Partner Studio")
        item.contentOrigin = .personal
        item.remoteAsset = nil
        XCTAssertEqual(item.displayAuthor, "Local")
        let restored = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(item))
        XCTAssertEqual(restored.displayTags, item.displayTags)
        XCTAssertEqual(restored.displayAuthor, "Local")
    }

    @MainActor
    func testTagEditsSurviveRelaunchBeforeDownloadAndAreSearchable() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = WallpaperLibrary(storageDirectory: directory)
        let wallpaper = try XCTUnwrap(library.wallpapers.first)
        library.setTags(["tag-to-find", "one", "two", "three", "four", "five"], for: wallpaper)
        let reopened = WallpaperLibrary(storageDirectory: directory)
        reopened.searchText = "tag-to-find"
        XCTAssertEqual(reopened.filtered.map(\.id), [wallpaper.id])
        XCTAssertEqual(reopened.wallpaper(id: wallpaper.id)?.displayTags.count, 5)
    }

    func testRemovedEffectAndDuplicatesAreDiscardedWithoutLosingSupportedLayers() {
        let layers = [SceneLayer(kind: .glow), SceneLayer(kind: .embers),
                      SceneLayer(kind: .embers), SceneLayer(kind: .fog)]
        XCTAssertEqual(SceneLayer.normalized(layers).map(\.kind), [.embers, .fog])
        XCTAssertEqual(SceneLayerKind.allCases, [.fog, .embers])
        XCTAssertEqual(Wallpaper.safePlaybackRate(0.25), 0.5)
        XCTAssertEqual(Wallpaper.safePlaybackRate(20), 2)
    }
}
