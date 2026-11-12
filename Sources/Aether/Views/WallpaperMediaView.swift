import AppKit
import AVFoundation
import SwiftUI

struct WallpaperMediaView: View {
    @EnvironmentObject private var preferences: AppPreferences
    let wallpaper: Wallpaper
    var playbackRate: Float = 1
    var scalingMode: WallpaperScalingMode = .fill
    var isPlaybackEnabled = true
    var onInterpolationStatus: ((String) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var mediaURL: URL? {
        wallpaper.playableURL
    }

    var body: some View {
        GeometryReader { geometry in
            media
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .allowsHitTesting(false)
    }

    private var media: some View {
        Group {
            if let url = mediaURL {
                if wallpaper.usesScene {
                    ScenePreview(url: url, effect: wallpaper.sceneEffect ?? .fog,
                                 mode: scalingMode, speed: playbackRate,
                                 playing: !reduceMotion && preferences.animatePreviews && isPlaybackEnabled && scenePhase == .active,
                                 fps: preferences.sceneFPS, crop: wallpaper.cropPosition ?? .center,
                                 layers: wallpaper.effectiveSceneLayers)
                        .id("\(url.path)-\(wallpaper.sceneEffect?.rawValue ?? "")-\(scalingMode.rawValue)")
                } else if wallpaper.kind == .animated {
                    if !isPlaybackEnabled || !preferences.animatePreviews || reduceMotion || scenePhase != .active {
                        VideoPosterView(wallpaper: wallpaper, mode: scalingMode)
                    } else {
                    LoopingVideoView(
                        url: url,
                        playbackRate: reduceMotion || !preferences.animatePreviews || !isPlaybackEnabled || scenePhase != .active ? 0 : playbackRate,
                        scalingMode: scalingMode,
                        onInterpolationStatus: onInterpolationStatus,
                        loopStart: wallpaper.loopStart,
                        loopEnd: wallpaper.loopEnd,
                        sourceSize: wallpaper.variants.first.map { CGSize(width: $0.pixelWidth, height: $0.pixelHeight) } ?? CGSize(width: 16, height: 9), crop: wallpaper.cropPosition ?? .center
                    )
                    }
                } else if let image = PreviewImageCache.image(at: url) {
                    GeometryReader { geometry in
                        let rect = CropLayout.frame(source: image.size, container: geometry.size,
                            mode: scalingMode, position: wallpaper.cropPosition ?? .center)
                        Image(nsImage: image).resizable()
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                    }
                } else {
                    placeholder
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
        .task(id: wallpaper.playableURL) {
            guard let url = wallpaper.playableURL else { return }
            image = await PreviewImageCache.videoPoster(at: url)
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

    func makeNSView(context: Context) -> NSView {
        if let view = try? MetalSceneView(url: url, effect: effect, mode: mode) { return view }
        let image = NSImageView()
        image.image = NSImage(contentsOf: url)
        image.imageScaling = .scaleProportionallyUpOrDown
        return image
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? MetalSceneView else { return }
        view.speed = speed
        view.crop = crop
        view.layers = layers
        view.frameRateLimit = fps
        view.setPlaying(playing)
    }
    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        (nsView as? MetalSceneView)?.setPlaying(false)
    }
}

private struct LoopingVideoView: NSViewRepresentable {
    let url: URL
    let playbackRate: Float
    let scalingMode: WallpaperScalingMode
    let onInterpolationStatus: ((String) -> Void)?
    let loopStart: Double?
    let loopEnd: Double?
    let sourceSize: CGSize
    let crop: CropPosition

    func makeNSView(context: Context) -> LoopingPlayerView {
        let view = LoopingPlayerView(
            url: url,
            playbackRate: playbackRate,
            loopStart: loopStart,
            loopEnd: loopEnd
        )
        view.playback.statusChanged = onInterpolationStatus
        onInterpolationStatus?(view.playback.status)
        view.setScalingMode(scalingMode)
        view.setCrop(crop, sourceSize: sourceSize)
        return view
    }

    func updateNSView(_ view: LoopingPlayerView, context: Context) {
        view.setScalingMode(scalingMode)
        view.setCrop(crop, sourceSize: sourceSize)
        view.configureIfNeeded(url: url, loopStart: loopStart, loopEnd: loopEnd)
        view.setPlaybackRate(playbackRate)
    }

    static func dismantleNSView(_ view: LoopingPlayerView, coordinator: ()) {
        view.stop()
    }
}

private final class LoopingPlayerView: NSView {
    private var mode: WallpaperScalingMode = .fill
    private var crop: CropPosition = .center
    private var sourceSize = CGSize(width: 16, height: 9)
    let playback: SmoothVideoPlayback
    private let playerLayer = AVPlayerLayer()
    private var currentURL: URL
    private var currentLoopStart: Double?
    private var currentLoopEnd: Double?

    init(url: URL, playbackRate: Float, loopStart: Double?, loopEnd: Double?) {
        currentURL = url
        currentLoopStart = loopStart
        currentLoopEnd = loopEnd
        playback = SmoothVideoPlayback(url: url, rate: playbackRate, loopStart: loopStart, loopEnd: loopEnd)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        playerLayer.player = playback.player
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)

    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        let rect = CropLayout.frame(source: sourceSize, container: bounds.size, mode: mode, position: crop)
        playerLayer.frame = CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }

    func setScalingMode(_ mode: WallpaperScalingMode) {
        self.mode = mode
        needsLayout = true
        playerLayer.videoGravity = mode == .fill ? .resizeAspectFill : .resizeAspect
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

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let screen = window?.screen { playback.setDisplayFPS(screen.maximumFramesPerSecond) }
    }

    func setPlaybackRate(_ rate: Float) { playback.setPlaybackRate(rate) }
    func stop() { playback.stop() }
}



private struct RemoteWallpaperThumbnail: View {
    let url: URL
    let mode: WallpaperScalingMode
    let colors: [Color]
    @State private var image: NSImage?
    var body: some View {
        GeometryReader { geometry in
            if let image {
                let rect = CropLayout.frame(source: image.size, container: geometry.size, mode: mode, position: .center)
                Image(nsImage: image).resizable().frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            } else {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .clipped()
        .task(id: url) {
            if let cached = PreviewImageCache.remoteThumbnail(for: url) { image = cached; return }
            guard let data = try? await RemoteWallpaperCatalog.thumbnail(url), !Task.isCancelled,
                  let decoded = NSImage(data: data) else { return }
            PreviewImageCache.storeRemoteThumbnail(decoded, for: url)
            image = decoded
        }
    }
}
