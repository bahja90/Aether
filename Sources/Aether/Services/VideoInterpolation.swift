import AVFoundation
import CoreImage
import CryptoKit
import Foundation
import VideoToolbox

/// A retimed, silent derivative. Original media and saved speed/loop settings are never rewritten.
struct VideoInterpolationPlan: Equatable, Sendable {
    let start: Double
    let end: Double
    let speed: Double
    let fps: Int
    let width: Int
    let height: Int
    var outputDuration: Double { (end - start) / speed }
    var frameCount: Int { Int(ceil(outputDuration * Double(fps) - 0.000001)) }
    func sourceTime(for frame: Int) -> Double { start + Double(frame) / Double(fps) * speed }

    static func make(duration: Double, sourceFPS: Double, speed: Float, start: Double?, end: Double?,
                     width: Int, height: Int, displayFPS: Int) -> Self? {
        guard duration.isFinite, duration > 0, sourceFPS.isFinite, sourceFPS > 0,
              speed.isFinite, speed >= 0.25, speed < 1,
              width >= 64, height >= 64, max(width, height) <= 3840,
              width * height <= 3840 * 2160 else { return nil }
        let first = start ?? 0, last = end ?? duration
        guard first.isFinite, last.isFinite, first >= 0, last <= duration + 0.001,
              last > first, last - first <= 30 else { return nil }
        // Bound decode/encode work: 4K at up to 60 fps, smaller clips at up to 120.
        let ceiling = width * height > 1920 * 1080 ? 60 : 120
        let target = min(max(displayFPS, 24), ceiling)
        guard sourceFPS * Double(speed) < Double(target) - 0.5 else { return nil }
        return .init(start: first, end: min(last, duration), speed: Double(speed), fps: target, width: width, height: height)
    }
}

enum VideoInterpolationError: LocalizedError {
    case unavailable, unsupported, busy, media, encoding, budget
    var errorDescription: String? {
        switch self {
        case .unavailable: "Smooth slow motion needs supported Apple hardware and macOS 15.4 or later."
        case .unsupported: "Smooth slow motion supports SDR video loops up to 30 seconds and 4K. Standard playback continues."
        case .busy: "Smooth slow motion preparation is paused to save power. Standard playback continues."
        case .media: "This video could not be prepared. Standard playback continues."
        case .encoding: "The smooth video could not be encoded. Standard playback continues."
        case .budget: "The smooth video exceeds the cache budget. Try a shorter loop."
        }
    }
}

/// The renderer is shared by native processing and deterministic fixture tests.
protocol VideoFrameSynthesizer: AnyObject {
    var sourceAttributes: [String: Any] { get }
    func interpolate(_ first: CVPixelBuffer, _ next: CVPixelBuffer, phases: [Float]) async throws -> [CVPixelBuffer]
    func finish()
}

@available(macOS 15.4, *)
final class NativeVideoFrameSynthesizer: VideoFrameSynthesizer {
    private let processor = VTFrameProcessor()
    private let configuration: VTFrameRateConversionConfiguration
    private var pool: CVPixelBufferPool?
    let sourceAttributes: [String: Any]

    static var isSupported: Bool { VTFrameRateConversionConfiguration.processorSupported }

