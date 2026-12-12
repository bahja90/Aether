import AppKit
import AVFoundation
import CoreImage
import XCTest
@testable import Aether

final class OriginalVideoPlaybackTests: XCTestCase {
    @MainActor
    func testSpeedChangesAndResumeKeepTheChosenRate() {
        let playback = OriginalVideoPlayback(url: URL(fileURLWithPath: "/missing.mov"), loopStart: nil, loopEnd: nil)
        defer { playback.stop() }
        playback.setRate(0.1)
        XCTAssertEqual(playback.playbackRate, 0.5)
        XCTAssertEqual(playback.player.defaultRate, 0.5)
        playback.setPlaying(false)
        playback.setRate(1.5)
        XCTAssertEqual(playback.player.rate, 0)
        playback.setPlaying(true)
        XCTAssertEqual(playback.player.rate, 1.5)
        playback.setRate(.nan)
        XCTAssertEqual(playback.playbackRate, 1)
    }

    @MainActor
    func testImportPreflightDecodesAFrameAndRejectsBrokenMedia() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let movie = folder.appendingPathComponent("valid.mov")
        try await makeFixture(movie)
        let library = WallpaperLibrary(storageDirectory: folder.appendingPathComponent("Library"))
        let imported = await library.importWallpaper(from: movie)
        XCTAssertNotNil(imported)
        let count = library.wallpapers.count
        let broken = folder.appendingPathComponent("broken.mp4")
        try Data("not a movie".utf8).write(to: broken)
        let invalid = await library.importWallpaper(from: broken)
        XCTAssertNil(invalid)
        XCTAssertNotNil(library.importError)
        XCTAssertEqual(library.wallpapers.count, count)
        XCTAssertEqual(library.selection?.id, imported?.id)
    }

    @MainActor
    func testVideoSurfaceUsesItsOwnPlayerLayerAndExplicitGeometry() {
        let surface = VideoSurfaceView(player: AVPlayer())
        XCTAssertTrue(surface.layer === surface.videoLayer)
        XCTAssertFalse(surface.isOpaque)
        surface.setFrameSize(NSSize(width: 640, height: 360))
        XCTAssertEqual(surface.videoLayer.bounds.width, 640)
        XCTAssertEqual(surface.videoLayer.bounds.height, 360)
        let playback = OriginalVideoPlayback(url: URL(fileURLWithPath: "/unavailable.mov"), loopStart: nil, loopEnd: nil)
        defer { playback.stop() }
        let desktop = PlayerDesktopView(playback: playback, mode: .fill,
                                        sourceSize: CGSize(width: 1920, height: 1080), crop: .center)
        desktop.setFrameSize(NSSize(width: 200, height: 300))
        XCTAssertEqual(desktop.videoFrame.height, 300, accuracy: 0.001)
        XCTAssertEqual(desktop.videoFrame.width, 300 * 16 / 9, accuracy: 0.001)
        XCTAssertLessThan(desktop.videoFrame.minX, 0)
    }

    @MainActor
    func testSourceFrameCanDecodeWithoutAVisibleWindow() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("occluded.mov")
        try await makeFixture(url)
        let playback = OriginalVideoPlayback(url: url, loopStart: nil, loopEnd: nil)
        defer { playback.stop() }
        var frame: CGImage?
        try await waitUntil { frame = playback.decodedSourceFrame(); return frame != nil }
        XCTAssertEqual(frame?.width, 320)
        XCTAssertEqual(frame?.height, 180)
        playback.endFrameProbe()
        XCTAssertTrue(playback.player.currentItem?.outputs.isEmpty ?? true)
    }

    @MainActor
    func testOriginalAssetAndQueueSurviveUnrelatedUpdates() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("source.mov")
        try await makeFixture(source)
        let originalBytes = try Data(contentsOf: source)
        let playback = OriginalVideoPlayback(url: source, loopStart: nil, loopEnd: nil)
        defer { playback.stop() }
        try await waitUntil { playback.player.currentItem != nil }
        let item = try XCTUnwrap(playback.player.currentItem)
        XCTAssertEqual((item.asset as? AVURLAsset)?.url, source)
        playback.configure(url: source, loopStart: nil, loopEnd: nil)
        playback.setMuted(false)
        playback.setPlaying(false)
        XCTAssertEqual(playback.player.rate, 0)
        playback.setPlaying(true)
        XCTAssertEqual(playback.player.rate, 1)
        XCTAssertTrue(playback.player.currentItem === item, "Updates must not replace the queue or flash black")
        XCTAssertEqual(try Data(contentsOf: source), originalBytes)
        playback.stop()
        XCTAssertTrue(playback.player.items().isEmpty)
    }

    @MainActor
    func testFailedApplyKeepsWallpaperAndReadyVideoUsesOriginalSpeed() async throws {
        _ = NSApplication.shared
        let displays = DisplayManager()
        let display = try XCTUnwrap(displays.displays.first)
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let imageURL = folder.appendingPathComponent("still.tiff")
        let image = NSImage(size: NSSize(width: 64, height: 64))
        image.lockFocus()
        NSColor.red.setFill()
        NSRect(x: 0, y: 0, width: 64, height: 64).fill()
        image.unlockFocus()
        try XCTUnwrap(image.tiffRepresentation).write(to: imageURL)
        var still = Wallpaper.samples[1]
        still.sourceURL = imageURL
        still.contentOrigin = .personal
        let engine = WallpaperEngine()
        engine.prepareSession(restoreSaved: false)
        engine.crossfadeEnabled = false
        // Tests run on the developer's own Mac: never change its real macOS desktop picture.
        // Until 9 December 2026 this test left it pointing at a deleted temporary still.tiff.
        engine.syncSystemDesktop = false
        // Guard: the desktop picture must never end up pointing into this test's own folder. (Not a
        // before/after comparison: the installed Aether or the owner may change it during the run.)
        let testFolder = folder.resolvingSymlinksInPath().path
        defer {
            for screen in NSScreen.screens {
                let picture = NSWorkspace.shared.desktopImageURL(for: screen)?.resolvingSymlinksInPath().path ?? ""
                XCTAssertFalse(picture.hasPrefix(testFolder), "a test changed the real macOS desktop picture")
            }
        }
        defer { engine.removeCurrentWallpaper() }
        XCTAssertTrue(engine.apply(still, to: display, scalingMode: .fill, displayManager: displays))

        var broken = Wallpaper.samples[0]
        let invalidURL = folder.appendingPathComponent("invalid.mp4")
        try Data("not a video".utf8).write(to: invalidURL)
        broken.sourceURL = invalidURL
        XCTAssertTrue(engine.apply(broken, to: display, scalingMode: .fill, displayManager: displays))
        XCTAssertEqual(engine.assignments[display.id]?.wallpaperID, still.id)
        try await waitUntil { engine.playbackIssue?.wallpaperID == broken.id }
        XCTAssertEqual(engine.assignments[display.id]?.wallpaperID, still.id)
        XCTAssertEqual(engine.activeWallpaper?.id, still.id)
        XCTAssertTrue(engine.isRendering(on: display.id))

        let source = folder.appendingPathComponent("source.mov")
        try await makeFixture(source)
        var movie = Wallpaper.samples[2]
        movie.sourceURL = source
        movie.playbackRate = 0.25 // A saved slow-motion choice from an older release.
        movie.contentOrigin = .personal
        XCTAssertTrue(engine.apply(movie, to: display, scalingMode: .fill, displayManager: displays))
        XCTAssertEqual(engine.assignments[display.id]?.wallpaperID, still.id)
        // Repeated automation/Apply requests must not restart a decoder that is warming up.
        for _ in 0..<5 {
            XCTAssertTrue(engine.apply(movie, to: display, scalingMode: .fill, displayManager: displays))
        }
        try await waitUntil { engine.assignments[display.id]?.wallpaperID == movie.id }
        XCTAssertEqual(engine.assignments[display.id]?.playbackRate, 0.5)
        XCTAssertNil(engine.playbackIssue)

        // Re-applying another item or stopping must invalidate the pending candidate.
        XCTAssertTrue(engine.apply(movie, to: display, scalingMode: .fill, displayManager: displays))
        XCTAssertTrue(engine.apply(still, to: display, scalingMode: .fill, displayManager: displays))
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(engine.assignments[display.id]?.wallpaperID, still.id)
        XCTAssertTrue(engine.apply(movie, to: display, scalingMode: .fill, displayManager: displays))
        engine.stopWallpaper(on: display.id)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNil(engine.assignments[display.id])
        XCTAssertFalse(engine.isRendering(on: display.id))
    }

    @MainActor
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<450 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("Timed out waiting for video readiness or an explicit playback failure")
        throw NSError(domain: "PlaybackTest", code: 1)
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func makeFixture(_ url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 180])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let context = CIContext(options: [.cacheIntermediates: false])
        for index in 0..<24 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            var buffer: CVPixelBuffer?
            let pool = try XCTUnwrap(adaptor.pixelBufferPool)
            XCTAssertEqual(CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer), kCVReturnSuccess)
            let frame = try XCTUnwrap(buffer)
            context.render(CIImage(color: index < 12 ? .red : .blue)
                .cropped(to: CGRect(x: 0, y: 0, width: 320, height: 180)), to: frame)
            XCTAssertTrue(adaptor.append(frame, withPresentationTime: CMTime(value: Int64(index), timescale: 24)))
        }
        writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)
    }
}

