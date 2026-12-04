import AppKit
import Metal
import XCTest
@testable import Aether

/// 0.63.3 (stage 2): sound visualiser, painted effect areas, artist sliders, preview clips and
/// the calendar line under the clock.
final class Release0633Tests: XCTestCase {
    func testSoundBandsFindTheLoudestFrequency() {
        let sampleRate = 48_000.0
        var samples = (0..<1024).map { Float(0.5 * sin(2 * Double.pi * 700 * Double($0) / sampleRate)) }
        let levels = samples.withUnsafeMutableBufferPointer { buffer in
            AudioBands.levels(buffer.baseAddress!, count: buffer.count, sampleRate: sampleRate)
        }
        XCTAssertEqual(levels.count, AudioBands.count)
        XCTAssertEqual(levels.firstIndex(of: levels.max()!), 3, "700 Hz is the fourth band")
        XCTAssertTrue(levels.allSatisfy { (0...1).contains($0) })
        var silence = [Float](repeating: 0, count: 1024)
        let quiet = silence.withUnsafeMutableBufferPointer { AudioBands.levels($0.baseAddress!, count: 1024, sampleRate: sampleRate) }
        XCTAssertEqual(quiet, [Float](repeating: 0, count: AudioBands.count))
    }

    func testVisualiserIsANewEffectThatWorksOverVideo() {
        XCTAssertTrue(SceneLayerKind.allCases.contains(.visualiser))
        XCTAssertFalse(SceneLayerKind.visualiser.needsPicture)
        XCTAssertEqual(SceneLayerKind.visualiser.shaderIndex, 16)
    }

    func testPaintingAMaskShowsTheEffectOnlyWherePainted() {
        var mask = SceneMask.nowhere
        mask.paint(at: CGPoint(x: 0.5, y: 0.5), radius: 3, show: true)
        XCTAssertEqual(mask.value(column: 16, row: 9), 255)
        XCTAssertEqual(mask.value(column: 0, row: 0), 0)
        XCTAssertFalse(mask.coversEverything)
        mask.paint(at: CGPoint(x: 0.5, y: 0.5), radius: 3, show: false)
        XCTAssertEqual(mask.value(column: 16, row: 9), 0)
        XCTAssertTrue(SceneMask.everywhere.coversEverything)
        // A mask of the wrong size from someone else's file means "everywhere".
        let broken = SceneMask(values: Data([1, 2, 3]))
        XCTAssertFalse(broken.isValid)
        XCTAssertTrue(broken.coversEverything)
    }

    func testLayersWithMasksAndSlidersRoundTripAndOldLayersStillLoad() throws {
        var layer = SceneLayer(kind: .snow)
        var mask = SceneMask.nowhere
        mask.paint(at: CGPoint(x: 0.2, y: 0.8), radius: 2, show: true)
        layer.mask = mask
        layer.artistControl = SceneArtistControl(label: "Snowfall", setting: .intensity)
        let decoded = try JSONDecoder().decode(SceneLayer.self, from: JSONEncoder().encode(layer))
        XCTAssertEqual(decoded, layer)
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","kind":"Snow","isEnabled":true,"intensity":0.6,"speed":1,"reactsToAudio":false}"#
        let oldLayer = try JSONDecoder().decode(SceneLayer.self, from: Data(old.utf8))
        XCTAssertNil(oldLayer.mask)
        XCTAssertNil(oldLayer.artistControl)
    }

    func testArtistSliderLabelsAreOneShortLine() {
        XCTAssertEqual(SceneArtistControl(label: "  Beat\nbars  ").safeLabel, "Beat bars")
        XCTAssertEqual(SceneArtistControl(label: String(repeating: "a", count: 80)).safeLabel.count, SceneArtistControl.maximumLabelLength)
    }

