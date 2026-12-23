import AppKit

/// A noninteractive view above the existing image/video/Metal renderer.
/// Keeping the renderer as the content view preserves all playback controls.
@MainActor
final class WallpaperWatermarkView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var isOpaque: Bool { false }

    /// Lies exactly over the mark inside the picture (0.66). The plate is then darker, so the two
    /// texts don't mix.
    private var coversMark = false

    override func draw(_ dirtyRect: NSRect) {
        Self.drawMark(in: bounds, scale: coversMark ? max(bounds.width / BurnedInMark.plate.width, 0.01) : 1,
                      opacity: coversMark ? 0.94 : 0.64)
    }

    /// Puts the watermark above everything in `content`. When the picture has the mark inside it
    /// and all of it can be seen, the drawn one goes over it: effects, the clock or a trail can't
    /// hide it and there is one mark, not two. Otherwise it stands in the corner at `corner`.
    /// `picture` is nil when the display shows only a part of it (Span Across Displays).
    static func add(to content: NSView, for wallpaper: Wallpaper, picture: CGSize?, mode: WallpaperScalingMode,
                    crop: CropPosition, corner: CGPoint, visible: CGRect? = nil) -> WallpaperWatermarkView {
        let view = WallpaperWatermarkView(frame: .zero)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.wantsLayer = true
        content.addSubview(view, positioned: .above, relativeTo: nil)
        let burnedIn = wallpaper.hasBurnedInMark ? picture.flatMap {
            BurnedInMark.frame(picture: $0, on: content.bounds.size, mode: mode, crop: crop, visible: visible)
        } : nil
        if let burnedIn {
            view.coversMark = true
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: burnedIn.minX),
                view.topAnchor.constraint(equalTo: content.topAnchor, constant: burnedIn.minY),
                view.widthAnchor.constraint(equalToConstant: burnedIn.width),
                view.heightAnchor.constraint(equalToConstant: burnedIn.height)
            ])
        } else {
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: corner.x),
                view.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -corner.y),
                view.widthAnchor.constraint(equalToConstant: BurnedInMark.plate.width),
                view.heightAnchor.constraint(equalToConstant: BurnedInMark.plate.height)
            ])
        }
        return view
    }

    private static func drawMark(in rect: CGRect, scale: CGFloat, opacity: CGFloat = 0.64) {
        let plate = CGRect(x: rect.minX, y: rect.minY,
                           width: min(rect.width, 360 * scale), height: min(rect.height, 76 * scale))
        NSColor.black.withAlphaComponent(opacity).setFill()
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

