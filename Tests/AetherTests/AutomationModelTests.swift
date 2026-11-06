import XCTest
@testable import Aether

final class AutomationModelTests: XCTestCase {
    func testPlaylistRoundTrip() throws {
        let playlist = WallpaperPlaylist(
            name: "Evening",
            wallpaperIDs: [UUID(), UUID()],
            intervalMinutes: 15,
            shuffles: false
        )
        let data = try JSONEncoder().encode(playlist)
        XCTAssertEqual(try JSONDecoder().decode(WallpaperPlaylist.self, from: data), playlist)
    }

    func testScheduleRoundTrip() throws {
        let schedule = WallpaperSchedule(
            name: "Morning",
            playlistID: UUID(),
            hour: 8,
            minute: 30,
            weekdays: [2, 3, 4, 5, 6],
            isEnabled: true
        )
        let data = try JSONEncoder().encode(schedule)
        XCTAssertEqual(try JSONDecoder().decode(WallpaperSchedule.self, from: data), schedule)
    }

    func testPerformanceModesHaveExpectedResolutionPolicy() {
        XCTAssertEqual(PerformanceMode.efficient.maximumResolution.width, 1920)
        XCTAssertEqual(PerformanceMode.balanced.maximumResolution.width, 3840)
        XCTAssertEqual(PerformanceMode.maximum.maximumResolution, .zero)
    }

    func testUpdateManifestDecoding() throws {
        let json = #"{"version":"0.31","build":12,"minimumSystemVersion":"14.0","downloadURL":"https://example.com/Aether.zip","releaseNotesURL":null,"sha256":"abc"}"#
        let manifest = try JSONDecoder().decode(UpdateManifest.self, from: Data(json.utf8))
        XCTAssertEqual(manifest.version, "0.31")
        XCTAssertEqual(manifest.build, 12)
    }
}
