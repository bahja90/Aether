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

    func testIntervalUnitsPreserveMinuteValuesAndRejectInvalidInput() {
        XCTAssertEqual(RotationIntervalUnit.minutes.minutes(from: "30"), 30)
        XCTAssertEqual(RotationIntervalUnit.hours.minutes(from: "2"), 120)
        XCTAssertEqual(RotationIntervalUnit.days.minutes(from: "3"), 4320)
        XCTAssertEqual(RotationIntervalUnit.days.minutes(from: "365"), RotationInterval.maximumMinutes)
        for input in ["", "0", "-1", "1.5", "1e3", "NaN", "abc", String(Int.max)] {
            XCTAssertNil(RotationIntervalUnit.days.minutes(from: input), input)
        }
        XCTAssertNil(RotationIntervalUnit.days.minutes(from: "366"))
        XCTAssertEqual(RotationIntervalUnit.preferred(for: 30), .minutes)
        XCTAssertEqual(RotationIntervalUnit.preferred(for: 120), .hours)
        XCTAssertEqual(RotationIntervalUnit.preferred(for: 2880), .days)
        XCTAssertEqual(RotationIntervalUnit.preferred(for: 1501), .minutes)
        XCTAssertEqual(RotationInterval.description(120), "2 hours")
        XCTAssertEqual(RotationInterval.description(1440), "1 day")
        XCTAssertEqual(RotationInterval.seconds(Int.max), TimeInterval(365 * 24 * 60 * 60))
        XCTAssertEqual(RotationInterval.seconds(Int.min), 60)
    }

    @MainActor
    func testPlaylistShuffleEditDoesNotResetRotationAndUnitDurationPersists() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let manager = AutomationManager(storageDirectory: folder)
        manager.createPlaylist(name: "Two days", wallpaperIDs: [UUID()], intervalMinutes: 2880, shuffles: false)
        let playlist = try XCTUnwrap(manager.playlists.first)
        manager.activate(playlist)
        let due = manager.nextRotationDate
        var changed = playlist; changed.shuffles = true
        manager.updatePlaylist(changed)
        XCTAssertEqual(manager.nextRotationDate, due, "Changing Shuffle must not postpone the next wallpaper")
        let restored = AutomationManager(storageDirectory: folder)
        XCTAssertEqual(restored.playlists.first?.intervalMinutes, 2880)
        XCTAssertEqual(restored.nextRotationDate, due)
        changed.intervalMinutes = 120
        manager.updatePlaylist(changed)
        XCTAssertEqual(try XCTUnwrap(manager.nextRotationDate).timeIntervalSinceNow, 7200, accuracy: 2)
    }

    @MainActor
    func testExtremeSavedIntervalCannotOverflowAfterReload() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let manager = AutomationManager(storageDirectory: folder)
        manager.createPlaylist(name: "Safe", wallpaperIDs: [UUID()], intervalMinutes: Int.max, shuffles: false)
        XCTAssertEqual(manager.playlists.first?.intervalMinutes, RotationInterval.maximumMinutes)
        let url = folder.appendingPathComponent("Automation.json")
        var state = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var playlists = try XCTUnwrap(state["playlists"] as? [[String: Any]])
        playlists[0]["intervalMinutes"] = Int.max; state["playlists"] = playlists
        try JSONSerialization.data(withJSONObject: state).write(to: url)
        let restored = AutomationManager(storageDirectory: folder)
        let playlist = try XCTUnwrap(restored.playlists.first)
        XCTAssertEqual(playlist.intervalMinutes, RotationInterval.maximumMinutes)
        restored.activate(playlist)
        restored.updatePlaylist(playlist)
        XCTAssertNotNil(restored.nextRotationDate)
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

