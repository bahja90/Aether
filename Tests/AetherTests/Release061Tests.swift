import AppKit
import XCTest
@testable import Aether

final class Release061Tests: XCTestCase {
    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-061-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    // MARK: Time of day

    func testDawnAndDuskOnlyCountWhenTheyHaveAWallpaper() {
        var profile = DayNightProfile()
        profile.dayMinute = 8 * 60
        profile.nightMinute = 20 * 60
        profile.dawnMinute = 6 * 60
        profile.duskMinute = 18 * 60
        // No dawn or dusk wallpaper yet: only day and night.
        XCTAssertEqual(profile.phase(at: 7 * 60), .night)
        XCTAssertEqual(profile.phase(at: 19 * 60), .day)
        profile.dawnWallpaperID = UUID()
        profile.duskWallpaperID = UUID()
        XCTAssertEqual(profile.phase(at: 5 * 60), .night)
        XCTAssertEqual(profile.phase(at: 6 * 60), .dawn)
        XCTAssertEqual(profile.phase(at: 7 * 60 + 59), .dawn)
        XCTAssertEqual(profile.phase(at: 12 * 60), .day)
        XCTAssertEqual(profile.phase(at: 18 * 60 + 30), .dusk)
        XCTAssertEqual(profile.phase(at: 23 * 60), .night)
        XCTAssertNil(profile.playlistID(for: .dawn))
    }

    func testTimeOfDayWrapsPastMidnightAndOldProfilesStillDecode() throws {
        var profile = DayNightProfile()
        profile.dayMinute = 9 * 60
        profile.nightMinute = 1 * 60 // night starts at 1:00 after midnight
        XCTAssertEqual(profile.phase(at: 0), .day)
        XCTAssertEqual(profile.phase(at: 2 * 60), .night)
        XCTAssertEqual(profile.phase(at: 10 * 60), .day)
        let old = Data(#"{"isEnabled":true,"dayMinute":420,"nightMinute":1140}"#.utf8)
        let decoded = try JSONDecoder().decode(DayNightProfile.self, from: old)
        XCTAssertNil(decoded.dawnWallpaperID)
        XCTAssertEqual(decoded.phase(at: 12 * 60), .day)
    }

    // MARK: Colour search

    func testColourFamiliesFromPaletteHex() {
        XCTAssertEqual(ColorFamily.family(hex: "E03A2E"), .red)
        XCTAssertEqual(ColorFamily.family(hex: "2F6BF0"), .blue)
        XCTAssertEqual(ColorFamily.family(hex: "6A2FD0"), .purple)
        XCTAssertEqual(ColorFamily.family(hex: "0A0A0C"), .dark)
        XCTAssertEqual(ColorFamily.family(hex: "F4F4F2"), .light)
        XCTAssertNil(ColorFamily.family(hex: "808080"), "mid grey has no family")
        XCTAssertNil(ColorFamily.family(hex: "zz"))
        XCTAssertEqual(ColorFamily.matching("Blue"), .blue)
        XCTAssertEqual(ColorFamily.matching(" purple "), .purple)
        XCTAssertNil(ColorFamily.matching("mountain"))
        let palette = WallpaperPalette(primary: "152A32", secondary: "318B83", accent: "DDEBE8")
        XCTAssertTrue(ColorFamily.families(of: palette).contains(.teal))
    }

    // MARK: Scene packages

    func testSceneRoundTripKeepsEffectsAndClock() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let media = folder.appendingPathComponent("Aurora Peaks!.png")
        try Data(repeating: 7, count: 300_000).write(to: media)
        var clock = ClockSettings()
        clock.isEnabled = true
        clock.style = .serif
        clock.color = .sunset
        clock.showsGreeting = true
        clock.greetingName = "Mohamed"
        let manifest = SceneManifest(title: "Aurora Peaks", author: "Mo", authorURL: "https://example.com",
                                     kind: .staticImage, layers: [SceneLayer(kind: .snow), SceneLayer(kind: .ripple)],
                                     clock: clock, depth: true, files: [], createdWith: "test")
        let archive = folder.appendingPathComponent("scene.aetherscene")
        try SceneArchive.write(manifest: manifest, media: media, preview: Data(repeating: 1, count: 100), to: archive)

        let read = try SceneArchive.readManifest(from: archive)
        XCTAssertEqual(read.title, "Aurora Peaks")
        XCTAssertEqual(read.files.map(\.role), ["media", "preview"])
        // 0.64.16: no personal data in a shared Scene, neither the file name nor the greeting name.
        XCTAssertEqual(read.files.first?.name, "media.png")
        XCTAssertEqual(read.clock?.greetingName, "")
        let extracted = try SceneArchive.extract(archive, to: folder.appendingPathComponent("out"))
        XCTAssertEqual(try Data(contentsOf: extracted.media), try Data(contentsOf: media))
        var sharedClock = clock
        sharedClock.greetingName = ""
        XCTAssertEqual(extracted.manifest.clock, sharedClock)
        XCTAssertEqual(extracted.manifest.layers.map(\.kind), [.snow, .ripple])
        XCTAssertNotNil(extracted.preview)
    }

