import AppKit
import AVFoundation
import CoreImage
import Foundation

/// Applies a `ColorLook` outside the scene renderer: to video frames while they play, and to
/// single pictures (the macOS desktop picture, screen savers, previews). Files are never changed.
enum ColorLookFilter {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// Core Image works with linear light; the look is defined on the values stored in the file, as
    /// in the scene shader, so the picture is brought there and back.
    static func apply(_ look: ColorLook, to image: CIImage) -> CIImage {
        guard !look.isNeutral else { return image }
        let rows = look.matrix.map { CIVector(x: CGFloat($0.x), y: CGFloat($0.y), z: CGFloat($0.z), w: 0) }
        let bias = look.matrix.map { CGFloat($0.w) }
        return image
            .applyingFilter("CILinearToSRGBToneCurve")
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": rows[0], "inputGVector": rows[1], "inputBVector": rows[2],
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: bias[0], y: bias[1], z: bias[2], w: 0)
            ])
            .applyingFilter("CIColorClamp")
            .applyingFilter("CISRGBToneCurveToLinear")
            .cropped(to: image.extent)
    }

    /// `image` with the look, or nil when it could not be drawn.
    static func apply(_ look: ColorLook, to image: CGImage) -> CGImage? {
        guard !look.isNeutral else { return image }
        let source = CIImage(cgImage: image)
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)
        return context.createCGImage(apply(look, to: source), from: source.extent, format: .RGBA8, colorSpace: space)
    }
}

extension NSImage {
    /// A copy with the look, at the same size; nil when it could not be drawn.
    func applying(_ look: ColorLook) -> NSImage? {
        guard let bitmap = cgImage(forProposedRect: nil, context: nil, hints: nil),
              let coloured = ColorLookFilter.apply(look, to: bitmap) else { return nil }
        return NSImage(cgImage: coloured, size: size)
    }
}

/// The look of a playing video. The video filter reads it for every frame, so moving a slider
/// shows at once without loading the video again.
final class LiveColorLook: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: ColorLook

    init(_ look: ColorLook) { stored = look }

    var value: ColorLook {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }

    /// Runs every frame of `asset` through the look on the GPU. Used only for videos that have a
    /// look: all others keep playing straight from the decoder.
    func composition(for asset: AVAsset) async throws -> AVVideoComposition {
        let composition = try await AVMutableVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: { [self] request in
            request.finish(with: ColorLookFilter.apply(value, to: request.sourceImage), context: nil)
        })
        // Without these, macOS shows the filtered frames darker than the plain video, and those of
        // a file without colour tags too saturated. An HDR video plays in standard range with a look.
        composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        if #available(macOS 15, *) {
            composition.colorTransferFunction = AVVideoTransferFunction_IEC_sRGB
        } else {
            composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        }
        composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        return composition
    }
}
