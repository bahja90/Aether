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
        let plate = CGRect(x: rect.minX, y: rect.minY,
                           width: min(rect.width, 360 * scale), height: min(rect.height, 76 * scale))
        NSColor.black.withAlphaComponent(0.64).setFill()
        NSBezierPath(roundedRect: plate, xRadius: 8 * scale, yRadius: 8 * scale).fill()
        if let icon = NSApplication.shared.applicationIconImage {
            icon.draw(in: CGRect(x: plate.minX + 10 * scale, y: plate.midY - 20 * scale,
                                 width: 40 * scale, height: 40 * scale))
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        let text = NSAttributedString(string: "Aether Engine\nSupport this art. Choose Support This Art in Aether Engine to remove this watermark.", attributes: [
            .font: NSFont.systemFont(ofSize: 11 * scale, weight: .medium),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style
        ])
        text.draw(with: CGRect(x: plate.minX + 60 * scale, y: plate.minY + 8 * scale,
                               width: max(1, plate.width - 72 * scale), height: plate.height - 16 * scale),
                  options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    /// Create a separate watermarked poster; never rewrite the source media.
    static func posterCopy(of image: CGImage) throws -> CGImage {
        guard let context = CGContext(data: nil, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let scale = max(1, CGFloat(image.width) / 1600)
        // 0.64.5: a little further from the edges, so the lock screen never cuts the mark off.
        let inset = max(20 * scale, CGFloat(min(image.width, image.height)) * 0.035)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        drawMark(in: CGRect(x: inset, y: inset, width: 360 * scale, height: 76 * scale), scale: scale)
        NSGraphicsContext.restoreGraphicsState()
        guard let result = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        return result
    }
}

