import AppKit

/// A noninteractive view above the existing image/video/Metal renderer.
/// Keeping the renderer as the content view preserves all playback controls.
@MainActor
final class WallpaperWatermarkView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        Self.drawMark(in: bounds, scale: 1)
    }

    private static func drawMark(in rect: CGRect, scale: CGFloat) {
        let text = NSAttributedString(string: "Aether Engine", attributes: [
            .font: NSFont.systemFont(ofSize: 13 * scale, weight: .medium),
            .foregroundColor: NSColor.white
        ])
        let size = text.size()
        let plate = CGRect(x: rect.minX, y: rect.minY, width: size.width + 20 * scale, height: size.height + 12 * scale)
        NSColor.black.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: plate, xRadius: 6 * scale, yRadius: 6 * scale).fill()
        text.draw(at: CGPoint(x: plate.minX + 10 * scale, y: plate.minY + 6 * scale))
    }

    /// Create a separate watermarked poster; never rewrite the source media.
    static func posterCopy(of image: CGImage) throws -> CGImage {
        guard let context = CGContext(data: nil, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let scale = max(1, CGFloat(image.width) / 1600)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        drawMark(in: CGRect(x: 20 * scale, y: 20 * scale, width: 300 * scale, height: 44 * scale), scale: scale)
        NSGraphicsContext.restoreGraphicsState()
        guard let result = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        return result
    }
}
