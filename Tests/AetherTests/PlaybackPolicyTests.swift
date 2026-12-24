import XCTest
@testable import Aether

final class PlaybackPolicyTests: XCTestCase {
    func testResumeRequiresEveryPauseConditionToClear() {
        for mask in 0..<128 {
            let conditions = (0..<7).map { mask & (1 << $0) != 0 }
            let reason = PlaybackPolicy.suspensionReason(
                manual: conditions[0], sleeping: conditions[1], thermalPressure: conditions[2],
                lowPower: conditions[3], battery: conditions[4], fullScreen: conditions[5],
                appRule: conditions[6]
            )
            XCTAssertEqual(reason == nil, mask == 0, "Pause mask: \(mask)")
        }
    }

    func testManualPauseSurvivesWakeAndThermalRecovery() {
        XCTAssertEqual(PlaybackPolicy.suspensionReason(
            manual: true, sleeping: false, thermalPressure: false,
            lowPower: false, battery: false, fullScreen: false
        ), "manual pause")
    }

    func testThermalProtectionPrecedesBatteryStatus() {
        XCTAssertEqual(PlaybackPolicy.suspensionReason(
            manual: false, sleeping: false, thermalPressure: true,
            lowPower: false, battery: true, fullScreen: false
        ), "thermal protection")
    }

    func testEmptyVideoIsRejected() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        try Data().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        var item = Wallpaper.samples[0]
        item.sourceURL = url
        do {
            _ = try await WallpaperAssetInspector.inspect(item)
            XCTFail("An empty video must be rejected")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
    }
}
