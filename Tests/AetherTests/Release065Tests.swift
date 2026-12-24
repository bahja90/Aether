import Combine
import CryptoKit
import Security
import AppKit
import XCTest
@testable import Aether

/// 0.65: updates that repair themselves, and launch never waits on the keychain (#37, #38).
@MainActor
final class Release065Tests: XCTestCase {
    private var folders: [URL] = []

    override func tearDown() {
        for folder in folders { try? FileManager.default.removeItem(at: folder) }
        folders = []
        super.tearDown()
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("aether-065-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        folders.append(folder)
        return folder
    }

    private func temporaryDefaults() -> UserDefaults {
        let name = "aether-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Update check

    private func coordinator(_ defaults: UserDefaults, version: String = "0.65.0", build: String = "81",
                             existingData: Bool = true, steps: [UpdateCoordinator.Step],
                             repaired: @escaping () -> Void = {}) -> UpdateCoordinator {
        UpdateCoordinator(defaults: defaults, version: version, build: build, steps: steps,
                          hasExistingData: { existingData }, repairs: repaired, log: { _ in })
    }

    func testFreshInstallSkipsMigrationsAndRecordsTheVersion() {
        let defaults = temporaryDefaults()
        var ran = 0, repairs = 0
        let outcome = coordinator(defaults, existingData: false, steps: [
            .init(level: 1, name: "one") { ran += 1 }, .init(level: 2, name: "two") { ran += 1 }
        ], repaired: { repairs += 1 }).run()
        XCTAssertEqual(outcome.kind, .freshInstall)
        XCTAssertEqual(ran, 0)
        XCTAssertEqual(repairs, 0)
        XCTAssertEqual(defaults.integer(forKey: UpdateCoordinator.migrationLevelKey), 2)
        XCTAssertEqual(defaults.string(forKey: UpdateCoordinator.lastRunVersionKey), "0.65.0")
        XCTAssertEqual(defaults.string(forKey: UpdateCoordinator.lastRunBuildKey), "81")
    }

    func testUpdateFromAVersionThatRecordedNothingRunsEveryStepOnceThenNothing() {
        let defaults = temporaryDefaults()
        var order: [Int] = [], repairs = 0
        let steps: [UpdateCoordinator.Step] = [
            .init(level: 2, name: "two") { order.append(2) }, .init(level: 1, name: "one") { order.append(1) }
        ]
        let first = coordinator(defaults, steps: steps, repaired: { repairs += 1 }).run()
        XCTAssertEqual(first.kind, .update(fromVersion: nil, fromBuild: nil))
        XCTAssertEqual(order, [1, 2], "steps run in level order")
        XCTAssertEqual(repairs, 1)
        let second = coordinator(defaults, steps: steps, repaired: { repairs += 1 }).run()
        XCTAssertEqual(second.kind, .sameVersion)
        XCTAssertEqual(order, [1, 2], "running twice changes nothing")
        XCTAssertEqual(repairs, 1, "no repairs without an update")
        let next = coordinator(defaults, version: "0.65.1", build: "82", steps: steps, repaired: { repairs += 1 }).run()
        XCTAssertEqual(next.kind, .update(fromVersion: "0.65.0", fromBuild: "81"))
        XCTAssertEqual(repairs, 2)
        XCTAssertEqual(order, [1, 2])
    }

    func testFailedStepKeepsDataIsRetriedAndDoesNotBlockLaunch() {
        struct Failure: Error {}
        let defaults = temporaryDefaults()
        var fail = true, later = 0
        let steps: [UpdateCoordinator.Step] = [
            .init(level: 1, name: "flaky") { if fail { throw Failure() } },
            .init(level: 2, name: "later") { later += 1 }
        ]
        let first = coordinator(defaults, steps: steps).run()
        XCTAssertEqual(first.failedLevel, 1)
        XCTAssertEqual(later, 0, "later steps wait for the failed one")
        XCTAssertEqual(defaults.integer(forKey: UpdateCoordinator.migrationLevelKey), 0)
        XCTAssertNil(defaults.string(forKey: UpdateCoordinator.lastRunVersionKey), "the update is not marked done")
        XCTAssertNotNil(defaults.string(forKey: UpdateCoordinator.lastFailureKey))
        fail = false
        let second = coordinator(defaults, steps: steps).run()
        XCTAssertNil(second.failedLevel)
        XCTAssertEqual(second.completedLevels, [1, 2])
        XCTAssertEqual(later, 1)
        XCTAssertNil(defaults.string(forKey: UpdateCoordinator.lastFailureKey))
        XCTAssertEqual(defaults.string(forKey: UpdateCoordinator.lastRunVersionKey), "0.65.0")
    }

    func testStandardStepsAreNumberedOnceAndInOrder() {
        let defaults = temporaryDefaults()
        let steps = UpdateCoordinator.standardSteps(defaults: defaults,
            launchAtLogin: LaunchAtLoginManager(service: FakeLoginItem(), defaults: defaults))
        let levels = steps.map(\.level)
        XCTAssertEqual(levels, Array(1...levels.count), "never renumber or remove a step")
    }

    // MARK: Saved data from the previous App Store version

    /// Copies Tests/Fixtures/0.64.15 into a temporary folder, as 0.64.15 left it on a Mac.
    private func fixture() throws -> URL {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/0.64.15", isDirectory: true)
        let folder = try temporaryFolder().appendingPathComponent("Aether", isDirectory: true)
        try FileManager.default.copyItem(at: source, to: folder)
        let library = folder.appendingPathComponent("Library.json")
        let base = folder.absoluteString.hasSuffix("/") ? String(folder.absoluteString.dropLast()) : folder.absoluteString
        let text = try String(contentsOf: library, encoding: .utf8).replacingOccurrences(of: "file:///__FIXTURE__", with: base)
        try text.write(to: library, atomically: true, encoding: .utf8)
        return folder
    }

    private func plist(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
    }

    func testLibraryAndPlaylistsSavedBy06415OpenUnchanged() throws {
        let folder = try fixture()
        let personal = UUID(uuidString: "6F1D2C3B-4A59-4E68-9D7C-0B1A2C3D4E5F")!
        let catalog = UUID(uuidString: "9E102661-4420-58D3-881D-4FB2E3C78AA9")!
        let library = WallpaperLibrary(storageDirectory: folder, catalogKeys: InMemoryCatalogKeyStore())
        let imported = try XCTUnwrap(library.wallpaper(id: personal), "the personal import is still there")
        XCTAssertEqual(imported.title, "Harbour Dusk")
        XCTAssertTrue(imported.isFavorite)
        XCTAssertEqual(imported.displayTags, ["harbour", "dusk"])
        XCTAssertNotNil(imported.sourceURL)
        let violet = try XCTUnwrap(library.wallpaper(id: catalog))
        XCTAssertTrue(violet.isFavorite)
        XCTAssertEqual(violet.sceneEffect, .fog)
        XCTAssertNil(library.operationError)

        let automation = AutomationManager(storageDirectory: folder)
        XCTAssertEqual(automation.playlists.map(\.name), ["Evenings"])
        XCTAssertEqual(automation.playlists.first?.wallpaperIDs, [personal, catalog])
        XCTAssertEqual(automation.playlists.first?.intervalMinutes, 60)

        // Opening and saving again keeps everything for the next launch.
        let reopened = WallpaperLibrary(storageDirectory: folder, catalogKeys: InMemoryCatalogKeyStore())
        XCTAssertEqual(reopened.wallpaper(id: personal)?.title, "Harbour Dusk")
        XCTAssertEqual(reopened.wallpaper(id: catalog)?.isFavorite, true)
    }

    func testUpdateFrom06415SettingsRunsTheStandardSteps() throws {
        let folder = try fixture()
        let defaults = temporaryDefaults()
        for (key, value) in try plist(folder.appendingPathComponent("defaults.plist")) { defaults.set(value, forKey: key) }
        let login = FakeLoginItem(status: .enabled)
        let manager = LaunchAtLoginManager(service: login, defaults: defaults)
        let coordinator = UpdateCoordinator(defaults: defaults, version: "0.65.0", build: "81",
            steps: UpdateCoordinator.standardSteps(defaults: defaults, launchAtLogin: manager),
            hasExistingData: { defaults.object(forKey: "Aether.CompletedOnboarding") != nil },
            repairs: { manager.repairAfterUpdate() }, log: { _ in })
        let outcome = coordinator.run()
        XCTAssertEqual(outcome.kind, .update(fromVersion: nil, fromBuild: nil))
        XCTAssertNil(outcome.failedLevel)
        XCTAssertEqual(manager.isWanted, true, "launch at login was on in 0.64.15, so it is remembered")
        XCTAssertNil(defaults.object(forKey: "Aether.LastSection"))
        XCTAssertEqual(defaults.bool(forKey: "Aether.CompletedOnboarding"), true, "other settings untouched")
        XCTAssertEqual(login.registrations, 0, "nothing was lost, so nothing is registered")
    }

    func testWidgetDataWrittenBy06415StillReads() throws {
        let folder = try fixture()
        let defaults = temporaryDefaults()
        for (key, value) in try plist(folder.appendingPathComponent("widget.plist")) { defaults.set(value, forKey: key) }
        let snapshot = WidgetSnapshot.read(from: defaults)
        XCTAssertEqual(snapshot.schema, 0)
        XCTAssertEqual(snapshot.title, "Harbour Dusk")
        XCTAssertTrue(snapshot.paused)
        XCTAssertEqual(snapshot.displays, 1)
    }

    // MARK: Widget

    func testWidgetSnapshotRoundTripsAndUnknownFormatsShowOpenAether() {
        let defaults = temporaryDefaults()
        XCTAssertNil(WidgetSnapshot.read(from: defaults).title, "nothing shared yet: Open Aether")
        XCTAssertNil(WidgetSnapshot.read(from: nil).title)
        let written = WidgetSnapshot(title: "Neon Getaway", animated: true, paused: false, displays: 2,
                                     updated: Date(timeIntervalSinceReferenceDate: 800_000_000), appVersion: "0.65.0")
        written.write(to: defaults)
        XCTAssertEqual(WidgetSnapshot.read(from: defaults), written)
        defaults.set(WidgetSnapshot.currentSchema + 1, forKey: WidgetSnapshot.Key.schemaVersion)
        let future = WidgetSnapshot.read(from: defaults)
        XCTAssertNil(future.title, "a newer format falls back to Open Aether instead of guessing")
        XCTAssertFalse(future.paused)
        defaults.set(WidgetSnapshot.currentSchema, forKey: WidgetSnapshot.Key.schemaVersion)
        defaults.set("   ", forKey: WidgetSnapshot.Key.title)
        XCTAssertNil(WidgetSnapshot.read(from: defaults).title)
    }

    func testWidgetAsksForAFreshEntryWithinHalfAnHour() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let next = WidgetSnapshot.nextRefresh(after: now)
        XCTAssertGreaterThan(next, now, "never .never: a missed reload heals by itself")
        XCTAssertLessThanOrEqual(next.timeIntervalSince(now), 30 * 60)
    }

    // MARK: Launch at login

    func testLoginItemIsPutBackOnlyForPeopleWhoWantedIt() {
        let defaults = temporaryDefaults()
        let lost = FakeLoginItem(status: .notRegistered)
        let manager = LaunchAtLoginManager(service: lost, defaults: defaults)
        manager.setEnabled(true)
        XCTAssertEqual(manager.isWanted, true)
        lost.current = .notRegistered // the update lost it
        XCTAssertEqual(manager.repairAfterUpdate(), .registeredAgain)
        XCTAssertEqual(lost.current, .enabled)
        XCTAssertTrue(manager.isEnabled)

        let off = FakeLoginItem(status: .notRegistered)
        let other = LaunchAtLoginManager(service: off, defaults: temporaryDefaults())
        other.setEnabled(false)
        XCTAssertEqual(other.repairAfterUpdate(), .nothing)
        XCTAssertEqual(off.registrations, 0, "never turned on for someone who didn't ask")
    }

    func testLoginItemWaitingForApprovalShowsTheNote() {
        let defaults = temporaryDefaults()
        let pending = FakeLoginItem(status: .notRegistered, registersAs: .requiresApproval)
        let manager = LaunchAtLoginManager(service: pending, defaults: defaults)
        defaults.set(true, forKey: LaunchAtLoginManager.wantedKey)
        XCTAssertEqual(manager.repairAfterUpdate(), .needsApproval)
        XCTAssertTrue(manager.needsApproval)
        XCTAssertFalse(manager.isEnabled)
    }

    func testFirstRunRecordsTheChoiceFromMacOS() {
        let defaults = temporaryDefaults()
        let manager = LaunchAtLoginManager(service: FakeLoginItem(status: .notRegistered), defaults: defaults)
        XCTAssertNil(manager.isWanted)
        XCTAssertEqual(manager.repairAfterUpdate(), .recorded)
        XCTAssertEqual(manager.isWanted, false)
    }

    // MARK: Keychain (#37)

    func testLaunchDoesNotTouchTheKeychainAndDownloadsOpenAfterwards() async throws {
        let folder = try temporaryFolder()
        let id = UUID()
        let original = Data("protected original pixels for 0.65".utf8)
        let sha = SHA256.hash(data: original).map { String(format: "%02x", $0) }.joined()
        let manifest = """
        {"version":3,"wallpapers":[{"id":"\(id.uuidString)","title":"Test Download","collection":"Aether Originals",
        "category":"Abstract","kind":"Static","contentOrigin":"catalog","isFavorite":false,"playbackRate":1,
        "palette":{"primary":"222632","secondary":"58667A","accent":"B9C8D8"},
        "variants":[{"id":"\(UUID().uuidString)","pixelWidth":2,"pixelHeight":1,"label":"2 × 1"}],
        "remoteAsset":{"url":"https://cdn.aetherart.app/test-download.png","thumbnailURL":"https://cdn.aetherart.app/test-download-preview.jpg",
        "sha256":"\(sha)","byteCount":\(original.count)}}]}
        """
        try Data(manifest.utf8).write(to: folder.appendingPathComponent("Catalog-cache.json"))
        let item = try JSONDecoder().decode(CatalogManifest.self, from: Data(manifest.utf8)).wallpapers[0]
        var saved = item
        saved.isFavorite = true
        saved.sourceURL = folder.appendingPathComponent("PlaybackSession/old-session-copy.png")
        let state: [String: Any] = [
            "imported": [try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved))],
            "favoriteIDs": [id.uuidString], "playbackRates": [id.uuidString: 1]
        ]
        try JSONSerialization.data(withJSONObject: state).write(to: folder.appendingPathComponent("Library.json"))
        let key = SymmetricKey(size: .bits256)
        let vault = folder.appendingPathComponent("EncryptedCatalog", isDirectory: true)
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        let name = SHA256.hash(data: Data(sha.utf8)).map { String(format: "%02x", $0) }.joined()
        try ProtectedCatalogCache.seal(original, key: key).write(to: vault.appendingPathComponent(name).appendingPathExtension("aether"))

