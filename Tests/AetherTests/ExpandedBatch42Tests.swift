import XCTest
@testable import Aether

final class ExpandedBatch42Tests: XCTestCase {
    func testAnimeCategorySupportsPersistenceAndNavigation() throws {
        var wallpaper = Wallpaper.samples[0]
        wallpaper.category = .anime
        let restored = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(wallpaper))
        XCTAssertEqual(restored.category, .anime)
        XCTAssertTrue(WallpaperCategory.allCases.contains(.anime))
        XCTAssertEqual(SidebarSection.category(.anime).title, "Anime & Animation")
        XCTAssertTrue(SidebarSection.category(.anime).isGallery)
        XCTAssertFalse(SidebarSection.history.isGallery)
        XCTAssertFalse(SidebarSection.packs.isGallery)
    }

    func testHistoryIsBoundedAndDeduplicatesAssignment() {
        var entries: [WallpaperHistoryEntry] = []
        for _ in 0..<70 {
            entries = WallpaperHistory.recording(.init(displayID: "1", wallpaperID: UUID(),
                scalingMode: .fill, playbackRate: 1), in: entries)
        }
        XCTAssertEqual(entries.count, WallpaperHistory.limit)
        let latest = entries[0].assignment
        entries = WallpaperHistory.recording(latest, in: entries)
        XCTAssertEqual(entries.count, WallpaperHistory.limit)
        XCTAssertEqual(entries.filter { $0.assignment == latest }.count, 1)
    }

    func testHistoryRetainsDisplayRateAndCrop() throws {
        let assignment = DisplayAssignment(displayID: "portrait", wallpaperID: UUID(), scalingMode: .fit,
            playbackRate: 0.65, cropPosition: .init(x: 0.2, y: 0.8))
        let entry = WallpaperHistoryEntry(assignment: assignment)
        XCTAssertEqual(try JSONDecoder().decode(WallpaperHistoryEntry.self, from: JSONEncoder().encode(entry)), entry)
    }

    func testSceneLayersPersistAndLegacyEffectsStillWork() throws {
        var item = Wallpaper.samples[1]
        item.sceneEffect = .fog
        XCTAssertEqual(item.effectiveSceneLayers.first?.kind, .fog)
        XCTAssertEqual(item.effectiveSceneLayers.first?.id, item.effectiveSceneLayers.first?.id)
        item.sceneLayers = [SceneLayer(kind: .fog), SceneLayer(kind: .glow, reactsToAudio: true)]
        let copy = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(item))
        XCTAssertEqual(copy.sceneLayers, item.sceneLayers)
        XCTAssertTrue(copy.usesScene)
        item.sceneLayers = []
        XCTAssertFalse(item.usesScene, "Explicit empty layers override a legacy effect")
    }

    func testSceneLayerLimitsAndInvalidUniformValues() {
        var item = Wallpaper.samples[1]
        item.sceneLayers = (0..<8).map { _ in SceneLayer(kind: .fog) }
        XCTAssertEqual(item.effectiveSceneLayers.count, SceneLayer.limit)
        let layer = SceneLayer(kind: .embers, intensity: .nan, speed: .infinity)
        XCTAssertTrue(layer.safeIntensity.isFinite)
        XCTAssertTrue(layer.safeSpeed.isFinite)
        let disabled = SceneLayer(kind: .glow, isEnabled: false)
        item.sceneLayers = [disabled]
        XCTAssertFalse(item.usesScene)
    }

    func testProcessMetricsUseElapsedCPUTimeNotCoreCountGuess() {
        let previous = ProcessMetrics(cpuSeconds: 3, residentBytes: 100, uptime: 10)
        let current = ProcessMetrics(cpuSeconds: 6, residentBytes: 200, uptime: 12)
        XCTAssertEqual(current.cpuPercent(since: previous), 150, accuracy: 0.001)
        XCTAssertEqual(previous.cpuPercent(since: current), 0)
    }

    func testPackRequiresHTTPSIntegrityAndLicenseMetadata() throws {
        var pack = try validPack()
        XCTAssertNoThrow(try pack.validate())
        pack.assets[0].url = try XCTUnwrap(URL(string: "http://example.com/image.png"))
        XCTAssertThrowsError(try pack.validate())
        pack = try validPack(); pack.assets[0].sha256 = "not-a-checksum"
        XCTAssertThrowsError(try pack.validate())
        pack = try validPack(); pack.license = ""
        XCTAssertThrowsError(try pack.validate())
        pack = try validPack(); pack.assets[0].byteCount = 268_435_457
        XCTAssertThrowsError(try pack.validate())
    }

    func testPackRejectsDuplicatesAndLocalOrCredentialedURLs() throws {
        var pack = try validPack()
        pack.assets.append(pack.assets[0])
        XCTAssertThrowsError(try pack.validate())
        for value in ["file:///tmp/image.png", "https://localhost/image.png", "https://user:password@example.com/image.png"] {
            XCTAssertFalse(WallpaperPack.isRemoteHTTPS(try XCTUnwrap(URL(string: value))))
        }
    }

    func testPackRejectsMismatchedDownloadedBytesAndDigest() throws {
        let asset = try validPack().assets[0]
        XCTAssertNoThrow(try asset.verifyDownload(checksum: asset.sha256, bytes: asset.byteCount))
        XCTAssertThrowsError(try asset.verifyDownload(checksum: String(repeating: "b", count: 64), bytes: asset.byteCount))
        XCTAssertThrowsError(try asset.verifyDownload(checksum: asset.sha256, bytes: asset.byteCount + 1))
    }

    func testAudioLevelBusClampsUntrustedSamples() {
        AudioLevelBus.shared.level = .nan
        XCTAssertEqual(AudioLevelBus.shared.level, 0)
        AudioLevelBus.shared.level = 5
        XCTAssertEqual(AudioLevelBus.shared.level, 1)
        AudioLevelBus.shared.level = -1
        XCTAssertEqual(AudioLevelBus.shared.level, 0)
    }

    private func validPack() throws -> WallpaperPack {
        WallpaperPack(id: "test", title: "Test Pack", author: "Test Author", license: "Test License",
            licenseURL: try XCTUnwrap(URL(string: "https://example.com/license")), assets: [
                .init(id: "anime-1", title: "Anime Test", category: .anime,
                    url: try XCTUnwrap(URL(string: "https://example.com/image.png")),
                    sha256: String(repeating: "a", count: 64), byteCount: 100)
            ])
    }
}