    init(width: Int, height: Int) throws {
        guard Self.isSupported,
              let configuration = VTFrameRateConversionConfiguration(frameWidth: width, frameHeight: height,
                usePrecomputedFlow: false, qualityPrioritization: .normal, revision: .revision1) else {
            throw VideoInterpolationError.unavailable
        }
        self.configuration = configuration
        var source = configuration.sourcePixelBufferAttributes.mapValues { $0 as Any }
        let formats = configuration.frameSupportedPixelFormats.map(\.uint32Value)
        let format = formats.contains(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
            ? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange : formats.first
        guard let format else { throw VideoInterpolationError.unsupported }
        source[kCVPixelBufferPixelFormatTypeKey as String] = format
        source[kCVPixelBufferWidthKey as String] = width
        source[kCVPixelBufferHeightKey as String] = height
        source[kCVPixelBufferIOSurfacePropertiesKey as String] = [:] as [String: Any]
        sourceAttributes = source
        var destination = configuration.destinationPixelBufferAttributes.mapValues { $0 as Any }
        // Use the processor's destination format, which need not equal the source format.
        if let choices = destination[kCVPixelBufferPixelFormatTypeKey as String] as? [NSNumber], let choice = choices.first {
            destination[kCVPixelBufferPixelFormatTypeKey as String] = choice
        }
        destination[kCVPixelBufferWidthKey as String] = width
        destination[kCVPixelBufferHeightKey as String] = height
        destination[kCVPixelBufferIOSurfacePropertiesKey as String] = [:] as [String: Any]
        guard CVPixelBufferPoolCreate(nil, nil, destination as CFDictionary, &pool) == kCVReturnSuccess else {
            throw VideoInterpolationError.unsupported
        }
        try processor.startSession(configuration: configuration)
    }

    func interpolate(_ first: CVPixelBuffer, _ next: CVPixelBuffer, phases: [Float]) async throws -> [CVPixelBuffer] {
        guard let pool,
              let source = VTFrameProcessorFrame(buffer: first, presentationTimeStamp: .zero),
              let reference = VTFrameProcessorFrame(buffer: next, presentationTimeStamp: CMTime(value: 1, timescale: 1)) else {
            throw VideoInterpolationError.media
        }
        var frames: [VTFrameProcessorFrame] = []
        for phase in phases {
            var buffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer,
                  let frame = VTFrameProcessorFrame(buffer: buffer,
                    presentationTimeStamp: CMTime(seconds: Double(phase), preferredTimescale: 60000)) else {
                throw VideoInterpolationError.media
            }
            frames.append(frame)
        }
        guard let parameters = VTFrameRateConversionParameters(sourceFrame: source, nextFrame: reference,
            opticalFlow: nil, interpolationPhase: phases, submissionMode: .random, destinationFrames: frames) else {
            throw VideoInterpolationError.media
        }
        // Retain every source and destination buffer until the native callback completes.
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            processor.process(parameters: parameters) { _, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
        return frames.map(\.buffer)
    }

    func finish() { processor.endSession() }
}

enum VideoInterpolationRenderer {
    static let maximumFileBytes: Int64 = 512 * 1024 * 1024

    static func checkResources() throws {
        try Task.checkCancellation()
        let process = ProcessInfo.processInfo
        guard !process.isLowPowerModeEnabled, process.thermalState != .serious,
              process.thermalState != .critical else { throw VideoInterpolationError.busy }
    }

    static func render(source: URL, destination: URL, plan: VideoInterpolationPlan,
                       synthesizer: VideoFrameSynthesizer, codec: AVVideoCodecType = .hevc) async throws {
        defer { synthesizer.finish() }
        try checkResources()
        guard source.standardizedFileURL != destination.standardizedFileURL,
              !FileManager.default.fileExists(atPath: destination.path) else { throw VideoInterpolationError.media }
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw VideoInterpolationError.media }
        let transform = try await track.load(.preferredTransform)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: synthesizer.sourceAttributes)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw VideoInterpolationError.media }
        reader.add(output)
        // Include one preceding frame so non-frame-aligned loop starts can be synthesized.
        reader.timeRange = CMTimeRange(start: .zero, end: CMTime(seconds: plan.end, preferredTimescale: 60000))
        let writer = try AVAssetWriter(outputURL: destination, fileType: .mov)
        let bitrate = min(35_000_000, max(2_000_000, Int(Double(plan.width * plan.height * plan.fps) * 0.07)))
        guard Double(bitrate) / 8 * plan.outputDuration < Double(maximumFileBytes) * 0.9 else {
            throw VideoInterpolationError.budget
        }
        let settings: [String: Any] = [AVVideoCodecKey: codec, AVVideoWidthKey: plan.width, AVVideoHeightKey: plan.height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoExpectedSourceFrameRateKey: plan.fps]]
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else { throw VideoInterpolationError.encoding }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: plan.width, kCVPixelBufferHeightKey as String: plan.height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]])
        guard writer.canAdd(input) else { throw VideoInterpolationError.encoding }
        writer.add(input)
        var complete = false
        defer {
            reader.cancelReading()
            if !complete { writer.cancelWriting(); try? FileManager.default.removeItem(at: destination) }
        }
        guard writer.startWriting(), reader.startReading() else { throw writer.error ?? reader.error ?? VideoInterpolationError.encoding }
        writer.startSession(atSourceTime: .zero)
        let context = CIContext(options: [.cacheIntermediates: false])
        guard let colorSpace = CGColorSpace(name: CGColorSpace.itur_709) else { throw VideoInterpolationError.encoding }

        func readFrame() throws -> (buffer: CVPixelBuffer, time: Double)? {
            try checkResources()
            guard let sample = output.copyNextSampleBuffer() else {
                if reader.status == .failed { throw reader.error ?? VideoInterpolationError.media }
                return nil
            }
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { throw VideoInterpolationError.media }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard time.isFinite, CVPixelBufferGetWidth(buffer) == plan.width,
                  CVPixelBufferGetHeight(buffer) == plan.height else { throw VideoInterpolationError.media }
            return (buffer, time)
        }

        func append(_ buffer: CVPixelBuffer, at index: Int) async throws {
            let deadline = ProcessInfo.processInfo.systemUptime + 20
            while !input.isReadyForMoreMediaData {
                try checkResources()
                guard writer.status == .writing, ProcessInfo.processInfo.systemUptime < deadline else {
                    throw writer.error ?? VideoInterpolationError.encoding
                }
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            guard let pool = adaptor.pixelBufferPool else { throw VideoInterpolationError.encoding }
            var encoded: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &encoded) == kCVReturnSuccess, let encoded else {
                throw VideoInterpolationError.encoding
            }
            context.render(CIImage(cvPixelBuffer: buffer), to: encoded,
                bounds: CGRect(x: 0, y: 0, width: plan.width, height: plan.height), colorSpace: colorSpace)
            guard adaptor.append(encoded, withPresentationTime: CMTime(value: Int64(index), timescale: Int32(plan.fps))) else {
                throw writer.error ?? VideoInterpolationError.encoding
            }
            if index % plan.fps == 0,
               let bytes = try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize,
               Int64(bytes) > maximumFileBytes { throw VideoInterpolationError.budget }
        }

        guard var first = try readFrame() else { throw VideoInterpolationError.media }
        var next = try readFrame()
        var index = 0
        while index < plan.frameCount {
            try checkResources()
            let time = plan.sourceTime(for: index)
            while let candidate = next, candidate.time <= time + 0.000001 {
                guard candidate.time > first.time else { throw VideoInterpolationError.media }
                first = candidate
                next = try readFrame()
            }
            guard let reference = next, reference.time > first.time,
                  time > first.time + 0.000001 else {
                try await append(first.buffer, at: index)
                index += 1
                continue
            }
            // Bound the number of destination buffers held at once, even with sparse VFR input.
            var phases: [Float] = []
            while index + phases.count < plan.frameCount && phases.count < 8 {
                let target = plan.sourceTime(for: index + phases.count)
                guard target < reference.time - 0.000001 else { break }
                phases.append(Float((target - first.time) / (reference.time - first.time)))
            }
            guard !phases.isEmpty, phases.allSatisfy({ $0 > 0 && $0 < 1 }) else { throw VideoInterpolationError.media }
            let frames = try await synthesizer.interpolate(first.buffer, reference.buffer, phases: phases)
            guard frames.count == phases.count else { throw VideoInterpolationError.media }
            for frame in frames { try await append(frame, at: index); index += 1 }
        }
        writer.endSession(atSourceTime: CMTime(seconds: plan.outputDuration, preferredTimescale: 60000))
        input.markAsFinished()
        await writer.finishWriting()
        try Task.checkCancellation()
        guard writer.status == .completed else { throw writer.error ?? VideoInterpolationError.encoding }
        complete = true
    }
}