        let keys = InMemoryCatalogKeyStore(key: key)
        let library = WallpaperLibrary(storageDirectory: folder, catalogKeys: keys)
        XCTAssertEqual(keys.readCount, 0, "launch never reads the catalog key")
        XCTAssertTrue(library.hasUnopenedDownloads)
        XCTAssertNil(library.wallpaper(id: id)?.sourceURL)
        XCTAssertEqual(library.wallpaper(id: id)?.isFavorite, true)
        let onDisk = try String(contentsOf: folder.appendingPathComponent("Library.json"), encoding: .utf8)
        XCTAssertTrue(onDisk.contains(id.uuidString), "the download's record survives saves while it opens")

        await library.openDownloadedWallpapers()
        XCTAssertEqual(keys.readCount, 1)
        XCTAssertFalse(library.hasUnopenedDownloads)
        let url = try XCTUnwrap(library.wallpaper(id: id)?.sourceURL)
        XCTAssertEqual(try Data(contentsOf: url), original)
        XCTAssertNil(library.operationError)
    }

    func testNothingToOpenReadsNoKey() async throws {
        let folder = try temporaryFolder()
        let keys = InMemoryCatalogKeyStore()
        let library = WallpaperLibrary(storageDirectory: folder, catalogKeys: keys)
        await library.openDownloadedWallpapers() // nothing to open: no key read
        XCTAssertEqual(keys.readCount, 0)
    }

    func testKeyMovesFromTheLoginKeychainOnceAndIsReused() throws {
        let legacy = Data(repeating: 7, count: 32)
        let keychain = FakeKeychain(dataProtection: .notFound, login: .found(legacy))
        let store = KeychainCatalogKeyStore(keychain: keychain)
        XCTAssertEqual(try store.key().withUnsafeBytes { Data($0) }, legacy)
        XCTAssertEqual(keychain.added, [.init(data: legacy, dataProtection: true)], "copied to the data-protection keychain")
        XCTAssertEqual(keychain.loginItemsRemoved, 0, "left in place for an older version")
        _ = try store.key()
        XCTAssertEqual(keychain.reads, 2, "read once per process")
    }

    func testExistingDataProtectionKeyIsUsedWithoutTheLoginKeychain() throws {
        let stored = Data(repeating: 3, count: 32)
        let keychain = FakeKeychain(dataProtection: .found(stored), login: .failed(errSecUserCanceled))
        XCTAssertEqual(try KeychainCatalogKeyStore(keychain: keychain).key().withUnsafeBytes { Data($0) }, stored)
        XCTAssertEqual(keychain.reads, 1)
        XCTAssertTrue(keychain.added.isEmpty)
    }

    func testDeclinedLoginKeychainNeverMakesANewKey() {
        let keychain = FakeKeychain(dataProtection: .notFound, login: .failed(errSecUserCanceled))
        XCTAssertThrowsError(try KeychainCatalogKeyStore(keychain: keychain).key())
        XCTAssertTrue(keychain.added.isEmpty, "a new key would make every download unreadable")
    }

    func testBuildsWithoutAnApplicationIdentifierKeepUsingTheLoginKeychain() throws {
        let keychain = FakeKeychain(dataProtection: .unavailable, login: .notFound)
        _ = try KeychainCatalogKeyStore(keychain: keychain).key()
        XCTAssertEqual(keychain.added.map(\.dataProtection), [false])
    }

    func testFirstKeyGoesToTheDataProtectionKeychain() throws {
        let keychain = FakeKeychain(dataProtection: .notFound, login: .notFound)
        let key = try KeychainCatalogKeyStore(keychain: keychain).key()
        XCTAssertEqual(keychain.added.map(\.dataProtection), [true])
        XCTAssertEqual(keychain.added.first?.data, key.withUnsafeBytes { Data($0) })
    }

    // MARK: Smoke isolation (#38)

    func testSmokeAndTestRunsNeverUseTheRealKeychain() {
        XCTAssertTrue(AppDataLocation.isIsolated, "XCTest runs count as isolated")
        XCTAssertTrue(ProtectedCatalogCache.sharedKeys is InMemoryCatalogKeyStore)
    }

    func testSmokeTestPassesAnIsolatedDataFolder() throws {
        let script = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packaging/launch-smoke-test.py"), encoding: .utf8)
        XCTAssertTrue(script.contains("AETHER_SMOKE_DATA_DIRECTORY"))
    }

    // MARK: Smooth scrolling (#49)

    func testHoverPreviewDoesNotRedrawTheWholeLibrary() throws {
        let library = WallpaperLibrary(storageDirectory: try temporaryFolder(), catalogKeys: InMemoryCatalogKeyStore())
        var libraryChanges = 0, focusChanges = 0
        let a = library.objectWillChange.sink { libraryChanges += 1 }
        let b = library.previewFocus.objectWillChange.sink { focusChanges += 1 }
        defer { a.cancel(); b.cancel() }
        let first = try XCTUnwrap(library.wallpapers.first)
        library.previewedWallpaper = nil
        library.previewedWallpaper = first
        library.previewedWallpaper = first // same card: nothing to redraw
        XCTAssertEqual(library.previewedWallpaper?.id, first.id)
        XCTAssertEqual(libraryChanges, 0, "hovering a card must not redraw the gallery, its rows and the sidebar")
        XCTAssertEqual(focusChanges, 2)
    }

    func testGalleryListIsReusedUntilItsInputsChange() {
        let memo = GalleryListMemo()
        XCTAssertNil(memo.list(for: "a"))
        memo.store(Array(Wallpaper.samples.prefix(2)), for: "a")
        XCTAssertEqual(memo.list(for: "a")?.count, 2)
        XCTAssertNil(memo.list(for: "b"))
    }

    func testLibraryRevisionChangesWithTheWallpapers() throws {
        let library = WallpaperLibrary(storageDirectory: try temporaryFolder(), catalogKeys: InMemoryCatalogKeyStore())
        let before = library.revision
        let first = try XCTUnwrap(library.wallpapers.first)
        library.toggleFavorite(first)
        XCTAssertNotEqual(library.revision, before)
    }

    func testDownloadProgressRedrawsOnlyOnWholePercents() {
        XCTAssertFalse(WallpaperLibrary.progressStepChanged(from: 0.101, to: 0.104))
        XCTAssertTrue(WallpaperLibrary.progressStepChanged(from: 0.104, to: 0.11))
        XCTAssertTrue(WallpaperLibrary.progressStepChanged(from: 0.995, to: 1))
        XCTAssertTrue(WallpaperLibrary.progressStepChanged(from: 0.5, to: 0), "a restarted download shows at once")
    }

    func testScrollingHitchesAreCountedApartFromIdleFrames() {
        var tally = FrameTally()
        let interval = 1.0 / 120
        for _ in 0..<1200 { tally.add(gap: interval, interval: interval) } // idle, on time
        // 10 s of scrolling at 120 Hz: the least the report judges (minimumScrollingSeconds).
        for _ in 0..<1200 { tally.add(gap: interval, interval: interval, scrolling: true) }
        tally.add(gap: interval * 3, interval: interval, scrolling: true) // one hitch, two refreshes late
        XCTAssertEqual(tally.refreshRate, 120)
        XCTAssertEqual(tally.hitches, 1)
        XCTAssertEqual(tally.scrollingMissed, 2)
        XCTAssertEqual(tally.scrollingSeconds, 1203.0 / 120, accuracy: 0.001)
        XCTAssertEqual(tally.longestScrollingGap, interval * 3, accuracy: 0.000001)
        XCTAssertGreaterThan(tally.smoothness ?? 0, tally.scrollingSmoothness ?? 1, "idle frames no longer hide hitches")
        let report = PerformanceSummary(samples: Array(repeating: PerformanceSample(windowOpen: true, memoryBytes: 1, cpuPercent: 1), count: 30),
                                        frames: tally).text(context: [])
        XCTAssertTrue(report.contains("at 120 Hz"))
        XCTAssertTrue(report.contains("1 hitches"))
        XCTAssertTrue(report.contains("target no hitch: NOT met"))
    }

    func testShortScrollingIsNotJudged() {
        var tally = FrameTally()
        for _ in 0..<60 { tally.add(gap: 1.0 / 60, interval: 1.0 / 60, scrolling: true) }
        let report = PerformanceSummary(samples: [PerformanceSample(windowOpen: true, memoryBytes: 1, cpuPercent: 1)],
                                        frames: tally).text(context: [])
        XCTAssertTrue(report.contains("too short to judge, scroll for at least 10 s"))
    }

    // MARK: Languages (#42) and neutral import wording (#44)

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func strings(_ language: String) throws -> [String: String] {
        let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: String])
    }

    func testArabicLaysOutRightToLeft() {
        XCTAssertEqual(AppLanguage.current(preferred: ["ar-SA", "en"]), "ar")
        XCTAssertTrue(AppLanguage.isRightToLeft("ar"))
        XCTAssertEqual(AppLanguage.current(preferred: ["de-DE"]), "de")
        XCTAssertFalse(AppLanguage.isRightToLeft("de"))
        XCTAssertEqual(AppLanguage.current(preferred: ["pt-BR"]), "en", "untranslated languages show English, left to right")
    }

    func testLabelsShownFromSettingsValuesAreTranslated() throws {
        let keys = AppAppearance.allCases.map(\.rawValue) + RotationIntervalUnit.allCases.map(\.rawValue)
            + WallpaperScalingMode.allCases.map(\.rawValue) + SceneEffect.allCases.map(\.rawValue)
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let table = try strings(language)
            for key in keys { XCTAssertNotNil(table[key], "\(language): \(key)") }
            for key in ["Open Login Items…", "macOS needs your approval before Aether Engine can open at login.",
                        "Import Wallpaper Folder…", "Day starts", "Night starts"] {
                XCTAssertNotNil(table[key], "\(language): \(key)")
            }
        }
        XCTAssertEqual(Set(try strings("de").keys), Set(try strings("ar").keys))
    }

    func testGermanUsesOneWordForPlaylistsAndTrials() throws {
        let german = try strings("de")
        XCTAssertFalse(german.values.contains { $0.contains("Wiedergabeliste") }, "Playlists and Wiedergabelisten were mixed")
        XCTAssertEqual(german["Playlists"], "Playlists")
        XCTAssertFalse(german["Trial ended; previous wallpaper restored"]?.hasPrefix("Test ") ?? true)
    }

    func testNoShippedTextNamesAnotherWallpaperProduct() throws {
        let names = ["Wallpaper Engine", "Steam", "Workshop"]
        let folder = repositoryRoot.appendingPathComponent("Sources/Aether")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        for file in files where ["strings", "swift"].contains(file.pathExtension) {
            let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
            for line in lines where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                for name in names where line.contains(name) && (file.pathExtension == "strings" || line.contains("\"")) {
                    XCTFail("\(file.lastPathComponent): \(name) in \(line)")
                }
            }
        }
    }

    func testFolderImportAlsoTakesLooseVideos() throws {
        let root = try temporaryFolder()
        try Data([0]).write(to: root.appendingPathComponent("b.mp4"))
        try Data([0]).write(to: root.appendingPathComponent("a.mov"))
        try Data([0]).write(to: root.appendingPathComponent("notes.txt"))
        let item = root.appendingPathComponent("123")
        try FileManager.default.createDirectory(at: item, withIntermediateDirectories: true)
        try Data(#"{"type":"video","file":"loop.mp4","title":"Loop"}"#.utf8).write(to: item.appendingPathComponent("project.json"))
        try Data([0]).write(to: item.appendingPathComponent("loop.mp4"))
        let scan = WallpaperEngineImport.scan(folder: root)
        XCTAssertEqual(scan.items.map(\.url.lastPathComponent), ["a.mov", "b.mp4", "loop.mp4"])
        XCTAssertEqual(scan.items.map(\.title), [nil, nil, "Loop"])
        XCTAssertEqual(scan.skipped, 0)
    }

    // MARK: Memory (#43)

    func testDepthTextureIsCappedAt2048Pixels() {
        XCTAssertLessThanOrEqual(MetalSceneView.depthTextureMaximum, 2048)
    }

    func testSmallStillIsDecodedOnceAsABitmap() throws {
        let url = try temporaryFolder().appendingPathComponent("small.png")
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 32, bitsPerSample: 8,
                                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
        let image = try XCTUnwrap(WallpaperEngine.desktopPicture(url, pixelLimit: nil))
        let bitmap = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
        XCTAssertEqual(bitmap.pixelsWide, 64)
        XCTAssertEqual(bitmap.pixelsHigh, 32)
        XCTAssertNotNil(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
    }

    // MARK: Polish (#45)

    func testOwnImportsAreNotCreditedToLocal() {
        var own = Wallpaper.samples[0]
        own.remoteAsset = nil
        own.contentOrigin = .personal
        own.sourceURL = URL(fileURLWithPath: "/tmp/own.png")
        XCTAssertEqual(own.displayAuthor, "Local")
        XCTAssertNil(own.creditedAuthor, "the card says Your import instead of By Local")
        var catalog = Wallpaper.samples[0]
        catalog.contentOrigin = .catalog
        catalog.author = "Partner Studio"
        XCTAssertEqual(catalog.creditedAuthor, "Partner Studio")
    }

    func testDiagnosticsNeverIncludeDisplayNames() {
        let text = "Status: Applied to Built-in Retina Display\nApplied to Studio Display (2)"
        let clean = DiagnosticsService.redactDisplayNames(text, names: ["Built-in Retina Display", "Studio Display", "Studio Display (2)"])
        XCTAssertFalse(clean.contains("Retina"))
        XCTAssertFalse(clean.contains("Studio"))
        XCTAssertEqual(clean, "Status: Applied to a display\nApplied to a display")
    }

    func testWindowTabsAreTurnedOff() {
        AppLifecycleDelegate().applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))
        XCTAssertFalse(NSWindow.allowsAutomaticWindowTabbing)
    }

    func testANewLaunchStartsOnDiscover() {
        XCTAssertEqual(SidebarSection.launchSection, .discover)
    }

    func testFailedCatalogCheckIsRetriedWithinMinutes() {
        // QA of 0.65.0: after a login launch before Wi-Fi was up, "Can't check for new wallpapers"
        // stayed for 6 hours. A failed check is now tried again after 30 s, 2 min, 10 min, then every 30 min.
        XCTAssertEqual(AppServices.nextCatalogCheck(afterFailures: 0), .seconds(6 * 3600))
        XCTAssertEqual(AppServices.nextCatalogCheck(afterFailures: 1), .seconds(30))
        XCTAssertEqual(AppServices.nextCatalogCheck(afterFailures: 2), .seconds(120))
        XCTAssertEqual(AppServices.nextCatalogCheck(afterFailures: 3), .seconds(600))
        XCTAssertEqual(AppServices.nextCatalogCheck(afterFailures: 4), .seconds(1800))
        XCTAssertEqual(AppServices.nextCatalogCheck(afterFailures: 50), .seconds(1800))
    }

    func testPauseReasonsAreTranslated() throws {
        // QA of 0.65.0 in Arabic: the status said "متوقفة مؤقتًا: battery power".
        let reasons = ["manual pause", "display sleep", "Reduce Motion", "thermal protection",
                       "Low Power Mode", "battery power", "a full-screen application", "an app you chose"]
        let source = try String(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/Models/PlaybackPolicy.swift"), encoding: .utf8)
        for language in ["ar", "de", "es", "fr", "ja", "tr"] {
            let table = try strings(language)
            for reason in reasons {
                XCTAssertNotNil(table[reason], "\(reason) in \(language)")
                XCTAssertTrue(source.contains("String(localized: \"\(reason)\")"), reason)
            }
        }
    }

    func testNeonWallpapersCountAsVivid() throws {
        let library = WallpaperLibrary(storageDirectory: try temporaryFolder(), catalogKeys: InMemoryCatalogKeyStore())
        library.searchText = "neon"
        let found = library.filtered
        XCTAssertFalse(found.isEmpty)
        XCTAssertTrue(found.allSatisfy { WallpaperMood.moods(of: $0).contains(.vivid) },
                      "neon with the Vivid mood must not come back empty")
    }
}

