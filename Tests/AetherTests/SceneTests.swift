import AppKit
import MetalKit
import XCTest
@testable import Aether

final class SceneTests: XCTestCase {
    func testEffectSelectionRoundTrips() throws {
        var item = Wallpaper.samples[1]
        item.sceneEffect = .fog
        item.playbackRate = 0.5
        let decoded = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(item))
        XCTAssertTrue(decoded.usesScene)
        XCTAssertEqual(decoded.sceneEffect, .fog)
        XCTAssertEqual(decoded.playbackRate, 0.5)
        item.sceneEffect = SceneEffect.none
        XCTAssertFalse(item.usesScene)
        item.sceneEffect = nil
        XCTAssertFalse(item.usesScene)
    }

    func testBundledConceptCanResolveForDirectApplication() throws {
        let url = try XCTUnwrap(AppResources.url(forResource: "catalog", withExtension: "json"))
        let catalog = try JSONDecoder().decode(CatalogManifest.self, from: Data(contentsOf: url))
        for item in catalog.wallpapers where item.previewResource != nil {
            let media = try XCTUnwrap(item.playableURL)
            XCTAssertTrue(FileManager.default.isReadableFile(atPath: media.path))
            XCTAssertNotNil(NSImage(contentsOf: media))
            XCTAssertNil(item.sourceURL, "Bundled artwork must not become a deletable import")
        }
    }

    @MainActor
    func testMetalPipelinesAndTexturesInitializeWhenGPUAvailable() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("No Metal device on this runner; physical Mac verification required")
        }
        let url = try XCTUnwrap(AppResources.url(
            forResource: "silent-orbit-concept", withExtension: "png", subdirectory: "Wallpapers"
        ))
        for effect in [SceneEffect.fog, .embers] {
            let view = try MetalSceneView(url: url, effect: effect, mode: .fit)
            view.setPlaying(false)
            XCTAssertTrue(view.isPaused)
            view.layers = [SceneLayer(kind: .fog), SceneLayer(kind: .embers), SceneLayer(kind: .glow)]
            view.draw()
        }
    }

    func testReduceMotionPausesAnOtherwiseActiveDesktop() {
        XCTAssertEqual(PlaybackPolicy.suspensionReason(
            manual: false, sleeping: false, thermalPressure: false,
            lowPower: false, battery: false, fullScreen: false, reduceMotion: true
        ), "Reduce Motion")
    }
}
