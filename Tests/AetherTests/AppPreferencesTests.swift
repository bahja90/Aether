import XCTest
import Combine
@testable import Aether

@MainActor
final class AppPreferencesTests: XCTestCase {
    func testRepeatedMenuVisibilityWritesDoNotPublishAgain() throws {
        let name = "Aether.Tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        var notifications = 0
        let subscription = preferences.objectWillChange.sink { notifications += 1 }
        for _ in 0..<100 { preferences.showMenuBar = true }
        XCTAssertEqual(notifications, 0)
        preferences.showMenuBar = false
        XCTAssertEqual(notifications, 1)
        for _ in 0..<100 { preferences.showMenuBar = false }
        XCTAssertEqual(notifications, 1)
        withExtendedLifetime(subscription) {}
    }

    func testPreferencesPersistAcrossInstances() throws {
        let name = "Aether.Tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let first = AppPreferences(defaults: defaults)
        first.appearance = .dark
        first.animatePreviews = false
        first.restoreOnLaunch = false
        first.showMenuBar = false
        first.useWallpaperColors = false
        first.sceneFPS = 60
        let second = AppPreferences(defaults: defaults)
        XCTAssertEqual(second.appearance, .dark)
        XCTAssertFalse(second.animatePreviews)
        XCTAssertFalse(second.restoreOnLaunch)
        XCTAssertFalse(second.showMenuBar)
        XCTAssertFalse(second.useWallpaperColors)
        XCTAssertEqual(second.sceneFPS, 60)
    }

    func testInvalidSavedPreferencesFallBack() throws {
        let name = "Aether.Tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("invalid", forKey: "Aether.Appearance")
        defaults.set(999, forKey: "Aether.SceneFPS")
        let preferences = AppPreferences(defaults: defaults)
        XCTAssertEqual(preferences.appearance, .system)
        XCTAssertEqual(preferences.sceneFPS, 30)
        preferences.sceneFPS = -1
        XCTAssertEqual(preferences.sceneFPS, 30)
    }

    func testInterfaceResetPreservesOtherData() throws {
        let name = "Aether.Tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("sentinel", forKey: "Aether.DisplayAssignments.v1")
        let preferences = AppPreferences(defaults: defaults)
        preferences.appearance = .light
        preferences.showMenuBar = false
        preferences.resetInterfacePreferences()
        XCTAssertEqual(preferences.appearance, .system)
        XCTAssertTrue(preferences.showMenuBar)
        XCTAssertEqual(defaults.string(forKey: "Aether.DisplayAssignments.v1"), "sentinel")
    }
}
