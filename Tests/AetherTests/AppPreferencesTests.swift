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
        let second = AppPreferences(defaults: defaults)
        XCTAssertEqual(second.appearance, .dark)
        XCTAssertFalse(second.animatePreviews)
        XCTAssertFalse(second.restoreOnLaunch)
        XCTAssertFalse(second.showMenuBar)
        XCTAssertFalse(second.useWallpaperColors)
        XCTAssertEqual(second.sceneFPS, 0)
    }

    func testInvalidSavedPreferencesFallBack() throws {
        let name = "Aether.Tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("invalid", forKey: "Aether.Appearance")
        defaults.set(999, forKey: "Aether.SceneFPS")
        let preferences = AppPreferences(defaults: defaults)
        XCTAssertEqual(preferences.appearance, .system)
        XCTAssertEqual(preferences.sceneFPS, 0)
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

    func testFrameRateIsAutomaticEvenWithAnOlderSavedLimit() throws {
        let name = "Aether.Tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(AppPreferences(defaults: defaults).sceneFPS, 0)
        for oldLimit in AppPreferences.frameRateLimits + [999, -1] {
            defaults.set(oldLimit, forKey: "Aether.SceneFPS")
            XCTAssertEqual(AppPreferences(defaults: defaults).sceneFPS, 0)
            XCTAssertNil(defaults.object(forKey: "Aether.SceneFPS"))
        }
    }

    func testFrameRateFollowsEachDisplayAndClampsManualLimits() {
        for refresh in [15, 24, 30, 48, 50, 60, 75, 90, 100, 120, 144, 165, 180, 200, 240, 360, 480, 500] {
            XCTAssertEqual(AppPreferences.sceneFrameRate(limit: 0, displayMaximum: refresh), refresh)
            for limit in AppPreferences.frameRateLimits where limit > 0 {
                XCTAssertEqual(AppPreferences.sceneFrameRate(limit: limit, displayMaximum: refresh), min(limit, refresh))
            }
        }
        // One global preference must resolve independently on mixed-refresh screens.
        XCTAssertEqual(AppPreferences.sceneFrameRate(limit: 144, displayMaximum: 60), 60)
        XCTAssertEqual(AppPreferences.sceneFrameRate(limit: 144, displayMaximum: 240), 144)
        XCTAssertEqual(AppPreferences.sceneFrameRate(limit: 0, displayMaximum: 0), 60)
    }
}
