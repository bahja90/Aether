import AppKit

/// Draws the desktop clock into a small transparent image. The renderer redraws it only when the text changes.
enum ClockFace {
    struct Lines: Equatable { var time: String; var date: String?; var greeting: String? = nil; var event: String? = nil }

    /// "Good morning" … "Good night" for the hour, with the optional name.
    static func greeting(hour: Int, name: String) -> String {
        let base: String
        switch hour {
        case 5..<12: base = String(localized: "Good morning")
        case 12..<17: base = String(localized: "Good afternoon")
        case 17..<22: base = String(localized: "Good evening")
        default: base = String(localized: "Good night")
        }
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        return clean.isEmpty ? base : base + ", " + clean
    }

    /// Follows the Mac's language, region and 12/24-hour setting.
    static func lines(for date: Date, settings: ClockSettings, locale: Locale = .autoupdatingCurrent,
                      timeZone: TimeZone = .autoupdatingCurrent, nextEvent: NextEvent? = nil) -> Lines {
        let time = DateFormatter()
        time.locale = locale
        time.timeZone = timeZone
        time.setLocalizedDateFormatFromTemplate(settings.showsSeconds ? "jmmss" : "jmm")
        var dateText: String?
        if settings.showsDate {
            let day = DateFormatter()
            day.locale = locale
            day.timeZone = timeZone
            day.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
            dateText = day.string(from: date)
        }
        var greetingText: String?
        if settings.showsGreeting {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            greetingText = greeting(hour: calendar.component(.hour, from: date), name: settings.greetingName)
        }
        let eventText = settings.showsNextEvent ? nextEvent?.line(now: date, locale: locale, timeZone: timeZone) : nil
        return Lines(time: time.string(from: date), date: dateText, greeting: greetingText, event: eventText)
    }

    enum Alignment { case leading, center, trailing }

    static func alignment(for placement: ClockPlacement) -> Alignment {
        switch placement {
        case .bottomLeft, .topLeft: .leading
        case .bottomRight, .topRight: .trailing
        case .top, .center: .center
        }
    }