    func testDamagedOrForeignScenesAreRefused() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let media = folder.appendingPathComponent("still.jpg")
        try Data(repeating: 3, count: 5000).write(to: media)
        let manifest = SceneManifest(title: "T", author: "", authorURL: nil, kind: .staticImage, layers: [],
                                     clock: nil, depth: false, files: [], createdWith: "test")
        let archive = folder.appendingPathComponent("a.aetherscene")
        try SceneArchive.write(manifest: manifest, media: media, preview: nil, to: archive)

        // Flip one byte of the picture: the checksum no longer matches.
        var bytes = try Data(contentsOf: archive)
        bytes[bytes.count - 10] ^= 0xFF
        let damaged = folder.appendingPathComponent("damaged.aetherscene")
        try bytes.write(to: damaged)
        XCTAssertThrowsError(try SceneArchive.extract(damaged, to: folder.appendingPathComponent("x")))

        let foreign = folder.appendingPathComponent("foreign.aetherscene")
        try Data("PK\u{3}\u{4} not a scene at all".utf8).write(to: foreign)
        XCTAssertThrowsError(try SceneArchive.readManifest(from: foreign)) { error in
            XCTAssertEqual(error as? SceneArchiveError, .notAScene)
        }

        // Code or unknown files are never accepted, whatever the package says.
        var script = manifest
        script.files = [.init(role: "media", name: "run.js", byteCount: 10, sha256: String(repeating: "a", count: 64))]
        XCTAssertThrowsError(try SceneArchive.validate(script))
        var extra = manifest
        extra.files = [.init(role: "media", name: "a.png", byteCount: 10, sha256: String(repeating: "a", count: 64)),
                       .init(role: "plugin", name: "b.png", byteCount: 10, sha256: String(repeating: "a", count: 64))]
        XCTAssertThrowsError(try SceneArchive.validate(extra))
        var sneaky = manifest
        sneaky.files = [.init(role: "media", name: "../x.png", byteCount: 10, sha256: String(repeating: "a", count: 64))]
        XCTAssertThrowsError(try SceneArchive.validate(sneaky))
    }

    // MARK: Duplicates

    func testDuplicateFinderMatchesIdenticalFilesOnly() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = folder.appendingPathComponent("a.png"), b = folder.appendingPathComponent("b.png"), c = folder.appendingPathComponent("c.png")
        let payload = Data((0..<3_000_000).map { UInt8($0 % 251) })
        try payload.write(to: a)
        try payload.write(to: b)
        try Data(payload.prefix(2_999_999)).write(to: c)
        XCTAssertEqual(DuplicateFinder.fingerprint(of: a), DuplicateFinder.fingerprint(of: b))
        XCTAssertNotEqual(DuplicateFinder.fingerprint(of: a), DuplicateFinder.fingerprint(of: c))

        func item(_ url: URL, _ day: Double) -> Wallpaper {
            var wallpaper = Wallpaper(title: url.lastPathComponent, collection: "My Wallpapers", category: .unspecified,
                                      kind: .staticImage, sourceURL: url, palette: WallpaperLibrary.placeholderPalette,
                                      variants: [], importedAt: Date(timeIntervalSince1970: day * 86_400), contentOrigin: .personal)
            wallpaper.tags = nil
            return wallpaper
        }
        let groups = DuplicateFinder.groups(in: [item(b, 2), item(a, 1), item(c, 3)])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.map(\.title), ["a.png", "b.png"], "the oldest copy comes first and is kept")
        XCTAssertEqual(DuplicateFinder.match(for: b, among: [item(a, 1), item(c, 3)])?.title, "a.png")
    }

    // MARK: Clocks

    func testClockSettingsDecodeOldValuesAndResolvePerWallpaper() throws {
        let old = try JSONDecoder().decode(ClockSettings.self, from: Data(#"{"isEnabled":true,"style":"Bold Aurora"}"#.utf8))
        XCTAssertNil(old.color)
        XCTAssertEqual(old.resolvedColor, .aurora, "Bold Aurora keeps its gradient")
        XCTAssertFalse(old.showsGreeting)

        var global = LivingSceneSettings()
        global.clock.isEnabled = true
        global.clock.placement = .top
        global.clockPlacementByDisplay = ["second": .bottomLeft]
        let id = UUID()
        var author = ClockSettings()
        author.style = .serif
        author.placement = .center
        var custom = ClockSettings()
        custom.isEnabled = true
        custom.style = .rounded
        custom.placement = .topRight

        XCTAssertEqual(global.resolved(for: id, displayID: "main", artistClockOff: []).clock.style, .thin)
        let withAuthor = global.resolved(for: id, displayID: "main", authorClock: author, artistClockOff: [])
        XCTAssertEqual(withAuthor.clock.style, .serif)
        XCTAssertTrue(withAuthor.clock.isEnabled, "the user's switch decides whether it shows")
        let mine = global.resolved(for: id, displayID: "main", authorClock: author, artistClockOff: [id])
        XCTAssertEqual(mine.clock.style, .thin, "Use My Clock replaces the artist's design with the one clock")
        XCTAssertEqual(global.resolved(for: id, displayID: "second", artistClockOff: []).clock.placement, .bottomLeft)
        global.clock.isEnabled = false
        XCTAssertFalse(global.resolved(for: id, displayID: "main", authorClock: author, artistClockOff: []).clock.isEnabled)
        _ = custom
    }

    func testGreetingFollowsTheHour() {
        XCTAssertEqual(ClockFace.greeting(hour: 8, name: ""), String(localized: "Good morning"))
        XCTAssertEqual(ClockFace.greeting(hour: 13, name: "  Sam "), String(localized: "Good afternoon") + ", Sam")
        XCTAssertEqual(ClockFace.greeting(hour: 19, name: ""), String(localized: "Good evening"))
        XCTAssertEqual(ClockFace.greeting(hour: 2, name: ""), String(localized: "Good night"))
        var settings = ClockSettings()
        settings.showsGreeting = true
        let utc = TimeZone(identifier: "UTC")!
        let lines = ClockFace.lines(for: Date(timeIntervalSince1970: 1_764_800_000), settings: settings,
                                    locale: Locale(identifier: "en_US"), timeZone: utc)
        XCTAssertEqual(lines.greeting, String(localized: "Good night"), "22:13 is night")
    }

    @MainActor
    func testEveryClockColourRenders() throws {
        let lines = ClockFace.Lines(time: "9:41", date: "Thursday", greeting: "Good morning")
        for color in ClockColor.allCases {
            var settings = ClockSettings()
            settings.color = color
            let (image, _) = try XCTUnwrap(ClockFace.render(lines, settings: settings, pointHeight: 800, scale: 2))
            XCTAssertGreaterThan(image.height, 0)
        }
    }

    func testBuiltInPresetsAreStable() {
        let first = ClockPreset.builtIn.map(\.id)
        XCTAssertEqual(first, ClockPreset.builtIn.map(\.id))
        XCTAssertEqual(Set(first).count, first.count)
        let defaults = UserDefaults(suiteName: "Release061Tests.\(UUID().uuidString)")!
        XCTAssertTrue(ClockPreset.saved(in: defaults).isEmpty)
        ClockPreset.save([ClockPreset(name: "Mine", clock: ClockSettings())], to: defaults)
        XCTAssertEqual(ClockPreset.saved(in: defaults).map(\.name), ["Mine"])
    }

    // MARK: Effects and playback

    func testNewEffectsHaveTheirOwnShaderSlotAndPictureEffectsAreMarked() {
        let indexes = SceneLayerKind.allCases.map(\.shaderIndex)
        XCTAssertEqual(Set(indexes).count, indexes.count)
        XCTAssertTrue(SceneLayerKind.ripple.needsPicture)
        XCTAssertTrue(SceneLayerKind.bloom.needsPicture)
        XCTAssertFalse(SceneLayerKind.snow.needsPicture)
        XCTAssertFalse(SceneLayerKind.lightning.needsPicture)
        for kind in SceneLayerKind.allCases { XCTAssertFalse(kind.summary.isEmpty) }
    }

    func testVideoOverlayFollowsItsSwitch() {
        var settings = LivingSceneSettings()
        settings.trailEnabled = true
        XCTAssertTrue(settings.needsVideoOverlay)
        settings.effectsOnVideos = false
        XCTAssertFalse(settings.needsVideoOverlay)
        let decoded = try? JSONDecoder().decode(LivingSceneSettings.self, from: Data(#"{"trailEnabled":true}"#.utf8))
        XCTAssertEqual(decoded?.effectsOnVideos, true)
        XCTAssertEqual(decoded?.lowerFrameRateOnBattery, true)
    }

    func testCoveredDesktopNeedsOneWindowOverAlmostAllOfIt() {
        let desktop = CGRect(x: 0, y: 25, width: 1000, height: 600)
        XCTAssertTrue(SystemStateMonitor.isCovered(desktop, by: [CGRect(x: 0, y: 25, width: 1000, height: 600)]))
        XCTAssertTrue(SystemStateMonitor.isCovered(desktop, by: [CGRect(x: -5, y: 20, width: 1010, height: 610)]))
        XCTAssertFalse(SystemStateMonitor.isCovered(desktop, by: [CGRect(x: 0, y: 25, width: 500, height: 600),
                                                                  CGRect(x: 500, y: 25, width: 500, height: 600)]),
                       "two half windows still leave gaps in practice; only one big window counts")
        XCTAssertFalse(SystemStateMonitor.isCovered(desktop, by: [CGRect(x: 100, y: 100, width: 600, height: 400)]))
        XCTAssertFalse(SystemStateMonitor.isCovered(.zero, by: [desktop]))
    }

    func testTransitionsAndScreenSaverSettings() {
        for style in WallpaperTransition.allCases { XCTAssertGreaterThan(style.duration, 0) }
        var idle = IdleScreenSettings()
        XCTAssertFalse(idle.isEnabled, "screen saver mode is off until the user turns it on")
        idle.minutes = 7
        XCTAssertEqual(idle.safeMinutes, 5)
        idle.minutes = 15
        XCTAssertEqual(idle.safeMinutes, 15)
    }

    func testDraggedCardsCarryOnlyAnID() {
        let id = UUID()
        XCTAssertEqual(WallpaperDrag.id(from: WallpaperDrag.payload(for: id)), id)
        XCTAssertNil(WallpaperDrag.id(from: "file:///Users/me/Desktop/x.png"))
        XCTAssertNil(WallpaperDrag.id(from: "aether-wallpaper:not-a-uuid"))
    }

    // MARK: Backup and sync helpers

    @MainActor
    func testBackupKeepsSettingsButNotThisMacsIdentity() throws {
        let defaults = UserDefaults(suiteName: "Release061Tests.\(UUID().uuidString)")!
        defaults.set("abc", forKey: "Aether.CommunityID")
        defaults.set(true, forKey: "Aether.Muted")
        defaults.set("x", forKey: "Other.App")
        let preferences = BackupService.preferences(from: defaults)
        XCTAssertNotNil(preferences["Aether.Muted"])
        XCTAssertNil(preferences["Aether.CommunityID"])
        XCTAssertNil(preferences["Other.App"])

        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = WallpaperLibrary(storageDirectory: folder)
        let automation = AutomationManager(storageDirectory: folder)
        automation.createPlaylist(name: "Evening", wallpaperIDs: [UUID()], intervalMinutes: 30, shuffles: true)
        let data = try BackupService.makeBackup(library: library, automation: automation, defaults: defaults)
        let summary = try BackupService.summary(of: data)
        XCTAssertEqual(summary.playlists, 1)
        XCTAssertGreaterThan(summary.settings, 0)
        XCTAssertThrowsError(try BackupService.summary(of: Data("hello".utf8)))
    }

    @MainActor
    func testRestoredPlaylistsForgetDisplaysThisMacDoesNotHave() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let automation = AutomationManager(storageDirectory: folder)
        let mine = WallpaperPlaylist(name: "Here", wallpaperIDs: [UUID()], displayID: "known")
        let theirs = WallpaperPlaylist(name: "There", wallpaperIDs: [UUID()], displayID: "elsewhere")
        automation.replacePlaylists([mine, theirs], knownDisplayIDs: ["known"])
        XCTAssertEqual(automation.playlists.first { $0.name == "Here" }?.displayID, "known")
        XCTAssertNil(automation.playlists.first { $0.name == "There" }?.displayID)
    }

    // MARK: Languages

    func testNewLanguagesLoadAndKeepFormatSpecifiers() throws {
        let specifier = try NSRegularExpression(pattern: "%(lld|@|lf|d)")
        func specs(_ s: String) -> [String] {
            specifier.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { (s as NSString).substring(with: $0.range) }.sorted()
        }
        for language in ["fr", "es", "tr", "ja"] {
            let url = try XCTUnwrap(AppResources.url(forResource: "Localizable", withExtension: "strings",
                                                     subdirectory: "\(language).lproj"), "\(language) strings missing")
            let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], "\(language) unreadable")
            XCTAssertGreaterThan(table.count, 700, language)
            for (key, value) in table {
                XCTAssertFalse(value.isEmpty, "\(language): \(key)")
                XCTAssertEqual(specs(key), specs(value), "\(language): \(key)")
            }
        }
    }

    func testCatalogScenesSkipUnknownEffectsInsteadOfBreakingTheCatalog() throws {
        let json = #"""
        {"layers":[{"id":"6C1F6D0E-8E38-4B8B-9F59-3F1C2B3C4D5E","kind":"Snow","isEnabled":true,"intensity":0.5,"speed":1,"reactsToAudio":false},
                   {"id":"7C1F6D0E-8E38-4B8B-9F59-3F1C2B3C4D5E","kind":"Future Effect","isEnabled":true,"intensity":0.5,"speed":1,"reactsToAudio":false}],
         "clock":{"isEnabled":true,"style":"Editorial","color":"Gold"}}
        """#
        let scene = try JSONDecoder().decode(CatalogScene.self, from: Data(json.utf8))
        XCTAssertEqual(scene.layers.map(\.kind), [.snow])
        XCTAssertEqual(scene.clock?.style, .serif)
        XCTAssertEqual(scene.clock?.color, .gold)
        var item = Wallpaper.samples[1]
        XCTAssertFalse(item.isScene)
        item.scene = scene
        XCTAssertTrue(item.isScene)
        XCTAssertEqual(item.effectiveSceneLayers.map(\.kind), [.snow])
        XCTAssertEqual(item.authorClock?.style, .serif)
        let roundTrip = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(item))
        XCTAssertEqual(roundTrip.scene, scene)
    }
}

