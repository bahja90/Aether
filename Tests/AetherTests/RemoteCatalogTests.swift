import AppKit
import CryptoKit
import XCTest
@testable import Aether

final class RemoteCatalogTests: XCTestCase {
    private func catalog() throws -> CatalogManifest {
        let url = try XCTUnwrap(AppResources.url(forResource: "catalog", withExtension: "json"))
        return try JSONDecoder().decode(CatalogManifest.self, from: Data(contentsOf: url))
    }

    func testRejectsForeignHostsLocalFilesDuplicateIDsAndUnsafeMetadata() throws {
        let original = try catalog()
        for url in ["http://example.com/x.png", "file:///tmp/x.png", "https://localhost/x.png", "https://evil.example/x.png", "https://user:pass@pub-d4eb33962237430cb93ba7ef5996bdda.r2.dev/x.png"] {
            var bad = original; bad.wallpapers[0].remoteAsset?.url = try XCTUnwrap(URL(string: url))
            XCTAssertThrowsError(try RemoteWallpaperCatalog.validate(bad))
        }
        var bad = original; bad.wallpapers.append(bad.wallpapers[0])
        XCTAssertThrowsError(try RemoteWallpaperCatalog.validate(bad))
        bad = original; bad.wallpapers[0].remoteAsset?.byteCount = -1
        XCTAssertThrowsError(try RemoteWallpaperCatalog.validate(bad))
        bad = original; bad.wallpapers[0].remoteAsset?.sha256 = "../untrusted"
        XCTAssertThrowsError(try RemoteWallpaperCatalog.validate(bad))
        bad = original; bad.wallpapers[0].sourceURL = URL(fileURLWithPath: "/tmp/test.png")
        XCTAssertThrowsError(try RemoteWallpaperCatalog.validate(bad))
    }

    func testDownloadIntegrityChecksExactLengthAndSHA256() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = Data("Aether test asset".utf8); try bytes.write(to: file)
        var asset = try XCTUnwrap(catalog().wallpapers.first?.remoteAsset)
        asset.byteCount = Int64(bytes.count)
        asset.sha256 = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        XCTAssertTrue(try RemoteWallpaperCatalog.verify(file, asset: asset))
        asset.byteCount += 1
        XCTAssertFalse(try RemoteWallpaperCatalog.verify(file, asset: asset))
        asset.byteCount -= 1; asset.sha256 = String(repeating: "0", count: 64)
        XCTAssertFalse(try RemoteWallpaperCatalog.verify(file, asset: asset))
    }

    @MainActor
    func testMigrationPreservesPersonalImportsAndDownloadedCatalogWithoutDuplicates() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("personal.png")
        try Data([0]).write(to: source)
        var downloaded = try XCTUnwrap(catalog().wallpapers.first)
        downloaded.sourceURL = source; downloaded.isFavorite = true; downloaded.playbackRate = 0.5
        var personal = Wallpaper.samples[1]
        personal.sourceURL = source; personal.contentOrigin = .personal
        let state: [String: Any] = [
            "imported": try JSONSerialization.jsonObject(with: JSONEncoder().encode([downloaded, personal])),
            "favoriteIDs": [downloaded.id.uuidString], "playbackRates": [downloaded.id.uuidString: 0.5]
        ]
        try JSONSerialization.data(withJSONObject: state).write(to: folder.appendingPathComponent("Library.json"))
        let library = WallpaperLibrary(storageDirectory: folder)
        XCTAssertEqual(library.wallpapers.count, 18)
        XCTAssertEqual(library.wallpapers.filter { $0.id == downloaded.id }.count, 1)
        let restored = try XCTUnwrap(library.wallpaper(id: downloaded.id))
        XCTAssertEqual(restored.sourceURL, source)
        XCTAssertTrue(restored.requiresWatermark)
        XCTAssertTrue(restored.isFavorite)
        XCTAssertEqual(restored.playbackRate, 1, "Legacy slow-motion settings must migrate to original speed")
        XCTAssertNotNil(library.wallpaper(id: personal.id))
        XCTAssertFalse(library.wallpapers.contains { $0.previewResource != nil })
    }

    @MainActor
    func testInvalidCachedCatalogFallsBackToR2Bootstrap() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("bad JSON".utf8).write(to: folder.appendingPathComponent("Catalog-cache.json"))
        let library = WallpaperLibrary(storageDirectory: folder)
        XCTAssertEqual(library.wallpapers.count, 17)
        XCTAssertTrue(library.wallpapers.allSatisfy { $0.remoteAsset != nil && $0.sourceURL == nil })
    }
}
