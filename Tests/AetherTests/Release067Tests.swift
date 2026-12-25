import AppKit
import CoreGraphics
import XCTest
@testable import Aether

/// 0.67 (90): effects that move with the Mac's sound, water rings on a click, colours per wallpaper,
/// rules for apps and saved setups (ADR 0019).
@MainActor
final class Release067Tests: XCTestCase {
    private let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private var folder: URL!
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("Release067-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        suite = "Release067Tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
        defaults.removePersistentDomain(forName: suite)
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: repositoryRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private func assignment(_ display: String, _ wallpaper: UUID = UUID(), rate: Float = 1) -> DisplayAssignment {
        DisplayAssignment(displayID: display, wallpaperID: wallpaper, scalingMode: .fill, playbackRate: rate)
    }

    // MARK: Colours

    func testNeutralLookLeavesColoursAlone() {
        XCTAssertTrue(ColorLook().isNeutral)
        for (row, neutral) in zip(ColorLook().matrix, ColorLook.neutralMatrix) {
            for index in 0..<4 { XCTAssertEqual(row[index], neutral[index], accuracy: 0.001) }
        }
        XCTAssertEqual(ColorLook.presets.first?.name, "Original")
        XCTAssertEqual(ColorLook.presets.first?.look.isNeutral, true)
        XCTAssertEqual(ColorLook.presets.filter(\.look.isNeutral).count, 1)
        XCTAssertEqual(Set(ColorLook.presets.map(\.name)).count, ColorLook.presets.count)
    }

    func testGreysStayGreyWhenOnlyHueOrSaturationChanges() {
        for look in [ColorLook(hue: 0.5), ColorLook(hue: -1), ColorLook(saturation: -1), ColorLook(saturation: 1)] {
            let result = look.apply(to: SIMD3(repeating: 0.5))
            for index in 0..<3 { XCTAssertEqual(result[index], 0.5, accuracy: 0.01, "\(look)") }
        }
        let red = ColorLook(saturation: -1).apply(to: SIMD3(1, 0, 0))
        XCTAssertEqual(red.x, red.y, accuracy: 0.001)
        XCTAssertEqual(red.y, red.z, accuracy: 0.001)
    }

    func testLightAndDarkStayApartAtTheExtremes() {
        let ends: [Double] = [-1, 0, 1]
        for brightness in ends { for contrast in ends { for saturation in ends { for warmth in ends { for hue in ends {
            let look = ColorLook(brightness: brightness, contrast: contrast, saturation: saturation, warmth: warmth, hue: hue)
            let light = look.apply(to: SIMD3(repeating: 1)), dark = look.apply(to: SIMD3(repeating: 0.2))
            let difference = (0..<3).map { light[$0] - dark[$0] }.max() ?? 0
            XCTAssertGreaterThan(difference, 0.15, "\(look)")
        } } } } }
    }

    func testDamagedLooksAreReadSafely() throws {
        let look = try JSONDecoder().decode(ColorLook.self, from: Data(#"{"brightness":99,"contrast":"x","hue":-7,"new":1}"#.utf8))
        XCTAssertEqual(look, ColorLook(brightness: 1, hue: -1))
        XCTAssertEqual(ColorLook(brightness: .nan, contrast: .infinity), ColorLook())
        XCTAssertEqual(ColorLook(brightness: 0.501), ColorLook(brightness: 0.5))
    }

    func testLookIsSavedAndNeutralIsNotStored() throws {
        let keys = InMemoryCatalogKeyStore()
        let library = WallpaperLibrary(storageDirectory: folder, catalogKeys: keys)
        let item = try XCTUnwrap(library.wallpapers.first)
        let look = ColorLook(contrast: 0.2, warmth: 0.5)
        library.setColorLook(look, for: item)
        XCTAssertEqual(library.wallpaper(id: item.id)?.activeLook, look)
        XCTAssertEqual(library.colorLooksByID, [item.id.uuidString: look])

        let automation = AutomationManager(storageDirectory: folder)
        let backup = try BackupService.makeBackup(library: library, automation: automation, defaults: defaults)
        library.setColorLook(ColorLook(), for: item)
        XCTAssertNil(library.wallpaper(id: item.id)?.colorLook)
        XCTAssertTrue(library.colorLooksByID.isEmpty)
        let root = try XCTUnwrap(PropertyListSerialization.propertyList(from: backup, format: nil) as? [String: Any])
        let saved = try JSONDecoder().decode([String: ColorLook].self, from: XCTUnwrap(root["colorLooks"] as? Data))
        library.applyColorLooks(saved)
        XCTAssertEqual(library.wallpaper(id: item.id)?.activeLook, look, "a backup brings the colours back")
    }

    func testPictureFilterMatchesTheMatrix() throws {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.6, green: 0.3, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let picture = try XCTUnwrap(context.makeImage())
        for look in [ColorLook(brightness: -0.5), ColorLook(warmth: 0.8), ColorLook(contrast: 0.4, saturation: 0.5, hue: 0.3)] {
            let result = try XCTUnwrap(ColorLookFilter.apply(look, to: picture))
            // The stored sRGB values: `colorAt` labels them Generic RGB, so converting would change them.
            let colour = try XCTUnwrap(NSBitmapImageRep(cgImage: result).colorAt(x: 4, y: 4))
            let expected = look.apply(to: SIMD3(0.6, 0.3, 0.2))
            XCTAssertEqual(Float(colour.redComponent), expected.x, accuracy: 0.03, "\(look)")
            XCTAssertEqual(Float(colour.greenComponent), expected.y, accuracy: 0.03, "\(look)")
            XCTAssertEqual(Float(colour.blueComponent), expected.z, accuracy: 0.03, "\(look)")
        }
    }

    func testDesktopCopyChangesWithTheLook() {
        let id = UUID()
        let plain = DesktopStandIn.fileName(displayID: "A", wallpaperID: id, watermarked: true)
        let warm = DesktopStandIn.fileName(displayID: "A", wallpaperID: id, watermarked: true, look: ColorLook(warmth: 0.5))
        XCTAssertNotEqual(plain, warm)
        XCTAssertTrue(warm.hasSuffix("-w.jpg"), "a look never takes the watermark away")
    }

    func testWatermarkRuleIgnoresTheLook() throws {
        let library = WallpaperLibrary(storageDirectory: folder, catalogKeys: InMemoryCatalogKeyStore())
        let item = try XCTUnwrap(library.wallpapers.first { $0.requiresWatermark })
        library.setColorLook(ColorLook(brightness: -1, contrast: -1), for: item)
        XCTAssertEqual(library.wallpaper(id: item.id)?.requiresWatermark, true)
    }

    // MARK: Rules for apps

    private func rule(_ app: String, _ moment: AppRule.Moment, _ action: AppRule.Action) -> AppRule {
        AppRule(bundleID: app, appName: app, moment: moment, action: action, wallpaperID: UUID(), setupID: UUID())
    }

    func testRuleForTheAppInFrontGoesFirst() {
        let open = rule("mail", .open, .wallpaper), front = rule("draw", .open, .wallpaper)
        let running: Set<String> = ["mail", "draw"]
        XCTAssertEqual(AppRulePolicy.decide([open, front], running: running, front: "draw").show, front)
        XCTAssertEqual(AppRulePolicy.decide([open, front], running: running, front: "other").show, open, "then the list's order")
        XCTAssertEqual(AppRulePolicy.decide([open, front], running: [], front: nil), .init())
    }

    func testFrontRuleNeedsTheAppInFrontAndPauseIsSeparate() {
        let front = rule("game", .front, .pause), show = rule("game", .open, .setup)
        XCTAssertNil(AppRulePolicy.decide([front], running: ["game"], front: "mail").pause)
        let both = AppRulePolicy.decide([front, show], running: ["game"], front: "game")
        XCTAssertEqual(both.pause, front)
        XCTAssertEqual(both.show, show)
        var off = front; off.isEnabled = false
        XCTAssertNil(AppRulePolicy.decide([off], running: ["game"], front: "game").pause)
        XCTAssertFalse(AppRule(bundleID: "a", appName: "A", action: .wallpaper).isComplete)
    }

    func testAWallpaperChosenDuringARuleStays() {
        let before = ["1": assignment("1"), "2": assignment("2")]
        let current = ["1": assignment("1"), "2": assignment("2")]
        let result = AppRulePolicy.restored(before, current: current, chosen: ["2"])
        XCTAssertEqual(result["1"], before["1"])
        XCTAssertEqual(result["2"], current["2"])
    }

    func testSetupsAndRulesAreSavedAndChecked() throws {
        let rules = DesktopRules(defaults: defaults)
        XCTAssertFalse(rules.saveSetup(named: "  ", assignments: ["1": assignment("1")]))
        XCTAssertFalse(rules.saveSetup(named: "Empty", assignments: [:]))
        XCTAssertTrue(rules.saveSetup(named: " Work ", assignments: ["1": assignment("1", rate: 900)]))
        let first = try XCTUnwrap(rules.setups.first)
        XCTAssertEqual(first.name, "Work")
        XCTAssertLessThanOrEqual(try XCTUnwrap(first.assignments["1"]).playbackRate, 2)
        XCTAssertTrue(rules.saveSetup(named: "work", assignments: ["2": assignment("2")]), "same name: replaced")
        XCTAssertEqual(rules.setups.map(\.id), [first.id], "rules that use the setup keep working")

        rules.saveRule(AppRule(bundleID: "com.example.app", appName: "Example"))
        rules.saveRule(AppRule(bundleID: "com.example.app", appName: "No wallpaper", action: .wallpaper))
        let reopened = DesktopRules(defaults: defaults)
        XCTAssertEqual(reopened.setups, rules.setups)
        XCTAssertEqual(reopened.rules.map(\.appName), ["Example"])
    }

    func testUnknownRulesAreSkippedNotFatal() throws {
        let good = try JSONEncoder().encode(AppRule(bundleID: "com.example.app", appName: "Example"))
        let text = try XCTUnwrap(String(data: good, encoding: .utf8))
        defaults.set(Data(#"[{"action":"Dance"},"x",\#(text)]"#.utf8), forKey: DesktopRules.rulesKey)
        XCTAssertEqual(DesktopRules(defaults: defaults).rules.map(\.appName), ["Example"])
        defaults.set(Data("damaged".utf8), forKey: DesktopRules.rulesKey)
        XCTAssertTrue(DesktopRules(defaults: defaults).rules.isEmpty)
    }

    func testARestoredFileCannotTurnOnListening() {
        for key in [AudioReactiveMonitor.macSoundKey, AudioReactiveMonitor.sourceKey, WallpaperEngine.appRuleSnapshotKey] {
            XCTAssertTrue(BackupService.excludedKeys.contains(key), key)
        }
        XCTAssertTrue(BackupService.restorable([AudioReactiveMonitor.macSoundKey: true]).isEmpty)
    }

    // MARK: Water rings

    private func window(_ rect: CGRect, layer: Int, alpha: Double = 1) -> [String: Any] {
        [kCGWindowLayer as String: layer, kCGWindowAlpha as String: alpha,
         kCGWindowBounds as String: rect.dictionaryRepresentation as NSDictionary]
    }

    func testClicksOnWindowsMakeNoRings() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let desktop = window(screen, layer: Int(CGWindowLevelForKey(.desktopIconWindow)))
        let document = window(CGRect(x: 100, y: 100, width: 400, height: 300), layer: 0)
        let hidden = window(screen, layer: 0, alpha: 0)
        let dock = window(screen, layer: Int(CGWindowLevelForKey(.dockWindow)))
        let all = [document, hidden, dock, desktop]
        XCTAssertFalse(DesktopClick.reachesDesktop(CGPoint(x: 200, y: 200), windows: all))
        XCTAssertTrue(DesktopClick.reachesDesktop(CGPoint(x: 900, y: 600), windows: all))
    }

    func testClicksOnTheDockMakeNoRings() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        func inDock(_ x: CGFloat, _ y: CGFloat, _ visible: CGRect) -> Bool {
            DesktopClick.isInDockStrip(CGPoint(x: x, y: y), screen: screen, visible: visible)
        }
        let below = CGRect(x: 0, y: 80, width: 1440, height: 790)
        XCTAssertTrue(inDock(700, 40, below))
        XCTAssertFalse(inDock(700, 400, below))
        XCTAssertTrue(inDock(20, 400, CGRect(x: 70, y: 0, width: 1370, height: 870)), "Dock on the left")
        XCTAssertTrue(inDock(1430, 400, CGRect(x: 0, y: 0, width: 1370, height: 870)), "Dock on the right")
        XCTAssertFalse(DesktopClick.isInDockStrip(CGPoint(x: 2000, y: 10), screen: screen, visible: below), "another display")
    }

    /// Light over a video needs opacity, or macOS doesn't show it (found on the Mac, 24 December 2026).
    func testLightOverVideosHasOpacity() throws {
        let shader = try source("Sources/Aether/Services/MetalSceneView.swift")
        XCTAssertFalse(shader.contains("sourceAlphaBlendFactor = .zero"))
        XCTAssertFalse(shader.contains("return float4(c,0);"))
        XCTAssertTrue(shader.contains("max(alpha,max(color.r,max(color.g,color.b)))"))
    }

    func testRingsEndAndStayFew() {
        var rings = ClickRipples()
        XCTAssertFalse(rings.advance(now: 0))
        for index in 0..<9 { rings.add(SIMD2(Float(index) / 10, 0.5), at: 10) }
        XCTAssertEqual(rings.uniforms(now: 10).count, ClickRipples.limit)
        XCTAssertEqual(rings.uniforms(now: 10.5).filter { $0.w > 0 }.count, ClickRipples.limit)
        rings.add(SIMD2(.nan, 0), at: 10)
        XCTAssertEqual(rings.uniforms(now: 10).last?.x, 0.8, "a broken position is ignored")
        XCTAssertTrue(rings.advance(now: 10 + ClickRipples.duration + 0.1), "one more frame without rings")
        XCTAssertTrue(rings.isEmpty)
        XCTAssertFalse(rings.advance(now: 20), "then nothing is drawn")
        XCTAssertEqual(rings.uniforms(now: 20), ClickRipples.none)
    }

    func testRingsFollowTheTrailForExistingSettings() throws {
        let old = try JSONDecoder().decode(LivingSceneSettings.self, from: Data(#"{"trailEnabled":false}"#.utf8))
        XCTAssertFalse(old.clickRipples, "whoever turned the trail off gets no new pointer effect")
        XCTAssertTrue(LivingSceneSettings().clickRipples)
    }

    // MARK: Sound

    func testStereoIsMixedToOneChannel() {
        var output: [Float] = [9]
        let stereo: [Float] = [1, 0, 0.5, 0.5, -1, 1]
        AudioBands.mix(stereo, frames: 3, channels: 2, into: &output)
        XCTAssertEqual(output, [0.5, 0.5, 0])
        AudioBands.mix(stereo, frames: 0, channels: 2, into: &output)
        XCTAssertTrue(output.isEmpty)
    }

    func testListeningIsOffAndExplained() throws {
        XCTAssertNil(UserDefaults(suiteName: "Release067Tests.none")?.object(forKey: AudioReactiveMonitor.macSoundKey))
        for file in ["Packaging/Info.plist", "Packaging/AppStore-Info.plist"] {
            let plist = try XCTUnwrap(NSDictionary(contentsOf: repositoryRoot.appendingPathComponent(file)))
            let reason = try XCTUnwrap(plist["NSAudioCaptureUsageDescription"] as? String, file)
            XCTAssertTrue(reason.contains("not recorded, stored or uploaded"), file)
        }
        let tap = try source("Sources/Aether/Services/SystemAudioTap.swift")
        for word in ["AVAudioFile", "FileHandle", "URLSession", "write(to"] { XCTAssertFalse(tap.contains(word), word) }
    }

    // MARK: Text

    func testNewTextIsTranslated() throws {
        var keys = ColorLook.presets.map(\.name) + AppRule.Moment.allCases.map(\.rawValue)
            + AppRule.Action.allCases.map(\.rawValue) + SoundSource.allCases.map(\.rawValue)
        keys += ["Colors", "Brightness", "Contrast", "Saturation", "Warmth", "Hue", "Adjust yourself", "Saved Setups",
                 "Rules for Apps", "Sound for Effects", "React to sound", "Water rings when you click", "Save Rule",
                 "Effects that move with your music", "Your colors", "Click the water", "A rule for %@ is active",
                 "%lld displays", "1 display", "Let effects move with the sound on this Mac"]
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
            let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], language)
            for key in keys { XCTAssertNotNil(table[key], "\(language): \(key)") }
        }
    }
}
