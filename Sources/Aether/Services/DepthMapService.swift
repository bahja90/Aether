import AppKit
import CoreImage
import CoreML
import CryptoKit
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Creates and caches a "nearness" map for a still image: white is near, black is far.
///
/// Order of preference, all on device:
/// 1. Depth Anything V2 Small (Apple's Core ML conversion, Apache-2.0), when bundled.
/// 2. macOS subject lifting (Vision): the main subject is near, the background far.
/// 3. A soft vertical gradient, so the tilt still feels like ground and sky.
///
/// Maps live in the user's Caches folder; they are regenerated if deleted and never leave the Mac.
actor DepthMapService {
    static let shared = DepthMapService()

    enum Source: String, Sendable { case model, subject, gradient }

    /// Bumping this invalidates every cached map.
    static let cacheVersion = "depth-v2"
    static let modelResourceName = "DepthAnythingV2Small"
    static let modelResourceExtension = "aethermodel"
    /// Analysis size; the renderer samples the map with linear filtering.
    static let analysisMaximum = 1024

    private var inFlight: [String: Task<URL?, Never>] = [:]
    private var model: MLModel?
    private var modelLoadAttempted = false
    private let directory: URL

    init(directory: URL? = nil) {
        let caches = (try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        self.directory = directory ?? caches.appendingPathComponent("Aether/DepthMaps", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    /// Returns a cached or freshly made map. Never throws: a failure yields nil and the scene renders flat.
    func depthMap(for imageURL: URL) async -> URL? {
        guard let key = Self.cacheKey(for: imageURL) else { return nil }
        let output = directory.appendingPathComponent(key).appendingPathExtension("png")
        if FileManager.default.fileExists(atPath: output.path) { return output }
        if let running = inFlight[key] { return await running.value }
        let task = Task<URL?, Never> { [weak self] in
            guard let self else { return nil }
            return await self.generate(imageURL: imageURL, output: output)
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        // 0.64.4: the model (well over 100 MB once loaded) is only needed while a new map is made;
        // maps are cached on disk, so let it go as soon as nothing else is waiting for it.
        if inFlight.isEmpty { releaseModel() }
        return result
    }

    /// Removes every cached map (Settings → Storage can call this; maps are always re-creatable).
    /// The folder that holds the cached maps (Settings → Storage counts it).
    var cacheDirectory: URL { directory }

    func clearCache() {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    static func cacheKey(for url: URL) -> String? {
        // URLs cache resource values; a replaced file must produce a new key.
        var url = url
        url.removeAllCachedResourceValues()
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else { return nil }
        let identity = "\(cacheVersion)|\(url.standardizedFileURL.path)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        return SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func generate(imageURL: URL, output: URL) async -> URL? {
        guard let image = Self.loadImage(imageURL, maximum: Self.analysisMaximum) else { return nil }
        var source = Source.gradient
        var map: CGImage?
        if let model = loadModel(), let result = Self.predict(model: model, image: image) {
            map = result; source = .model
        } else if let result = Self.subjectMask(image) {
            map = result; source = .subject
        }
        // Softening the depth edges keeps outlines from stretching when the scene tilts.
        let final = (map.flatMap(Self.smoothed) ?? map) ?? Self.gradient(width: image.width, height: image.height)
        guard let final, Self.writePNG(final, to: output) else { return nil }
        await DiagnosticsService.shared.record("Depth map created (\(source.rawValue), \(final.width)x\(final.height))")
        return output
    }

    // MARK: Core ML

    private func releaseModel() {
        model = nil
        modelLoadAttempted = false
    }

    /// For tests: whether the model is in memory right now.
    var isModelLoaded: Bool { model != nil }

    private func loadModel() -> MLModel? {
        if modelLoadAttempted { return model }
        modelLoadAttempted = true
        guard let packaged = AppResources.url(forResource: Self.modelResourceName, withExtension: Self.modelResourceExtension) else { return nil }
        let fm = FileManager.default
        let compiledDirectory = directory.appendingPathComponent("Model", isDirectory: true)
        let compiled = compiledDirectory.appendingPathComponent("\(Self.modelResourceName)-\(Self.cacheVersion).mlmodelc", isDirectory: true)
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        if fm.fileExists(atPath: compiled.path), let loaded = try? MLModel(contentsOf: compiled, configuration: configuration) {
            model = loaded
            return loaded
        }
        do {
            // The model ships under a neutral extension so neither build system rewrites it;
            // Core ML needs the .mlpackage name to compile it.
            try fm.createDirectory(at: compiledDirectory, withIntermediateDirectories: true)
            let staging = compiledDirectory.appendingPathComponent("\(Self.modelResourceName).mlpackage", isDirectory: true)
            try? fm.removeItem(at: staging)
            try fm.copyItem(at: packaged, to: staging)
            let temporary = try MLModel.compileModel(at: staging)
            try? fm.removeItem(at: compiled)
            try fm.moveItem(at: temporary, to: compiled)
            try? fm.removeItem(at: staging)
            model = try MLModel(contentsOf: compiled, configuration: configuration)
        } catch {
            Task { await DiagnosticsService.shared.record("Depth model unavailable: \(error.localizedDescription)") }
            model = nil
        }
        return model
    }

    private static func predict(model: MLModel, image: CGImage) -> CGImage? {
        let inputs = model.modelDescription.inputDescriptionsByName
        guard let input = inputs.first(where: { $0.value.type == .image }),
              let constraint = input.value.imageConstraint,
              let value = try? MLFeatureValue(cgImage: image, constraint: constraint,
                                              options: [.cropAndScale: VNImageCropAndScaleOption.scaleFill.rawValue]),
              let provider = try? MLDictionaryFeatureProvider(dictionary: [input.key: value]),
              let result = try? model.prediction(from: provider) else { return nil }
        for outputName in model.modelDescription.outputDescriptionsByName.keys.sorted() {
            guard let feature = result.featureValue(for: outputName) else { continue }
            var values: [Float]?
            var width = 0, height = 0
            if let buffer = feature.imageBufferValue {
                (values, width, height) = floats(from: buffer)
            } else if let array = feature.multiArrayValue, array.shape.count >= 2 {
                height = array.shape[array.shape.count - 2].intValue
                width = array.shape[array.shape.count - 1].intValue
                let count = width * height
                if count > 0, array.count >= count {
                    values = (0..<count).map { array[$0].floatValue }
                }
            }
            if let values, width > 0, height > 0, let map = normalizedGray(values, width: width, height: height) {
                // Depth Anything predicts relative inverse depth: larger already means nearer.
                return resize(map, width: image.width, height: image.height)
            }
        }
        return nil
    }

    private static func floats(from buffer: CVPixelBuffer) -> ([Float]?, Int, Int) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return (nil, 0, 0) }
        var out = [Float](repeating: 0, count: width * height)
        switch CVPixelBufferGetPixelFormatType(buffer) {
        case kCVPixelFormatType_OneComponent16Half:
            // Float16 is unavailable on Intel builds, so convert the half-precision bits by hand.
            for y in 0..<height {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt16.self)
                for x in 0..<width { out[y * width + x] = halfToFloat(row[x]) }
            }
        case kCVPixelFormatType_OneComponent32Float:
            for y in 0..<height {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: Float.self)
                for x in 0..<width { out[y * width + x] = row[x] }
            }
        case kCVPixelFormatType_OneComponent8:
            for y in 0..<height {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self)
                for x in 0..<width { out[y * width + x] = Float(row[x]) }
            }
        case kCVPixelFormatType_OneComponent16:
            for y in 0..<height {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt16.self)
                for x in 0..<width { out[y * width + x] = Float(row[x]) }
            }
        default:
            return (nil, 0, 0)
        }
        return (out, width, height)
    }

    static func halfToFloat(_ bits: UInt16) -> Float {
        let sign: UInt32 = UInt32(bits & 0x8000) << 16
        let exponent = Int((bits >> 10) & 0x1F)
        let mantissa = UInt32(bits & 0x3FF)
        if exponent == 0 {
            // Zero or subnormal.
            let value = Float(mantissa) / 1024 / 16384
            return sign != 0 ? -value : value
        }
        if exponent == 31 { return Float(bitPattern: sign | 0x7F80_0000 | (mantissa << 13)) }
        return Float(bitPattern: sign | (UInt32(exponent + 112) << 23) | (mantissa << 13))
    }

    /// Stretches values to 0...255 using the 2nd and 98th percentiles, so a few outliers don't flatten the map.
    static func normalizedGray(_ values: [Float], width: Int, height: Int) -> CGImage? {
        let finite = values.filter(\.isFinite)
        guard finite.count == values.count, finite.count == width * height, !finite.isEmpty else { return nil }
        let sorted = finite.sorted()
        let low = sorted[Int(Float(sorted.count - 1) * 0.02)]
        let high = sorted[Int(Float(sorted.count - 1) * 0.98)]
        guard high - low > 1e-6 else { return nil }
        let bytes = values.map { UInt8(max(0, min(255, (($0 - low) / (high - low)) * 255))) }
        return grayImage(bytes, width: width, height: height)
    }

    static func grayImage(_ bytes: [UInt8], width: Int, height: Int) -> CGImage? {
        guard bytes.count == width * height,
              let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    // MARK: Vision fallback

    private static func subjectMask(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([request])) != nil,
              let observation = request.results?.first,
              !observation.allInstances.isEmpty,
              let mask = try? observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler) else { return nil }
        // Soft edges avoid a cut-out look; a gentle ground gradient keeps the background from feeling flat.
        let context = CIContext(options: [.useSoftwareRenderer: false])
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let subject = CIImage(cvPixelBuffer: mask)
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(width, height) * 0.012])
            .cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
        let ground = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputColor0": CIColor(red: 0.35, green: 0.35, blue: 0.35),
            "inputPoint1": CIVector(x: 0, y: height), "inputColor1": CIColor(red: 0, green: 0, blue: 0)
        ])?.outputImage?.cropped(to: subject.extent) ?? CIImage(color: .black).cropped(to: subject.extent)
        let combined = subject.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: ground])
        guard let rgb = context.createCGImage(combined, from: subject.extent) else { return nil }
        return toGray(rgb)
    }

    static func smoothed(_ image: CGImage) -> CGImage? {
        let input = CIImage(cgImage: image)
        let radius = Double(max(image.width, image.height)) * 0.006
        let blurred = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: input.extent)
        guard let rgb = CIContext().createCGImage(blurred, from: input.extent) else { return nil }
        return toGray(rgb)
    }

    static func gradient(width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            // Bottom of the picture (y = height) is nearest.
            let value = UInt8(Float(y) / Float(max(height - 1, 1)) * 140)
            for x in 0..<width { bytes[y * width + x] = value }
        }
        return grayImage(bytes, width: width, height: height)
    }

    // MARK: Image helpers

    static func loadImage(_ url: URL, maximum: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximum
        ] as CFDictionary)
    }

    static func toGray(_ image: CGImage) -> CGImage? {
        resize(image, width: image.width, height: image.height)
    }

    static func resize(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func writePNG(_ image: CGImage, to url: URL) -> Bool {
        let temporary = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".png")
        guard let destination = CGImageDestinationCreateWithURL(temporary as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return false }
        do {
            try? FileManager.default.removeItem(at: url)
            try FileManager.default.moveItem(at: temporary, to: url)
            return true
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            return false
        }
    }
}
