import AVFoundation
import CoreImage
import Metal
import XCTest
@testable import Aether

final class VideoInterpolationTests: XCTestCase {
    func testRetimingUsesWallClockFramesWithoutApplyingSpeedTwice() throws {
        let plan = try XCTUnwrap(VideoInterpolationPlan.make(duration: 12, sourceFPS: 30, speed: 0.5,
            start: 2, end: 8, width: 1920, height: 1080, displayFPS: 120))
        XCTAssertEqual(plan.outputDuration, 12)
        XCTAssertEqual(plan.frameCount, 1440)
        XCTAssertEqual(plan.sourceTime(for: 120), 2.5, accuracy: 0.000001)
        XCTAssertLessThan(plan.sourceTime(for: plan.frameCount - 1), plan.end)
    }

    func testAutomaticTargetsAndUnsupportedInputs() {
        func plan(_ speed: Float = 0.25, _ duration: Double = 12, _ fps: Int = 144,
                  _ width: Int = 3840, _ height: Int = 2160) -> VideoInterpolationPlan? {
            VideoInterpolationPlan.make(duration: duration, sourceFPS: 30, speed: speed,
                start: nil, end: nil, width: width, height: height, displayFPS: fps)
        }
        XCTAssertEqual(plan()?.fps, 60)
        XCTAssertEqual(plan(0.5, 12, 144, 1080, 1920)?.fps, 120)
        for speed: Float in [.nan, .infinity, 0, -1, 0.1, 1, 2] { XCTAssertNil(plan(speed)) }
        XCTAssertNil(plan(0.5, .nan))
        XCTAssertNil(plan(0.5, 31))
        XCTAssertNil(plan(0.5, 12, 60, 7680, 4320))
        XCTAssertNil(VideoInterpolationPlan.make(duration: 10, sourceFPS: 120, speed: 0.5,
            start: nil, end: nil, width: 3840, height: 2160, displayFPS: 60))
        XCTAssertNil(VideoInterpolationPlan.make(duration: 10, sourceFPS: 30, speed: 0.5,
            start: 6, end: 2, width: 1920, height: 1080, displayFPS: 60))
    }

