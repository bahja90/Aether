import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The one way Aether opens a picture or video it did not make itself (0.65.6, ADR 0016).
///
/// macOS's picture and video decoders are a regular target: a prepared file only has to be opened
/// once. Aether therefore looks at what a picture really is (not at its name), refuses the rarely
/// used formats and oversized pictures before decoding them, and never lets a movie load other
/// files or web addresses it points to. `Packaging/security-check.py` fails when a new
/// `AVURLAsset(url:` or `AVPlayerItem(url:` skips this file.
enum UntrustedMedia {
    enum Failure: LocalizedError, Equatable {
        case tooLarge(width: Int, height: Int)

        var errorDescription: String? {
            switch self {
            case .tooLarge:
                String(localized: "This picture is too large to open safely. Aether opens pictures up to 300 megapixels.")
            }
        }
    }

    // MARK: Pictures

    /// The picture formats Aether decodes, by what the file contains. Camera raw, Photoshop,
    /// PDF, SVG, icon and texture files are refused: nobody needs them as a wallpaper and their
    /// decoders are the least used ones.
    static let imageTypes: Set<String> = [
        UTType.jpeg.identifier, UTType.png.identifier, UTType.heic.identifier, UTType.heif.identifier,
        UTType.tiff.identifier, UTType.webP.identifier, UTType.gif.identifier, UTType.bmp.identifier,
        "public.heics", "public.avif", "public.mpo-image"
    ]
    /// 16384 × 16384 (the catalog's own limit) fits; a "decompression bomb" does not.
    static let maximumPixels = 300_000_000
    static let maximumSide = 65_535

    static func allowsPixels(width: Int, height: Int) -> Bool {
        guard width > 0, height > 0, width <= maximumSide, height <= maximumSide else { return false }
        return width * height <= maximumPixels
    }

    /// Checks a picture's real format and size from its header, before anything decodes it.
    /// Returns the size as shown (orientation applied), or nil when the file is not a readable picture.
    static func checkedImageSize(of url: URL) throws -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source) as String? else { return nil }
        guard imageTypes.contains(type) else { throw ImportFileType.Failure.unsupported(url.lastPathComponent) }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 else { return nil }
        guard allowsPixels(width: width, height: height) else { throw Failure.tooLarge(width: width, height: height) }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? (height, width) : (width, height)
    }

    /// True when the picture's pixels really decode (a small copy, never the full bitmap).
    static func decodes(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 64
        ] as CFDictionary) != nil
    }

    // MARK: Videos

    /// A QuickTime movie may point to other files or web addresses for its media. Wallpapers never
    /// need that, and following it would tell a stranger's server when the wallpaper plays.
    static let videoOptions: [String: Any] = [
        AVURLAssetReferenceRestrictionsKey: NSNumber(value: AVAssetReferenceRestrictions.forbidAll.rawValue)
    ]

    static func video(_ url: URL) -> AVURLAsset { AVURLAsset(url: url, options: videoOptions) }

    static func playerItem(_ url: URL) -> AVPlayerItem { AVPlayerItem(asset: video(url)) }

    // MARK: Files and links

    /// The real file behind `url`: a symbolic link is followed first, so the checks and the copy
    /// see the same file. Folders and special files (pipes, devices) are refused.
    static func regularFile(_ url: URL) throws -> URL {
        let isLink = (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
        let file = isLink ? url.resolvingSymlinksInPath() : url
        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ImportFileType.Failure.unsupported(url.lastPathComponent)
        }
        return file
    }

    /// An artist's website from a Scene or the catalog, or nil when the address could mislead or
    /// reach this network: only plain https to a public host, without a user name or port.
    static func artistLink(_ url: URL?) -> URL? {
        guard let url, url.absoluteString.count <= 200, url.port == nil, WallpaperPack.isRemoteHTTPS(url) else { return nil }
        return url
    }
}
