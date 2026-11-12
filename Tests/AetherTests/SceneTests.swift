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

    @MainActor
    func testMetalPipelinesAndTexturesInitializeWhenGPUAvailable() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("No Metal device on this runner; physical Mac verification required")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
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

    func testAnimationSpeedDoesNotDependOnFrameRate() {
        for fps in [15, 24, 30, 48, 50, 60, 75, 90, 100, 120, 144, 165, 180, 200, 240, 360, 480] {
            for speed in [Float(0.25), 0.5, 1, 1.5, 2] {
                var time: Float = 0
                for _ in 0..<fps {
                    time += SceneFrameTiming.animationStep(elapsed: 1.0 / Double(fps), speed: speed)
                }
                XCTAssertEqual(time, speed, accuracy: 0.0001, "\(fps) fps at \(speed)×")
            }
        }
    }

    func testAnimationClockRejectsInvalidInputAndBoundsStalls() {
        XCTAssertEqual(SceneFrameTiming.animationStep(elapsed: -1, speed: 1), 0)
        XCTAssertEqual(SceneFrameTiming.animationStep(elapsed: .nan, speed: 1), 0)
        XCTAssertEqual(SceneFrameTiming.animationStep(elapsed: 1, speed: .infinity), 0)
        XCTAssertEqual(SceneFrameTiming.animationStep(elapsed: 5, speed: 2), 0.2, accuracy: 0.00001)
    }
}