    func testRendererProducesIntermediateFramesAndPreservesSource() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.mov")
        try await makeFixture(source)
        let original = try Data(contentsOf: source)
        let destination = directory.appendingPathComponent("smooth.mov")
        let plan = try XCTUnwrap(VideoInterpolationPlan.make(duration: 0.5, sourceFPS: 4, speed: 0.5,
            start: 0, end: 0.5, width: 320, height: 180, displayFPS: 24))
        let backend = FixtureSynthesizer()
        try await VideoInterpolationRenderer.render(source: source, destination: destination,
            plan: plan, synthesizer: backend, codec: .h264)
        XCTAssertGreaterThan(backend.phaseCount, 0, "Missing frames must be synthesized, not merely repeated")
        XCTAssertEqual(try Data(contentsOf: source), original)
        let asset = AVURLAsset(url: destination)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, 1, accuracy: 1.0 / 24)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var times: [Double] = []
        var middleColor: (blue: UInt8, red: UInt8)?
        while let sample = output.copyNextSampleBuffer() {
            if times.count == 6, let buffer = CMSampleBufferGetImageBuffer(sample) {
                CVPixelBufferLockBaseAddress(buffer, .readOnly)
                if let base = CVPixelBufferGetBaseAddress(buffer) {
                    let bytes = base.assumingMemoryBound(to: UInt8.self)
                    middleColor = (bytes[0], bytes[2])
                }
                CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
            }
            times.append(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
        }
        let color = try XCTUnwrap(middleColor)
        XCTAssertGreaterThan(color.blue, 20)
        XCTAssertGreaterThan(color.red, 20, "The middle frame must contain synthesized transition content")
        XCTAssertEqual(times.count, plan.frameCount)
        for pair in zip(times, times.dropFirst()) { XCTAssertEqual(pair.1 - pair.0, 1.0 / 24, accuracy: 0.0001) }
        XCTAssertTrue(backend.finished)
    }

    func testCancelledRequestDoesNotCreateOutput() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        let plan = try XCTUnwrap(VideoInterpolationPlan.make(duration: 1, sourceFPS: 24, speed: 0.5,
            start: nil, end: nil, width: 320, height: 180, displayFPS: 60))
        let task = Task {
            try Task.checkCancellation()
            try await VideoInterpolationRenderer.render(source: url, destination: url, plan: plan,
                synthesizer: FixtureSynthesizer(), codec: .h264)
        }
        task.cancel()
        do { try await task.value; XCTFail("Cancelled preparation must not succeed") }
        catch is CancellationError { }
        catch { XCTFail("Expected cancellation, got \(error)") }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testNativeSynthesizerWhenHardwareIsAvailable() async throws {
        guard #available(macOS 15.4, *), NativeVideoFrameSynthesizer.isSupported else {
            throw XCTSkip("Runner has no supported VideoToolbox interpolation hardware")
        }
        guard let device = MTLCreateSystemDefaultDevice(),
              !device.name.lowercased().contains("paravirtual") else {
            throw XCTSkip("The VM does not expose the physical Apple video processing engine")
        }
        let native: NativeVideoFrameSynthesizer
        do { native = try NativeVideoFrameSynthesizer(width: 320, height: 180) }
        catch {
            let detail = error as NSError
            print("Native interpolation initialization on \(device.name): \(detail.domain) \(detail.code) \(detail.userInfo)")
            throw error
        }
        defer { native.finish() }
        // Test actual processor compatibility using its required input attributes.
        var pool: CVPixelBufferPool?
        XCTAssertEqual(CVPixelBufferPoolCreate(nil, nil, native.sourceAttributes as CFDictionary, &pool), kCVReturnSuccess)
        let actualPool = try XCTUnwrap(pool)
        var first: CVPixelBuffer?, next: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferPoolCreatePixelBuffer(nil, actualPool, &first), kCVReturnSuccess)
        XCTAssertEqual(CVPixelBufferPoolCreatePixelBuffer(nil, actualPool, &next), kCVReturnSuccess)
        let context = CIContext(options: [.cacheIntermediates: false])
        let a = try XCTUnwrap(first), b = try XCTUnwrap(next)
        let bounds = CGRect(x: 0, y: 0, width: 320, height: 180)
        context.render(CIImage(color: .black).cropped(to: bounds), to: a)
        context.render(CIImage(color: .white).cropped(to: bounds), to: b)
        let frames = try await native.interpolate(a, b, phases: [0.5])
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(CVPixelBufferGetWidth(try XCTUnwrap(frames.first)), 320)
    }

    private func makeFixture(_ url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 320, AVVideoHeightKey: 180])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 180])
        writer.add(input)
        XCTAssertTrue(writer.startWriting()); writer.startSession(atSourceTime: .zero)
        for index in 0..<2 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            var buffer: CVPixelBuffer?
            let pool = try XCTUnwrap(adaptor.pixelBufferPool)
            XCTAssertEqual(CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer), kCVReturnSuccess)
            let image = try XCTUnwrap(buffer)
            let context = CIContext(options: [.cacheIntermediates: false])
            context.render(CIImage(color: index == 0 ? .red : .blue).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 180)), to: image)
            XCTAssertTrue(adaptor.append(image, withPresentationTime: CMTime(value: Int64(index), timescale: 4)))
        }
        writer.endSession(atSourceTime: CMTime(value: 1, timescale: 2))
        input.markAsFinished(); await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)
    }
}

/// Deterministic test backend exercises the real reader, retiming, buffering and writer.
/// It does not assert the quality of Apple's hardware motion estimation.
private final class FixtureSynthesizer: VideoFrameSynthesizer {
    let sourceAttributes: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    var phaseCount = 0
    var finished = false
    func interpolate(_ first: CVPixelBuffer, _ next: CVPixelBuffer, phases: [Float]) async throws -> [CVPixelBuffer] {
        phaseCount += phases.count
        let context = CIContext(options: [.cacheIntermediates: false])
        return try phases.map { phase in
            var result: CVPixelBuffer?
            guard CVPixelBufferCreate(nil, CVPixelBufferGetWidth(first), CVPixelBufferGetHeight(first),
                kCVPixelFormatType_32BGRA, nil, &result) == kCVReturnSuccess, let result else { throw VideoInterpolationError.media }
            let image = CIImage(cvPixelBuffer: first).applyingFilter("CIDissolveTransition", parameters: [
                "inputTargetImage": CIImage(cvPixelBuffer: next), "inputTime": phase])
            context.render(image, to: result)
            return result
        }
    }
    func finish() { finished = true }
}