actor VideoInterpolationCache {
    static let shared = VideoInterpolationCache()
    struct Ticket: Sendable {
        let key: String
        let owner: UUID
        let task: Task<URL, Error>
    }
    private struct Job {
        let task: Task<URL, Error>
        var owners: Set<UUID>
    }
    private var jobs: [String: Job] = [:]
    private var tail: Task<URL, Error>?
    private var pending: Set<String> = []
    private let root: URL
    private let quota: Int64 = 1024 * 1024 * 1024

    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Aether/SmoothVideo-v1", isDirectory: true)
    }

    func acquire(source: URL, speed: Float, start: Double?, end: Double?, displayFPS: Int) async throws -> Ticket {
        guard #available(macOS 15.4, *), NativeVideoFrameSynthesizer.isSupported else { throw VideoInterpolationError.unavailable }
        try VideoInterpolationRenderer.checkResources()
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw VideoInterpolationError.media }
        let size = try await track.load(.naturalSize)
        let fps = try await track.load(.nominalFrameRate)
        let duration = try await asset.load(.duration).seconds
        let descriptions = try await track.load(.formatDescriptions)
        // Do not silently convert HDR or discard alpha in the first implementation.
        for description in descriptions {
            let codec = CMFormatDescriptionGetMediaSubType(description)
            if [kCMVideoCodecType_HEVCWithAlpha, kCMVideoCodecType_AppleProRes4444,
                kCMVideoCodecType_AppleProRes4444XQ].contains(codec) { throw VideoInterpolationError.unsupported }
            let transfer = CMFormatDescriptionGetExtension(description, extensionKey: kCMFormatDescriptionExtension_TransferFunction) as? String
            if transfer == (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String) ||
                transfer == (kCVImageBufferTransferFunction_ITU_R_2100_HLG as String) { throw VideoInterpolationError.unsupported }
        }
        guard size.width.isFinite, size.height.isFinite, size.width >= 64, size.height >= 64,
              size.width <= 3840, size.height <= 3840,
              let plan = VideoInterpolationPlan.make(duration: duration, sourceFPS: Double(fps), speed: speed,
                start: start, end: end, width: Int(size.width), height: Int(size.height), displayFPS: displayFPS) else {
            throw VideoInterpolationError.unsupported
        }
        let values = try source.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fingerprint = "\(source.standardizedFileURL.path)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        let identity = "v1|\(fingerprint)|\(plan)"
        let key = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        let owner = UUID()
        if var job = jobs[key] {
            job.owners.insert(owner); jobs[key] = job
            return Ticket(key: key, owner: owner, task: job.task)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let destination = root.appendingPathComponent(key + ".mov")
        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: destination.path)
            let task = Task<URL, Error> { destination }
            jobs[key] = Job(task: task, owners: [owner])
            return Ticket(key: key, owner: owner, task: task)
        }
        try prune(reserving: Int64(pending.count + 1) * VideoInterpolationRenderer.maximumFileBytes)
        pending.insert(key)
        let preceding = tail
        let task = Task.detached(priority: .utility) { [weak self] in
            defer { Task { await self?.finished(key) } }
            // One expensive native session at a time across desktop displays and previews.
            if let preceding { _ = await preceding.result }
            try VideoInterpolationRenderer.checkResources()
            if FileManager.default.fileExists(atPath: destination.path) { return destination }
            let temporary = destination.deletingLastPathComponent().appendingPathComponent(key + ".\(UUID().uuidString).partial.mov")
            defer { try? FileManager.default.removeItem(at: temporary) }
            let native = try NativeVideoFrameSynthesizer(width: plan.width, height: plan.height)
            try await VideoInterpolationRenderer.render(source: source, destination: temporary, plan: plan, synthesizer: native)
            let final = try source.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            guard final.fileSize == values.fileSize, final.contentModificationDate == values.contentModificationDate else {
                throw VideoInterpolationError.media
            }
            try Task.checkCancellation()
            try FileManager.default.moveItem(at: temporary, to: destination)
            return destination
        }
        jobs[key] = Job(task: task, owners: [owner])
        tail = task
        return Ticket(key: key, owner: owner, task: task)
    }

    private func finished(_ key: String) { pending.remove(key) }

    func release(_ ticket: Ticket) {
        guard var job = jobs[ticket.key] else { return }
        job.owners.remove(ticket.owner)
        if job.owners.isEmpty { job.task.cancel(); jobs.removeValue(forKey: ticket.key) }
        else { jobs[ticket.key] = job }
    }

    private func prune(reserving bytes: Int64) throws {
        let files = (try? FileManager.default.contentsOfDirectory(at: root,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
        for file in files where file.lastPathComponent.contains(".partial.") {
            if let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               date < Date().addingTimeInterval(-86400) { try? FileManager.default.removeItem(at: file) }
        }
        var entries: [(URL, Int64, Date)] = files.compactMap { url in
            guard url.pathExtension == "mov", !url.lastPathComponent.contains(".partial."),
                  let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else { return nil }
            return (url, Int64(v.fileSize ?? 0), v.contentModificationDate ?? .distantPast)
        }
        var size = entries.reduce(Int64(0)) { $0 + $1.1 }
        entries.sort { $0.2 < $1.2 }
        for (url, count, _) in entries where size + bytes > quota {
            guard jobs[url.deletingPathExtension().lastPathComponent] == nil else { continue }
            try FileManager.default.removeItem(at: url); size -= count
        }
        guard size + bytes <= quota else { throw VideoInterpolationError.budget }
    }
}
