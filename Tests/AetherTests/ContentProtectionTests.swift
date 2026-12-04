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
    func testCatalogMetadataRejectsEditsEvenWithForgedPersonalOrigin() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = WallpaperLibrary(storageDirectory: directory)
        let wallpaper = try XCTUnwrap(library.wallpapers.first)
        var forged = wallpaper
        forged.contentOrigin = .personal
        forged.remoteAsset = nil
        forged.sourceURL = directory.appendingPathComponent("fake.png")
        library.setTags(["unauthorized"], for: forged)
        library.setCategory(.unspecified, for: forged)
        XCTAssertEqual(library.wallpaper(id: wallpaper.id)?.tags, wallpaper.tags)
        XCTAssertEqual(library.wallpaper(id: wallpaper.id)?.category, wallpaper.category)
    }

    func testOnlyLocalImportsAllowMetadataEditing() {
        var item = Wallpaper.samples[0]
        XCTAssertFalse(item.canEditMetadata)
        item.sourceURL = URL(fileURLWithPath: "/tmp/import.png")
        item.contentOrigin = .personal
        XCTAssertTrue(item.canEditMetadata)
        item.contentOrigin = .catalog
        XCTAssertFalse(item.canEditMetadata)
    }

    func testRemovedEffectAndDuplicatesAreDiscardedWithoutLosingSupportedLayers() {
        let layers = [SceneLayer(kind: .glow), SceneLayer(kind: .embers),
                      SceneLayer(kind: .embers), SceneLayer(kind: .fog)]
        XCTAssertEqual(SceneLayer.normalized(layers).map(\.kind), [.embers, .fog])
        XCTAssertEqual(SceneLayerKind.allCases, [.fog, .embers, .snow, .rain, .dust, .fireflies, .rays, .ripple, .haze, .sway, .lightning, .pulse, .bloom, .vignette, .visualiser])
        XCTAssertEqual(Wallpaper.safePlaybackRate(0.25), 0.5)
        XCTAssertEqual(Wallpaper.safePlaybackRate(20), 2)
    }
}
