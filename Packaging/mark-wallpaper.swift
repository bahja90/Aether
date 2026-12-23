#!/usr/bin/env swift
// Makes the public copy of an Aether wallpaper: the same picture or video, at the same size, with
// the Aether Engine watermark inside it. Runs on a Mac; needs nothing besides Xcode.
//
//   swift Packaging/mark-wallpaper.swift original.mp4 marked.mp4
//   swift Packaging/mark-wallpaper.swift original.heic marked.jpg
//
// The Observatory makes the copies of ordinary pictures by itself. Use this for videos, and for
// pictures the browser can't open, then choose the result under "Watermarked copy".
// The original is only read. An existing output file is not replaced.
//
// The place and size of the mark must stay the same as in Sources/Aether/Services/BurnedInMark.swift
// and dist/admin/mark.js on the website.
import AppKit
import AVFoundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

/// From the top left corner.
func markFrame(in picture: CGSize) -> (rect: CGRect, scale: CGFloat) {
    let scale = max(1, picture.width / 1600)
    let width = min(picture.width, 360 * scale), height = min(picture.height, 76 * scale)
    return (CGRect(x: min(picture.width * 0.08, picture.width - width),
                   y: max(0, picture.height * 0.9 - height), width: width, height: height), scale)
}

/// Draws into a context whose origin is the bottom left corner.
func drawMark(in context: CGContext, picture: CGSize, icon: NSImage) {
    let (frame, scale) = markFrame(in: picture)
    let plate = CGRect(x: frame.minX, y: picture.height - frame.maxY, width: frame.width, height: frame.height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSColor.black.withAlphaComponent(0.64).setFill()
    NSBezierPath(roundedRect: plate, xRadius: 8 * scale, yRadius: 8 * scale).fill()
    icon.draw(in: CGRect(x: plate.minX + 10 * scale, y: plate.midY - 20 * scale, width: 40 * scale, height: 40 * scale))
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byWordWrapping
    NSAttributedString(string: "Aether Engine\nSupport this art. Choose Support This Art in Aether Engine to remove this watermark.", attributes: [
        .font: NSFont.systemFont(ofSize: 11 * scale, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: style
    ]).draw(with: CGRect(x: plate.minX + 60 * scale, y: plate.minY + 8 * scale,
                         width: max(1, plate.width - 72 * scale), height: plate.height - 16 * scale),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
    NSGraphicsContext.restoreGraphicsState()
}

func canvas(_ size: CGSize, space: CGColorSpace, deep: Bool = false) -> CGContext {
    guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: deep ? 16 : 8,
                                  bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { stop("Not enough memory for a picture of this size.") }
    return context
}

func markPicture(_ input: URL, _ output: URL, icon: NSImage) {
    let types: [String: UTType] = ["png": .png, "jpg": .jpeg, "jpeg": .jpeg]
    guard let type = types[output.pathExtension.lowercased()] else { stop("The output must end in .png or .jpg.") }
    guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
          let original = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
    else { stop("This picture can't be opened.") }
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    guard (properties?[kCGImagePropertyOrientation] as? Int ?? 1) == 1 else {
        stop("This picture is stored rotated. Save it upright first (Preview: rotate twice and export).")
    }
    let size = CGSize(width: original.width, height: original.height)
    let space = original.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
    let context = canvas(size, space: space, deep: type == .png && original.bitsPerComponent > 8)
    context.draw(original, in: CGRect(origin: .zero, size: size))
    drawMark(in: context, picture: size, icon: icon)
    guard let marked = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil)
    else { stop("The copy could not be made.") }
    CGImageDestinationAddImage(destination, marked, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { stop("The copy could not be saved.") }
}

func markVideo(_ input: URL, _ output: URL, icon: NSImage) async throws {
    guard ["mp4", "mov"].contains(output.pathExtension.lowercased()) else { stop("The output must end in .mp4 or .mov.") }
    let video = AVURLAsset(url: input, options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
    guard let track = try await video.loadTracks(withMediaType: .video).first else { stop("There is no video in this file.") }
    let (naturalSize, transform, formats, traits) = try await track.load(.naturalSize, .preferredTransform, .formatDescriptions, .mediaCharacteristics)
    guard !traits.contains(.containsHDRVideo) else { stop("HDR videos aren't supported: the colours would change.") }
    let shown = CGRect(origin: .zero, size: naturalSize).applying(transform)
    let size = CGSize(width: abs(shown.width).rounded(), height: abs(shown.height).rounded())

    let context = canvas(size, space: CGColorSpace(name: CGColorSpace.sRGB)!)
    drawMark(in: context, picture: size, icon: icon)
    guard let drawn = context.makeImage() else { stop("The mark could not be drawn.") }
    let mark = CIImage(cgImage: drawn)
    // Blend like the still pictures and the app do; Core Image's linear default makes the plate much lighter.
    let blending = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    let composition = try await AVMutableVideoComposition.videoComposition(with: video) { request in
        request.finish(with: mark.composited(over: request.sourceImage).cropped(to: request.sourceImage.extent), context: blending)
    }
    composition.renderSize = size

    let isHEVC = formats.contains { CMFormatDescriptionGetMediaSubType($0) == kCMVideoCodecType_HEVC }
    guard let export = AVAssetExportSession(asset: video, presetName: isHEVC ? AVAssetExportPresetHEVCHighestQuality : AVAssetExportPresetHighestQuality)
    else { stop("This video can't be exported.") }
    export.videoComposition = composition
    export.outputURL = output
    export.outputFileType = output.pathExtension.lowercased() == "mov" ? .mov : .mp4
    export.shouldOptimizeForNetworkUse = true
    await export.export()
    guard export.status == .completed else { stop("The copy could not be made: \(export.error?.localizedDescription ?? "unknown error")") }

    // The copy must be the same video: same size, same length.
    let copy = AVURLAsset(url: output)
    guard let copied = try await copy.loadTracks(withMediaType: .video).first else { stop("The copy has no video.") }
    let copiedSize = try await copied.load(.naturalSize)
    let lengths = (try await video.load(.duration).seconds, try await copy.load(.duration).seconds)
    guard copiedSize == size, abs(lengths.0 - lengths.1) < 0.1 else {
        stop("The copy differs from the original (\(copiedSize) instead of \(size), \(lengths.1) s instead of \(lengths.0) s). Don't publish it.")
    }
}

let arguments = CommandLine.arguments.dropFirst()
guard arguments.count == 2, let first = arguments.first, let last = arguments.last else {
    stop("Usage: swift Packaging/mark-wallpaper.swift <original> <marked copy>")
}
let input = URL(fileURLWithPath: first), output = URL(fileURLWithPath: last)
guard FileManager.default.isReadableFile(atPath: input.path) else { stop("\(first) can't be read.") }
guard !FileManager.default.fileExists(atPath: output.path) else { stop("\(last) already exists. Choose another name.") }
let branding = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Branding/AetherIcon-source.png")
guard let icon = NSImage(contentsOf: branding) else { stop("Packaging/Branding/AetherIcon-source.png is missing.") }

if ["mp4", "mov", "m4v"].contains(input.pathExtension.lowercased()) {
    try await markVideo(input, output, icon: icon)
} else {
    markPicture(input, output, icon: icon)
}
let bytes = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
print("Made \(output.path) (\(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)))")
