import AppKit
import XCTest
@testable import Aether

final class Release057Tests: XCTestCase {
    // MARK: Settings storage
    func testLivingSceneSettingsRoundTripAndTolerateMissingKeys() throws {
        let defaults = UserDefaults(suiteName: "Release057Tests.\(UUID().uuidString)")!
        XCTAssertEqual(LivingSceneSettings.load(from: defaults), LivingSceneSettings())
        var settings = LivingSceneSettings()
        settings.depthStrength = 0.8
        settings.trailStyle = .ember
        settings.clock.isEnabled = true
        settings.clock.placement = .bottomRight
        settings.save(to: defaults)
        XCTAssertEqual(LivingSceneSettings.load(from: defaults), settings)

        // An older or partial value keeps the defaults for anything it lacks.
        defaults.set(Data(#"{"trailEnabled":false,"clock":{"isEnabled":true}}"#.utf8), forKey: LivingSceneSettings.storageKey)
        let partial = LivingSceneSettings.load(from: defaults)
        XCTAssertFalse(partial.trailEnabled)
        XCTAssertTrue(partial.depthEnabled)
        XCTAssertTrue(partial.clock.isEnabled)
        XCTAssertEqual(partial.clock.style, .thin)

        defaults.set(Data("not json".utf8), forKey: LivingSceneSettings.storageKey)
        XCTAssertEqual(LivingSceneSettings.load(from: defaults), LivingSceneSettings())
    }

    func testRendererIsOnlyNeededWhenAFeatureIsOn() {
        var settings = LivingSceneSettings()
        settings.depthEnabled = false
        settings.trailEnabled = false
        settings.clock.isEnabled = false
        settings.clickRipples = false
        XCTAssertFalse(settings.needsRenderer)
        settings.clock.isEnabled = true
        XCTAssertTrue(settings.needsRenderer)
    }

    func testStrengthAndSizeAreClamped() {
        var settings = LivingSceneSettings()
        // Depth strength is fixed so edges never stretch, whatever an older setting says.
        settings.depthStrength = .nan
        XCTAssertEqual(settings.safeDepthStrength, LivingSceneSettings.fixedDepthStrength)
        settings.depthStrength = 7
        XCTAssertEqual(settings.safeDepthStrength, LivingSceneSettings.fixedDepthStrength)
        settings.clock.size = 0.01
        XCTAssertEqual(settings.clock.safeSize, 0.5)
    }

    func testDepthCanBeSwitchedOffPerWallpaper() {
        let defaults = UserDefaults(suiteName: "Release057Tests.\(UUID().uuidString)")!
        let id = UUID()
        XCTAssertFalse(LivingSceneSettings.depthDisabledIDs(in: defaults).contains(id))
        LivingSceneSettings.setDepth(false, for: id, in: defaults)
        XCTAssertTrue(LivingSceneSettings.depthDisabledIDs(in: defaults).contains(id))
        LivingSceneSettings.setDepth(true, for: id, in: defaults)
        XCTAssertTrue(LivingSceneSettings.depthDisabledIDs(in: defaults).isEmpty)
    }

    // MARK: Pointer motion
    func testTiltEasesTowardThePointerAndSettles() {
        var tilt = TiltFollower()
        tilt.target = SIMD2(1, -1)
        XCTAssertTrue(tilt.step(dt: 1 / 60))
        XCTAssertGreaterThan(tilt.current.x, 0)
        XCTAssertLessThan(tilt.current.x, 1)
        for _ in 0..<600 { tilt.step(dt: 1 / 60) }
        XCTAssertEqual(tilt.current, tilt.target)
        XCTAssertFalse(tilt.isMoving)
        // A stall never overshoots.
        tilt.target = .zero
        tilt.step(dt: 30)
        XCTAssertLessThanOrEqual(abs(tilt.current.x), 1)
    }

    func testPointerIsNormalizedAndClamped() {
        XCTAssertEqual(TiltFollower.normalized(x: 50, y: 50, width: 100, height: 100), SIMD2(0, 0))
        XCTAssertEqual(TiltFollower.normalized(x: 400, y: -20, width: 100, height: 100), SIMD2(1, -1))
        XCTAssertEqual(TiltFollower.normalized(x: 1, y: 1, width: 0, height: 100), .zero)
    }

    func testTrailKeepsRecentPointsAndBuildsAStrip() {
        var trail = CursorTrail()
        trail.add(SIMD2(10, 10), at: 0)
        trail.add(SIMD2(10.5, 10), at: 0.01) // jitter is ignored
        XCTAssertEqual(trail.points.count, 1)
        trail.add(SIMD2(200, 10), at: 0.02) // a flick is filled in
        XCTAssertGreaterThan(trail.points.count, 2)
        let strip = trail.stripVertices(now: 0.02, drawable: SIMD2(400, 400), width: 6)
        XCTAssertEqual(strip.count, trail.points.count * 2)
        XCTAssertTrue(strip.allSatisfy { abs($0.x) <= 1.1 && abs($0.y) <= 1.1 && abs($0.z) == 1 })
        trail.prune(now: 5)
        XCTAssertFalse(trail.isAlive)
        for index in 0..<200 { trail.add(SIMD2(Float(index * 5), 0), at: Double(index) * 0.001) }
        XCTAssertLessThanOrEqual(trail.points.count, trail.maximumPoints)
    }

    func testSparksFollowFastMovementAndFadeOut() {
        var sparks = SparkField()
        sparks.emit(at: SIMD2(100, 100), pointerVelocity: .zero, scale: 2, dt: 1 / 60)
        XCTAssertFalse(sparks.isAlive, "a resting pointer sheds nothing")
        for _ in 0..<30 { sparks.emit(at: SIMD2(100, 100), pointerVelocity: SIMD2(4000, 0), scale: 2, dt: 1 / 60) }
        XCTAssertTrue(sparks.isAlive)
        XCTAssertLessThanOrEqual(sparks.sparks.count, sparks.maximum)
        XCTAssertEqual(sparks.vertices(drawable: SIMD2(400, 400)).count, sparks.sparks.count * 2)
        for _ in 0..<120 { sparks.update(dt: 1 / 60) }
        XCTAssertFalse(sparks.isAlive)
    }

    // MARK: Clock
    func testClockFollowsTheLocaleAndHourCycle() {
        let date = Date(timeIntervalSince1970: 1_764_800_000) // Wed 3 Dec 2025 22:13:20 UTC
        let utc = TimeZone(identifier: "UTC")!
        var settings = ClockSettings()
        settings.showsDate = true
        let german = ClockFace.lines(for: date, settings: settings, locale: Locale(identifier: "de_DE"), timeZone: utc)
        XCTAssertEqual(german.time, "22:13")
        XCTAssertTrue(german.date?.contains("Dezember") == true, german.date ?? "")
        let american = ClockFace.lines(for: date, settings: settings, locale: Locale(identifier: "en_US"), timeZone: utc)
        XCTAssertTrue(american.time.contains("10:13"), american.time)
        settings.showsSeconds = true
        settings.showsDate = false
        let withSeconds = ClockFace.lines(for: date, settings: settings, locale: Locale(identifier: "de_DE"), timeZone: utc)
        XCTAssertEqual(withSeconds.time, "22:13:20")
        XCTAssertNil(withSeconds.date)
    }

    func testClockStaysClearOfTheMenuBarAndDock() {
        let view = CGSize(width: 1000, height: 600)
        let clock = CGSize(width: 200, height: 100)
        let insets = NSEdgeInsets(top: 30, left: 0, bottom: 70, right: 0)
        for placement in ClockPlacement.allCases {
            let rect = ClockFace.frame(for: placement, clockSize: clock, viewSize: view, insets: insets)
            XCTAssertGreaterThanOrEqual(rect.minY * view.height, 30, "\(placement)")
            XCTAssertLessThanOrEqual(rect.maxY * view.height, 600 - 70, "\(placement)")
            XCTAssertGreaterThanOrEqual(rect.minX, 0)
            XCTAssertLessThanOrEqual(rect.maxX, 1)
        }
        XCTAssertEqual(ClockFace.alignment(for: .bottomLeft), .leading)
        XCTAssertEqual(ClockFace.alignment(for: .topRight), .trailing)
    }

    @MainActor
    func testClockRendersAnImage() throws {
        let lines = ClockFace.Lines(time: "9:41", date: "Thursday 3 December")
        for style in ClockStyle.allCases {
            var settings = ClockSettings()
            settings.style = style
            let (image, size) = try XCTUnwrap(ClockFace.render(lines, settings: settings, pointHeight: 900, scale: 2))
            XCTAssertGreaterThan(image.width, 0)
            XCTAssertEqual(CGFloat(image.width), (size.width * 2).rounded(.down), accuracy: 1)
        }
    }

    func testReleaseNotesLinkOpensTheVersionEntry() {
        XCTAssertEqual(AetherLinks.releaseNotes(for: "0.57").absoluteString, "https://aetherart.app/changelog.html#v0.57")
        XCTAssertEqual(AetherLinks.releaseNotes(for: "").absoluteString, "https://aetherart.app/changelog.html")
        XCTAssertEqual(AetherLinks.releaseNotes(for: "0.57 <x>").absoluteString, "https://aetherart.app/changelog.html#v0.57")
    }

    // MARK: Depth maps
    func testDepthNormalizationIgnoresOutliersAndRejectsFlatOrBrokenInput() throws {
        var values = (0..<100).map { Float($0) }
        values[0] = -10_000 // outlier
        let image = try XCTUnwrap(DepthMapService.normalizedGray(values, width: 10, height: 10))
        XCTAssertEqual(image.width, 10)
        XCTAssertNil(DepthMapService.normalizedGray([Float](repeating: 3, count: 100), width: 10, height: 10))
        XCTAssertNil(DepthMapService.normalizedGray([1, .nan, 3, 4], width: 2, height: 2))
        XCTAssertNil(DepthMapService.normalizedGray([1, 2, 3], width: 2, height: 2))
    }

    func testHalfPrecisionDepthValuesConvertExactly() {
        XCTAssertEqual(DepthMapService.halfToFloat(0x3C00), 1)
        XCTAssertEqual(DepthMapService.halfToFloat(0xC000), -2)
        XCTAssertEqual(DepthMapService.halfToFloat(0x3800), 0.5)
        XCTAssertEqual(DepthMapService.halfToFloat(0x0000), 0)
        XCTAssertEqual(DepthMapService.halfToFloat(0x0001), Float(1) / 16_777_216)
        XCTAssertTrue(DepthMapService.halfToFloat(0x7C00).isInfinite)
    }

    func testGradientFallbackIsNearAtTheBottom() throws {
        let image = try XCTUnwrap(DepthMapService.gradient(width: 4, height: 8))
        let data = try XCTUnwrap(image.dataProvider?.data as Data?)
        XCTAssertLessThan(data[0], data[data.count - 1])
    }

    func testDepthCacheKeyChangesWithTheFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("depth-\(UUID().uuidString).png")
        try Data([1, 2, 3]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let first = try XCTUnwrap(DepthMapService.cacheKey(for: url))
        XCTAssertEqual(first, DepthMapService.cacheKey(for: url))
        try Data([1, 2, 3, 4]).write(to: url)
        XCTAssertNotEqual(first, DepthMapService.cacheKey(for: url))
        XCTAssertNil(DepthMapService.cacheKey(for: URL(fileURLWithPath: "/nonexistent/file.png")))
    }

    func testBundledDepthModelIsPackagedAndLicensed() throws {
        let model = try XCTUnwrap(AppResources.url(forResource: DepthMapService.modelResourceName,
                                                   withExtension: DepthMapService.modelResourceExtension))
        XCTAssertTrue(FileManager.default.fileExists(atPath: model.appendingPathComponent("Manifest.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: model.appendingPathComponent("Data/com.apple.CoreML/weights/weight.bin").path))
    }

    // MARK: 0.60
    func testShuffleSkipsRecentPicksAndTheCurrentWallpaper() {
        let pool = (0..<12).map { index in
            Wallpaper(title: "W\(index)", collection: "Test", category: .abstract, kind: .staticImage,
                      palette: .init(primary: "000000", secondary: "111111", accent: "222222"), variants: [])
        }
        var memory = ShuffleMemory()
        var picked: [UUID] = []
        for _ in 0..<6 {
            guard let next = memory.pick(from: pool, current: picked.last) else { return XCTFail("no pick") }
            XCTAssertFalse(picked.contains(next.id), "a recent wallpaper came back too soon")
            picked.append(next.id)
        }
        // A two-item playlist still alternates instead of getting stuck.
        var small = ShuffleMemory()
        let pair = Array(pool.prefix(2))
        let first = small.pick(from: pair, current: nil)
        let second = small.pick(from: pair, current: first?.id)
        XCTAssertNotEqual(first?.id, second?.id)
        XCTAssertNil(small.pick(from: [], current: nil))
    }

    func testReviewPromptWaitsForRealUse() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(ReviewPrompt.shouldPrompt(applies: 3, firstUse: start, now: start.addingTimeInterval(10 * 86_400), promptedVersion: nil, version: "0.60"))
        XCTAssertFalse(ReviewPrompt.shouldPrompt(applies: 9, firstUse: start, now: start.addingTimeInterval(86_400), promptedVersion: nil, version: "0.60"))
        XCTAssertTrue(ReviewPrompt.shouldPrompt(applies: 6, firstUse: start, now: start.addingTimeInterval(4 * 86_400), promptedVersion: "0.59", version: "0.60"))
        XCTAssertFalse(ReviewPrompt.shouldPrompt(applies: 6, firstUse: start, now: start.addingTimeInterval(4 * 86_400), promptedVersion: "0.60", version: "0.60"))
    }

    func testLastSectionRoundTrips() {
        let sections: [SidebarSection] = [.discover, .newContent, .community, .favorites, .downloaded, .library,
                                          .studio, .automation, .history, .category(.anime)]
        for section in sections {
            XCTAssertEqual(section.storageKey.flatMap(SidebarSection.init(storageKey:)), section)
        }
        XCTAssertNil(SidebarSection.author("Someone").storageKey)
        XCTAssertNil(SidebarSection(storageKey: "category:nope"))
        XCTAssertEqual(SidebarSection.downloaded.navGroup, .discover)
        XCTAssertTrue(SidebarSection.downloaded.isGallery)
    }

    func testAtmosphereEffectsHaveDistinctShaderSlots() {
        let kinds = SceneLayerKind.allCases
        XCTAssertEqual(kinds.count, 15, "14 effects plus the sound visualiser (0.63.3)")
        XCTAssertEqual(Set(kinds.map(\.shaderIndex)).count, kinds.count)
        XCTAssertFalse(kinds.contains(.glow))
    }

    func testPointerLightIsOffByDefaultAndNeedsTheRenderer() throws {
        var settings = LivingSceneSettings()
        XCTAssertFalse(settings.pointerLight)
        settings.depthEnabled = false; settings.trailEnabled = false; settings.clock.isEnabled = false
        settings.clickRipples = false
        XCTAssertFalse(settings.needsRenderer)
        settings.pointerLight = true
        XCTAssertTrue(settings.needsRenderer)
        let decoded = try JSONDecoder().decode(LivingSceneSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(decoded.pointerLight)
    }
}
