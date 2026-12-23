import CoreGraphics

/// Where the watermark sits inside the public copies of Aether wallpapers (0.66).
///
/// The same numbers are in `dist/admin/mark.js` of the website (stills) and in
/// `Packaging/mark-wallpaper.swift` (videos). Published copies have the mark at this place, so
/// change all three together, and only with new copies.
enum BurnedInMark {
    static let plate = CGSize(width: 360, height: 76)

    /// The mark in a picture of this size, from the top left corner. 8% from the left and 10% from
    /// the bottom keep it clear of the Dock and of the sides a Mac's screen cuts off.
    static func frame(in picture: CGSize) -> CGRect {
        let scale = max(1, picture.width / 1600)
        let width = min(picture.width, plate.width * scale), height = min(picture.height, plate.height * scale)
        return CGRect(x: min(picture.width * 0.08, picture.width - width),
                      y: max(0, picture.height * 0.9 - height), width: width, height: height)
    }

    /// The mark on a display that shows the picture this way, from the display's top left corner.
    /// Nil when it isn't completely inside `visible` (cut off by the crop, or behind the Dock).
    static func frame(picture: CGSize, on display: CGSize, mode: WallpaperScalingMode, crop: CropPosition,
                      visible: CGRect? = nil) -> CGRect? {
        guard picture.width > 0, picture.height > 0 else { return nil }
        let shown = CropLayout.frame(source: picture, container: display, mode: mode, position: crop)
        guard shown.width > 0 else { return nil }
        let scale = shown.width / picture.width
        let mark = frame(in: picture)
        let result = CGRect(x: shown.minX + mark.minX * scale, y: shown.minY + mark.minY * scale,
                            width: mark.width * scale, height: mark.height * scale)
        let area = (visible ?? CGRect(origin: .zero, size: display)).insetBy(dx: -1, dy: -1)
        return area.contains(result) ? result : nil
    }
}
