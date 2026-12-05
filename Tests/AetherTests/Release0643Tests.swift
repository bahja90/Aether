import XCTest
@testable import Aether

/// 0.64.3: Help → Measure Performance (memory, processor use and smoothness against the 0.63 targets).
final class Release0643Tests: XCTestCase {
    private let mb = PerformanceSummary.megabyte

    func testFramesOnTimeCountSkippedFramesFromLongGaps() {
        var tally = FrameTally()
        let interval = 1.0 / 120
        for _ in 0..<98 { tally.add(gap: interval, interval: interval) }
        tally.add(gap: interval * 3, interval: interval) // two frames skipped
        tally.add(gap: interval * 1.2, interval: interval) // a little late, nothing skipped
        XCTAssertEqual(tally.delivered, 100)
        XCTAssertEqual(tally.missed, 2)
        XCTAssertEqual(tally.smoothness ?? 0, 100.0 / 102.0, accuracy: 0.0001)
        XCTAssertEqual(tally.longestGap, interval * 3, accuracy: 0.000001)
    }

    func testFrameTallyIgnoresNonsenseAndReportsNothingWhenEmpty() {
        var tally = FrameTally()
        tally.add(gap: 0, interval: 1.0 / 60)
        tally.add(gap: .infinity, interval: 1.0 / 60)
        tally.add(gap: 0.01, interval: 0)
        XCTAssertEqual(tally.delivered, 0)
        XCTAssertNil(tally.smoothness)
    }

    func testSummarySplitsWindowOpenFromWallpaperOnly() {
        let samples = [
            PerformanceSample(windowOpen: true, memoryBytes: 400 * mb, cpuPercent: 20),
            PerformanceSample(windowOpen: true, memoryBytes: 480 * mb, cpuPercent: 60),
            PerformanceSample(windowOpen: false, memoryBytes: 200 * mb, cpuPercent: 2),
            PerformanceSample(windowOpen: false, memoryBytes: 220 * mb, cpuPercent: 4),
            PerformanceSample(windowOpen: false, memoryBytes: 210 * mb, cpuPercent: 3)
        ]
        let summary = PerformanceSummary(samples: samples, frames: FrameTally())
        XCTAssertEqual(summary.windowOpen?.seconds, 2)
        XCTAssertEqual(summary.windowOpen?.averageMemory, 440 * mb)
        XCTAssertEqual(summary.windowOpen?.peakMemory, 480 * mb)
        XCTAssertEqual(summary.windowOpen?.averageCPU ?? 0, 40, accuracy: 0.001)
        XCTAssertEqual(summary.wallpaperOnly?.seconds, 3)
        XCTAssertEqual(summary.wallpaperOnly?.peakMemory, 220 * mb)
        XCTAssertEqual(summary.wallpaperOnly?.averageCPU ?? 0, 3, accuracy: 0.001)
        XCTAssertNil(summary.memoryTargetsMet, "parts shorter than 20 seconds are not judged (0.64.5)")
    }

    func testMemoryTargetsAreTheOnesFrom063() {
        let over = PerformanceSummary(samples: Array(repeating: PerformanceSample(windowOpen: false, memoryBytes: 260 * mb, cpuPercent: 1), count: 25),
                                      frames: FrameTally())
        XCTAssertEqual(over.memoryTargetsMet, false)
        XCTAssertNil(PerformanceSummary(samples: [], frames: FrameTally()).memoryTargetsMet)
        XCTAssertEqual(PerformanceSummary.windowMemoryTarget, 500 * mb)
        XCTAssertEqual(PerformanceSummary.wallpaperOnlyMemoryTarget, 250 * mb)
    }

    func testReportNamesBothPartsAndTheVerdicts() {
        var frames = FrameTally()
        for _ in 0..<90 { frames.add(gap: 1.0 / 120, interval: 1.0 / 120) }
        frames.add(gap: 11.0 / 120, interval: 1.0 / 120) // ten skipped: 90 of 100 on time
        let text = PerformanceSummary(samples: Array(repeating: PerformanceSample(windowOpen: true, memoryBytes: 300 * mb, cpuPercent: 12), count: 25),
                                      frames: frames).text(context: ["Aether Engine test"])
        XCTAssertTrue(text.hasPrefix("Aether performance check\nAether Engine test"))
        XCTAssertTrue(text.contains("Memory: average 300 MB, peak 300 MB (target under 500 MB: met)"))
        XCTAssertTrue(text.contains("90.1% of frames on time (91 frames, 10 skipped; longest pause 92 ms) (target 95%: NOT met)"))
        XCTAssertTrue(text.contains("Not measured: the window stayed open during the whole check."))
        XCTAssertFalse(text.contains("Optional("))
    }

    func testMemoryMeasurementReadsTheAppsFootprint() throws {
        let bytes = try XCTUnwrap(ProcessMetrics.footprintBytes())
        XCTAssertGreaterThan(bytes, 1 * mb)
    }

    @MainActor
    func testCheckStartsIdle() {
        XCTAssertEqual(PerformanceCheck.duration, 130, "one minute with the window, 10 s to settle, one minute without (0.64.5)")
        XCTAssertNotEqual(PerformanceCheck.shared.state, .recording)
    }
}
