import AppKit
import AVFoundation
import SwiftUI

struct WallpaperMediaView: View {
    @EnvironmentObject private var preferences: AppPreferences
    let wallpaper: Wallpaper
    var scalingMode: WallpaperScalingMode = .fill
    var isPlaybackEnabled = true
    /// Living Scenes settings for a depth preview of a still (detail views only).
    var living: LivingSceneSettings? = nil
    var depthAllowed = true
    /// Draw the clock inside the preview (Studio's clock designer).
    var showsClock = false
    /// Always a plain still or video poster, never the Metal effects preview: for small
    /// thumbnails in grids and lists, where many Metal views would cost memory.
    var stillThumbnail = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var livingDepth: Bool {
        wallpaper.kind == .staticImage && depthAllowed && (living?.depthEnabled ?? false)
    }

    private var mediaURL: URL? {
        wallpaper.playableURL
    }

    var body: some View {
        GeometryReader { geometry in
            media(size: geometry.size)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .allowsHitTesting(false)
    }

    /// A small card for a downloaded Aether picture shows the catalog's small picture, which is
    /// already cached, instead of decoding the full 5K file (about 3 s on battery).
    private func usesSmallPicture(size: CGSize) -> Bool {
        wallpaper.kind == .staticImage && wallpaper.remoteAsset != nil && wallpaper.cropPosition == nil
            && max(size.width, size.height) > 0 && max(size.width, size.height) <= 480
    }

    private func media(size: CGSize) -> some View {
        Group {
            if let url = mediaURL {
                if !stillThumbnail && (wallpaper.usesScene || livingDepth || (wallpaper.activeLook != nil && wallpaper.kind == .staticImage) || (showsClock && wallpaper.kind == .staticImage)) {
                    ScenePreview(url: url, effect: wallpaper.sceneEffect ?? .fog,
                                 mode: scalingMode, speed: 1,
                                 playing: !reduceMotion && preferences.animatePreviews && isPlaybackEnabled && scenePhase == .active,
                                 fps: preferences.sceneFPS, crop: wallpaper.cropPosition ?? .center,
                                 layers: wallpaper.effectiveSceneLayers,
                                 living: living ?? LivingSceneSettings(), depthAllowed: livingDepth, showsClock: showsClock,
                                 look: wallpaper.activeLook)
                        .id("\(url.path)-\(wallpaper.sceneEffect?.rawValue ?? "")-\(scalingMode.rawValue)")
                } else if wallpaper.kind == .animated {
                    if !isPlaybackEnabled || !preferences.animatePreviews || reduceMotion || scenePhase != .active {
                        VideoPosterView(wallpaper: wallpaper, mode: scalingMode)
                    } else {
                    LoopingVideoView(
                        url: url,
                        rate: wallpaper.effectivePlaybackRate,
                        scalingMode: scalingMode,
                        loopStart: wallpaper.loopStart,
                        loopEnd: wallpaper.loopEnd,
                        sourceSize: wallpaper.variants.first.map { CGSize(width: $0.pixelWidth, height: $0.pixelHeight) } ?? CGSize(width: 16, height: 9), crop: wallpaper.cropPosition ?? .center,
                        look: wallpaper.activeLook
                    )
                    }
                } else if usesSmallPicture(size: size), let asset = wallpaper.remoteAsset {
                    RemoteWallpaperThumbnail(url: asset.thumbnailURL, mode: scalingMode, colors: wallpaper.colors)
                } else {
                    StillPreviewView(url: url, mode: scalingMode, crop: wallpaper.cropPosition ?? .center,
                                     colors: wallpaper.colors)
                }
            } else if let asset = wallpaper.remoteAsset {
                RemoteWallpaperThumbnail(url: asset.thumbnailURL, mode: scalingMode, colors: wallpaper.colors)
            } else {
                placeholder
            }
        }
        .clipped()
    }

    private var placeholder: some View {
        LinearGradient(
            colors: wallpaper.colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// A still picture decoded off the main thread at the size it is shown, so scrolling a
/// gallery of 5K wallpapers never waits for a full-size decode.
private struct StillPreviewView: View {
    let url: URL
    let mode: WallpaperScalingMode
    let crop: CropPosition
    let colors: [Color]
    @Environment(\.displayScale) private var displayScale
    @State private var image: NSImage?

    var body: some View {
        GeometryReader { geometry in
            let pixels = max(geometry.size.width, geometry.size.height) * max(displayScale, 1)
            // 0.64.5: a picture already in memory is drawn at once, without the colour placeholder first.
            let ready = image ?? PreviewImageCache.cachedImage(at: url, maxPixel: PreviewImageCache.tier(forPixels: pixels))
            ZStack {
                if let image = ready {
                    let rect = CropLayout.frame(source: image.size, container: geometry.size, mode: mode, position: crop)
                    Image(nsImage: image).resizable().interpolation(.high)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                } else {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .task(id: "\(url.path)#\(PreviewImageCache.tier(forPixels: pixels))") {
                let wanted = PreviewImageCache.tier(forPixels: pixels)
                if let cached = PreviewImageCache.cachedImage(at: url, maxPixel: wanted) { image = cached; return }
                image = await PreviewImageCache.image(at: url, maxPixel: wanted)
            }
        }
        .clipped()
    }
}

private struct VideoPosterView: View {
    let wallpaper: Wallpaper
    let mode: WallpaperScalingMode
    @State private var image: NSImage?
    var body: some View {
        GeometryReader { geometry in
            if let image {
                let rect = CropLayout.frame(source: image.size, container: geometry.size, mode: mode,
                    position: wallpaper.cropPosition ?? .center)
                Image(nsImage: image).resizable().frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            } else {
                LinearGradient(colors: wallpaper.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .clipped()
        .task(id: "\(wallpaper.playableURL?.path ?? "")\(wallpaper.activeLook?.fileTag ?? "")") {
            guard let url = wallpaper.playableURL else { return }
            let poster = await PreviewImageCache.videoPoster(at: url)
            guard !Task.isCancelled else { return }
            image = wallpaper.activeLook.flatMap { poster?.applying($0) } ?? poster
        }
    }
}

private struct ScenePreview: NSViewRepresentable {
    let url: URL
    let effect: SceneEffect
    let mode: WallpaperScalingMode
    let speed: Float
    let playing: Bool
    let fps: Int
    let crop: CropPosition
    let layers: [SceneLayer]
    let living: LivingSceneSettings
    let depthAllowed: Bool
    var showsClock = false
    var look: ColorLook?

    func makeNSView(context: Context) -> NSView {
        // Previews never need more than 2400 px; the desktop keeps full resolution.
        if let view = try? MetalSceneView(url: url, effect: effect, mode: mode, previewMaxPixel: 2400) { return view }
        let image = NSImageView()
        image.image = PreviewImageCache.image(at: url)
        image.imageScaling = .scaleProportionallyUpOrDown
        return image
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? MetalSceneView else { return }
        view.speed = speed
        view.crop = crop
        view.layers = layers
        view.look = look
        view.frameRateLimit = fps
        view.depthAllowed = depthAllowed
        // Previews only tilt: no cursor trail; the clock only in Studio's designer.
        view.showsClock = showsClock
        view.living = living
        view.setPlaying(playing)
    }
    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        (nsView as? MetalSceneView)?.setPlaying(false)
    }
}

private struct LoopingVideoView: NSViewRepresentable {
    let url: URL
    let rate: Float
    let scalingMode: WallpaperScalingMode
    let loopStart: Double?
    let loopEnd: Double?
    let sourceSize: CGSize
    let crop: CropPosition
    var look: ColorLook?

    func makeNSView(context: Context) -> LoopingPlayerView {
        let view = LoopingPlayerView(
            url: url,
            loopStart: loopStart,
            loopEnd: loopEnd
        )
        view.playback.setRate(rate)
        view.playback.setLook(look)
        view.setScalingMode(scalingMode)
        view.setCrop(crop, sourceSize: sourceSize)
        return view
    }

    func updateNSView(_ view: LoopingPlayerView, context: Context) {
        view.playback.setRate(rate)
        view.playback.setLook(look)
        view.setScalingMode(scalingMode)
        view.setCrop(crop, sourceSize: sourceSize)
        view.configureIfNeeded(url: url, loopStart: loopStart, loopEnd: loopEnd)
    }

    static func dismantleNSView(_ view: LoopingPlayerView, coordinator: ()) {
        view.stop()
    }
}

private final class LoopingPlayerView: NSView {
    private var mode: WallpaperScalingMode = .fill
    private var crop: CropPosition = .center
    private var sourceSize = CGSize(width: 16, height: 9)
    let playback: OriginalVideoPlayback
    private let surface: VideoSurfaceView
    private var currentURL: URL
    private var currentLoopStart: Double?
    private var currentLoopEnd: Double?

    init(url: URL, loopStart: Double?, loopEnd: Double?) {
        currentURL = url
        currentLoopStart = loopStart
        currentLoopEnd = loopEnd
        playback = OriginalVideoPlayback(url: url, loopStart: loopStart, loopEnd: loopEnd)
        surface = VideoSurfaceView(player: playback.player)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        addSubview(surface)

    }

    required init?(coder: NSCoder) { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutVideo()
    }
    override func layout() {
        super.layout()
        layoutVideo()
    }
    private func layoutVideo() {
        let rect = CropLayout.frame(source: sourceSize, container: bounds.size, mode: mode, position: crop)
        surface.frame = CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }

    func setScalingMode(_ mode: WallpaperScalingMode) {
        self.mode = mode
        needsLayout = true
    }

    func setCrop(_ position: CropPosition, sourceSize: CGSize) {
        crop = position; self.sourceSize = sourceSize; needsLayout = true
    }

    func configureIfNeeded(url: URL, loopStart: Double?, loopEnd: Double?) {
        guard url != currentURL || loopStart != currentLoopStart || loopEnd != currentLoopEnd else { return }
        currentURL = url
        currentLoopStart = loopStart
        currentLoopEnd = loopEnd
        playback.configure(url: url, loopStart: loopStart, loopEnd: loopEnd)
    }

    func stop() { playback.stop() }
}



private struct RemoteWallpaperThumbnail: View {
    let url: URL
    let mode: WallpaperScalingMode
    let colors: [Color]
    @Environment(\.displayScale) private var displayScale
    @State private var image: NSImage?
    var body: some View {
        GeometryReader { geometry in
            // 0.64.5: decoded at the card's own size (640 px for a card on a Retina screen instead
            // of 960 px), and a picture already in memory is drawn at once, without the placeholder.
            let tier = PreviewImageCache.tier(forPixels: max(geometry.size.width, geometry.size.height) * max(displayScale, 1))
            let ready = image ?? PreviewImageCache.remoteThumbnail(for: url, maxPixel: tier)
            ZStack {
                if let image = ready {
                    let rect = CropLayout.frame(source: image.size, container: geometry.size, mode: mode, position: .center)
                    Image(nsImage: image).resizable().frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                } else {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .task(id: "\(url.absoluteString)#\(tier)") {
                if let cached = PreviewImageCache.remoteThumbnail(for: url, maxPixel: tier) { image = cached; return }
                guard let data = try? await RemoteWallpaperCatalog.thumbnail(url), !Task.isCancelled,
                      let decoded = await PreviewImageCache.decodeThumbnail(data, maxPixel: tier),
                      !Task.isCancelled else { return }
                PreviewImageCache.storeRemoteThumbnail(decoded, for: url, tier: tier)
                image = decoded
            }
        }
        .clipped()
    }
}

