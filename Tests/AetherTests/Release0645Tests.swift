import AppKit
import XCTest
@testable import Aether

/// 0.64.5: the clock keeps the right time while the wallpaper is paused, the lock screen's copy
/// keeps its watermark, and Measure Performance guides the two parts.
final class Release0645Tests: XCTestCase {
    // MARK: Clock while paused

    func testAPausedClockRedrawsJustAfterEachNewMinute() {
        XCTAssertEqual(MetalSceneView.nextClockChange(after: 1_000.5, step: 60), 1_020.05, accuracy: 0.0001)
        XCTAssertEqual(MetalSceneView.nextClockChange(after: 1_020, step: 60), 1_080.05, accuracy: 0.0001,
                       "exactly on the minute: the next one")
        XCTAssertEqual(MetalSceneView.nextClockChange(after: 1_000.5, step: 1), 1_001.05, accuracy: 0.0001,
                       "with seconds shown, every second")
    }

    // MARK: Lock screen copy

    private func picture(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(NSColor.systemPink.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    func testTheCopyIsCutToTheDisplaysShapeSoMacOSDoesNotCropTheWatermark() throws {
        let aspect: CGFloat = 2940.0 / 1912.0 // MacBook Air
        let wide = DesktopStandIn.cropped(try picture(width: 1600, height: 900), toAspect: aspect, anchor: .center)
        XCTAssertEqual(wide.width, 1383)
        XCTAssertEqual(wide.height, 900)
        let tall = DesktopStandIn.cropped(try picture(width: 900, height: 1600), toAspect: aspect, anchor: CropPosition(x: 0.5, y: 0))
        XCTAssertEqual(tall.width, 900)
        XCTAssertEqual(tall.height, 585)
        let same = try picture(width: 2940, height: 1912)
        XCTAssertTrue(DesktopStandIn.cropped(same, toAspect: aspect, anchor: .center) === same, "already the right shape")
    }

    func testTheCropPointIsPartOfTheCopysName() {
        let id = UUID()
        let name = DesktopStandIn.fileName(displayID: "1", wallpaperID: id, watermarked: true, crop: CropPosition(x: 0.7, y: 0.25))
        XCTAssertEqual(name, "1-\(id.uuidString)-c70x25-w.jpg")
        XCTAssertNotEqual(name, DesktopStandIn.fileName(displayID: "1", wallpaperID: id, watermarked: true))
    }

    @MainActor
    func testTheWatermarkSitsInsideTheCopy() throws {
        let copy = try WallpaperWatermarkView.posterCopy(of: try picture(width: 1383, height: 900))
        XCTAssertEqual(copy.width, 1383)
        XCTAssertEqual(copy.height, 900)
    }

    // MARK: Measure Performance

    func testAPartShorterThan20SecondsIsNotJudged() {
        let samples = Array(repeating: PerformanceSample(windowOpen: true, memoryBytes: 300 * PerformanceSummary.megabyte, cpuPercent: 10), count: 30)
            + Array(repeating: PerformanceSample(windowOpen: false, memoryBytes: 600 * PerformanceSummary.megabyte, cpuPercent: 10), count: 3)
        let summary = PerformanceSummary(samples: samples, frames: FrameTally())
        let text = summary.text(context: [])
        XCTAssertTrue(text.contains("(target under 500 MB: met)"))
        XCTAssertTrue(text.contains("(target under 250 MB: too short to judge, let the check run to the end)"))
        XCTAssertEqual(summary.memoryTargetsMet, true, "only the window part was long enough to judge")
    }

    @MainActor
    func testTheGuidedCheckMeasuresTwoMinutes() {
        XCTAssertEqual(PerformanceCheck.windowSeconds, 60)
        XCTAssertEqual(PerformanceCheck.settleSeconds, 10)
        XCTAssertEqual(PerformanceCheck.wallpaperSeconds, 60)
    }
}