    func testScenesMayCarryOnePreviewClip() throws {
        func file(_ role: String, _ name: String, _ bytes: Int64 = 100) -> SceneManifest.File {
            .init(role: role, name: name, byteCount: bytes, sha256: String(repeating: "a", count: 64))
        }
        var manifest = SceneManifest(title: "T", author: "A", authorURL: nil, kind: .staticImage, layers: [], clock: nil,
                                     depth: false, files: [file("media", "art.png"), file("clip", "clip.mp4")],
                                     createdWith: "test")
        XCTAssertNoThrow(try SceneArchive.validate(manifest))
        manifest.files = [file("media", "art.png"), file("clip", "clip.mp4"), file("clip", "more.mp4")]
        XCTAssertThrowsError(try SceneArchive.validate(manifest))
        manifest.files = [file("media", "art.png"), file("clip", "clip.exe")]
        XCTAssertThrowsError(try SceneArchive.validate(manifest))
        manifest.files = [file("media", "art.png"), file("clip", "clip.mp4", ScenePreviewClip.maximumBytes + 1)]
        XCTAssertThrowsError(try SceneArchive.validate(manifest))
    }

    func testClipSizeKeepsTheShapeWithEvenNumbers() {
        XCTAssertEqual(ScenePreviewClip.clipSize(for: CGSize(width: 5504, height: 3072)), CGSize(width: 1280, height: 714))
        XCTAssertEqual(ScenePreviewClip.clipSize(for: CGSize(width: 641, height: 361)), CGSize(width: 640, height: 360))
        XCTAssertEqual(ScenePreviewClip.clipSize(for: .zero), CGSize(width: 1280, height: 720))
    }

    func testAPreviewClipIsRecordedFromAStillScene() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("No Metal device") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-0633-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let picture = folder.appendingPathComponent("art.png")
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 320, pixelsHigh: 180, bitsPerSample: 8,
                                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(srgbRed: 0.2, green: 0.3, blue: 0.6, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 320, height: 180).fill()
        NSGraphicsContext.restoreGraphicsState()
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: picture)
        let clip = folder.appendingPathComponent("clip.mp4")
        try ScenePreviewClip.recordStill(picture: picture, layers: [SceneLayer(kind: .snow), SceneLayer(kind: .visualiser)],
                                         effect: .fog, to: clip)
        XCTAssertGreaterThan(try SceneArchive.size(of: clip), 1000)
    }

    func testTheNextEventIsTheNextOneToday() {
        let utc = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_764_849_600) // 4 Dec 2025, 12:00 UTC
        let past = NextEvent(title: "Breakfast", start: now.addingTimeInterval(-3600), isAllDay: false)
        let soon = NextEvent(title: "Team meeting", start: now.addingTimeInterval(7200), isAllDay: false)
        let later = NextEvent(title: "Dinner", start: now.addingTimeInterval(21_600), isAllDay: false)
        let allDay = NextEvent(title: "Holiday", start: Date(timeIntervalSince1970: 1_764_806_400), isAllDay: true)
        XCTAssertEqual(NextEvent.pick(from: [later, past, soon, allDay], now: now, timeZone: utc), soon)
        XCTAssertEqual(NextEvent.pick(from: [past, allDay], now: now, timeZone: utc), allDay)
        XCTAssertNil(NextEvent.pick(from: [past], now: now, timeZone: utc))
        let line = soon.line(now: now, locale: Locale(identifier: "de_DE"), timeZone: utc)
        XCTAssertTrue(line.contains("14:00") && line.contains("Team meeting"), line)
    }

    func testTheClockShowsTheEventOnlyWhenTurnedOn() {
        let utc = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_764_849_600)
        let event = NextEvent(title: "Dentist", start: now.addingTimeInterval(3600), isAllDay: false)
        var settings = ClockSettings()
        XCTAssertNil(ClockFace.lines(for: now, settings: settings, timeZone: utc, nextEvent: event).event)
        settings.showsNextEvent = true
        XCTAssertNotNil(ClockFace.lines(for: now, settings: settings, timeZone: utc, nextEvent: event).event)
        XCTAssertNil(ClockFace.lines(for: now, settings: settings, timeZone: utc, nextEvent: nil).event)
        let rendered = ClockFace.render(ClockFace.lines(for: now, settings: settings, timeZone: utc, nextEvent: event),
                                        settings: settings, pointHeight: 900, scale: 2)
        XCTAssertNotNil(rendered)
        // Older saved clocks without the setting still load, with the line off.
        let old = try? JSONDecoder().decode(ClockSettings.self, from: Data(#"{"isEnabled":true}"#.utf8))
        XCTAssertEqual(old?.showsNextEvent, false)
    }
}