    /// Renders the clock. `pointHeight` is the screen height in points, `scale` its backing scale.
    /// Returns the image and its size in points.
    static func render(_ lines: Lines, settings: ClockSettings, pointHeight: CGFloat, scale: CGFloat) -> (CGImage, CGSize)? {
        guard pointHeight > 0, scale > 0 else { return nil }
        let timeSize = max(24, pointHeight * 0.105 * CGFloat(settings.safeSize))
        let dateSize = max(11, timeSize * 0.2)
        let fonts = fonts(for: settings.style, timeSize: timeSize, dateSize: dateSize)
        let paragraph = NSMutableParagraphStyle()
        switch alignment(for: settings.placement) {
        case .leading: paragraph.alignment = .left
        case .center: paragraph.alignment = .center
        case .trailing: paragraph.alignment = .right
        }
        let colorChoice = settings.resolvedColor
        let base = colorChoice.colors.first ?? SIMD3<Float>(1, 1, 1)
        // Gradients draw white glyphs first and tint them below; solid colours draw directly.
        let ink = colorChoice.isGradient ? NSColor(white: 1, alpha: 0.96)
            : NSColor(srgbRed: CGFloat(base.x), green: CGFloat(base.y), blue: CGFloat(base.z), alpha: 0.96)
        let softInk = ink.withAlphaComponent(colorChoice.isDark ? 0.88 : 0.82)
        let timeText = NSAttributedString(string: lines.time, attributes: [
            .font: fonts.time, .foregroundColor: ink, .paragraphStyle: paragraph,
            .kern: settings.style == .thin ? timeSize * 0.01 : 0
        ])
        let dateText = lines.date.map {
            NSAttributedString(string: $0, attributes: [
                .font: fonts.date, .foregroundColor: softInk, .paragraphStyle: paragraph,
                .kern: dateSize * 0.04
            ])
        }
        let greetingSize = max(12, timeSize * 0.24)
        let greetingText = lines.greeting.map {
            NSAttributedString(string: $0, attributes: [
                .font: NSFont(descriptor: fonts.date.fontDescriptor, size: greetingSize) ?? fonts.date, .foregroundColor: softInk, .paragraphStyle: paragraph
            ])
        }
        let eventSize = max(11, timeSize * 0.19)
        let eventText = lines.event.map {
            NSAttributedString(string: $0, attributes: [
                .font: NSFont(descriptor: fonts.date.fontDescriptor, size: eventSize) ?? fonts.date,
                .foregroundColor: softInk.withAlphaComponent(colorChoice.isDark ? 0.8 : 0.74), .paragraphStyle: paragraph
            ])
        }
        let unlimited = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let timeBounds = timeText.boundingRect(with: unlimited, options: [.usesLineFragmentOrigin, .usesFontLeading])
        let dateBounds = dateText?.boundingRect(with: unlimited, options: [.usesLineFragmentOrigin, .usesFontLeading]) ?? .zero
        let greetingBounds = greetingText?.boundingRect(with: unlimited, options: [.usesLineFragmentOrigin, .usesFontLeading]) ?? .zero
        let eventBounds = eventText?.boundingRect(with: unlimited, options: [.usesLineFragmentOrigin, .usesFontLeading]) ?? .zero
        let eventGap = eventText == nil ? 0 : timeSize * 0.06
        let gap = dateText == nil ? 0 : timeSize * 0.05
        let greetingGap = greetingText == nil ? 0 : timeSize * 0.02
        let padding = timeSize * 0.3 // room for the glow
        let contentWidth = ceil(max(timeBounds.width, dateBounds.width, greetingBounds.width, eventBounds.width))
        let size = CGSize(width: contentWidth + padding * 2,
                          height: ceil(greetingBounds.height + greetingGap + timeBounds.height + gap + dateBounds.height
                                       + eventGap + eventBounds.height) + padding * 2)
        let pixelWidth = Int(size.width * scale), pixelHeight = Int(size.height * scale)
        guard pixelWidth > 0, pixelHeight > 0, pixelWidth < 8192, pixelHeight < 8192 else { return nil }

        // Pass 1: the text alone, so the gradient style can tint just the glyphs.
        guard let glyphs = bitmap(width: pixelWidth, height: pixelHeight) else { return nil }
        glyphs.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: glyphs, flipped: false)
        // AppKit draws bottom-up: the event goes at the bottom, then the date, then the time.
        let eventRect = CGRect(x: padding, y: padding, width: contentWidth, height: eventBounds.height)
        let dateRect = CGRect(x: padding, y: eventRect.maxY + eventGap, width: contentWidth, height: dateBounds.height)
        let timeRect = CGRect(x: padding, y: padding + dateBounds.height + gap, width: contentWidth, height: timeBounds.height)
        let greetingRect = CGRect(x: padding, y: timeRect.maxY + greetingGap, width: contentWidth, height: greetingBounds.height)
        timeText.draw(in: timeRect)
        dateText?.draw(in: dateRect)
        greetingText?.draw(in: greetingRect)
        eventText?.draw(in: eventRect)
        NSGraphicsContext.restoreGraphicsState()
        if colorChoice.isGradient {
            glyphs.setBlendMode(.sourceIn)
            let colors = colorChoice.colors.map { CGColor(red: CGFloat($0.x), green: CGFloat($0.y), blue: CGFloat($0.z), alpha: 1) }
            let locations: [CGFloat] = colors.indices.map { CGFloat($0) / CGFloat(max(colors.count - 1, 1)) }
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations) {
                glyphs.drawLinearGradient(gradient, start: CGPoint(x: padding, y: 0),
                                          end: CGPoint(x: size.width - padding, y: size.height), options: [])
            }
        }
        guard let text = glyphs.makeImage() else { return nil }

        // Pass 2: soft shadow for legibility on bright artwork, then the glyphs.
        guard let final = bitmap(width: pixelWidth, height: pixelHeight) else { return nil }
        final.setShadow(offset: .zero, blur: timeSize * 0.12 * scale,
                        color: colorChoice.isDark ? CGColor(gray: 1, alpha: 0.5) : CGColor(gray: 0, alpha: 0.45))
        final.draw(text, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        final.setShadow(offset: .zero, blur: 0, color: nil)
        final.draw(text, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        guard let image = final.makeImage() else { return nil }
        return (image, size)
    }

    private static func bitmap(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func fonts(for style: ClockStyle, timeSize: CGFloat, dateSize: CGFloat) -> (time: NSFont, date: NSFont) {
        func designed(_ font: NSFont, _ design: NSFontDescriptor.SystemDesign) -> NSFont {
            font.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: font.pointSize) } ?? font
        }
        switch style {
        case .thin:
            return (NSFont.systemFont(ofSize: timeSize, weight: .ultraLight), NSFont.systemFont(ofSize: dateSize, weight: .medium))
        case .bold:
            return (NSFont.systemFont(ofSize: timeSize, weight: .heavy), NSFont.systemFont(ofSize: dateSize, weight: .semibold))
        case .rounded:
            return (designed(NSFont.systemFont(ofSize: timeSize, weight: .semibold), .rounded),
                    designed(NSFont.systemFont(ofSize: dateSize, weight: .medium), .rounded))
        case .serif:
            return (designed(NSFont.systemFont(ofSize: timeSize, weight: .regular), .serif),
                    designed(NSFont.systemFont(ofSize: dateSize, weight: .regular), .serif))
        }
    }

    /// Where the clock goes, in unit coordinates of the view (origin top-left), keeping clear of
    /// the menu bar, notch and Dock. `insets` are top, left, bottom, right in points.
    static func frame(for placement: ClockPlacement, clockSize: CGSize, viewSize: CGSize,
                      insets: NSEdgeInsets) -> CGRect {
        guard viewSize.width > 0, viewSize.height > 0 else { return .zero }
        let marginX = viewSize.width * 0.05
        let top = insets.top + viewSize.height * 0.06
        let bottom = insets.bottom + viewSize.height * 0.07
        let left = insets.left + marginX, right = insets.right + marginX
        let anchor = placement.anchor
        let x = left + CGFloat(anchor.x) * max(0, viewSize.width - left - right - clockSize.width)
        let y = top + CGFloat(anchor.y) * max(0, viewSize.height - top - bottom - clockSize.height)
        return CGRect(x: x / viewSize.width, y: y / viewSize.height,
                      width: clockSize.width / viewSize.width, height: clockSize.height / viewSize.height)
    }
}