// MARK: Test doubles

private final class FakeLoginItem: LoginItemService {
    var current: LoginItemStatus
    let registersAs: LoginItemStatus
    private(set) var registrations = 0

    init(status: LoginItemStatus = .notRegistered, registersAs: LoginItemStatus = .enabled) {
        current = status
        self.registersAs = registersAs
    }

    var status: LoginItemStatus { current }
    func register() throws { registrations += 1; current = registersAs }
    func unregister() throws { current = .notRegistered }
}

private final class FakeKeychain: CatalogKeychain, @unchecked Sendable {
    struct Added: Equatable { let data: Data; let dataProtection: Bool }
    var dataProtection: KeychainLookup
    var login: KeychainLookup
    private(set) var added: [Added] = []
    private(set) var reads = 0
    let loginItemsRemoved = 0

    init(dataProtection: KeychainLookup, login: KeychainLookup) {
        self.dataProtection = dataProtection
        self.login = login
    }

    func read(dataProtection useDataProtection: Bool) -> KeychainLookup {
        reads += 1
        return useDataProtection ? dataProtection : login
    }

    func add(_ key: Data, dataProtection useDataProtection: Bool) -> OSStatus {
        added.append(.init(data: key, dataProtection: useDataProtection))
        if useDataProtection { dataProtection = .found(key) } else { login = .found(key) }
        return errSecSuccess
    }
}
