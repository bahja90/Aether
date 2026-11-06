import AppKit
import AVFoundation
import SwiftUI

struct WallpaperMediaView: View {
    @EnvironmentObject private var preferences: AppPreferences
    let wallpaper: Wallpaper
    var playbackRate: Float = 1
    var scalingMode: WallpaperScalingMode = .fill
    var isPlaybackEnabled = true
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
                                 fps: preferences.sceneFPS)
                        .id("\(url.path)-\(wallpaper.sceneEffect?.rawValue ?? "")-\(scalingMode.rawValue)")
                } else if wallpaper.kind == .animated {
                    LoopingVideoView(
                        url: url,
                        playbackRate: reduceMotion || !preferences.animatePreviews || !isPlaybackEnabled || scenePhase != .active ? 0 : playbackRate,
                        scalingMode: scalingMode,
                        loopStart: wallpaper.loopStart,
                        loopEnd: wallpaper.loopEnd
                    )
                } else if let image = NSImage(contentsOf: url) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: scalingMode == .fill ? .fill : .fit)
                } else {
                    placeholder
                }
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

private struct ScenePreview: NSViewRepresentable {
    let url: URL
    let effect: SceneEffect
    let mode: WallpaperScalingMode
    let speed: Float
    let playing: Bool
    let fps: Int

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
        view.preferredFramesPerSecond = fps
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
    let loopStart: Double?
    let loopEnd: Double?

    func makeNSView(context: Context) -> LoopingPlayerView {
        let view = LoopingPlayerView(
            url: url,
            playbackRate: playbackRate,
            loopStart: loopStart,
            loopEnd: loopEnd
        )
        view.setScalingMode(scalingMode)
        return view
    }

    func updateNSView(_ view: LoopingPlayerView, context: Context) {
        view.setScalingMode(scalingMode)
        view.configureIfNeeded(url: url, loopStart: loopStart, loopEnd: loopEnd)
        view.setPlaybackRate(playbackRate)
    }

    static func dismantleNSView(_ view: LoopingPlayerView, coordinator: ()) {
        view.stop()
    }
}

private final class LoopingPlayerView: NSView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private let playerLayer = AVPlayerLayer()
    private var currentURL: URL
    private var currentLoopStart: Double?
    private var currentLoopEnd: Double?

    init(url: URL, playbackRate: Float, loopStart: Double?, loopEnd: Double?) {
        currentURL = url
        currentLoopStart = loopStart
        currentLoopEnd = loopEnd
        super.init(frame: .zero)
        wantsLayer = true
        player.isMuted = true
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
        installLooper(url: url, loopStart: loopStart, loopEnd: loopEnd)
        if playbackRate > 0 { player.playImmediately(atRate: playbackRate) }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }

    func setScalingMode(_ mode: WallpaperScalingMode) {
        playerLayer.videoGravity = mode == .fill ? .resizeAspectFill : .resizeAspect
    }

    func configureIfNeeded(url: URL, loopStart: Double?, loopEnd: Double?) {
        guard url != currentURL || loopStart != currentLoopStart || loopEnd != currentLoopEnd else { return }
        currentURL = url
        currentLoopStart = loopStart
        currentLoopEnd = loopEnd
        let rate = player.rate
        installLooper(url: url, loopStart: loopStart, loopEnd: loopEnd)
        if rate > 0 { player.playImmediately(atRate: rate) }
    }

    private func installLooper(url: URL, loopStart: Double?, loopEnd: Double?) {
        player.pause()
        looper?.disableLooping()
        player.removeAllItems()
        let item = AVPlayerItem(url: url)
        if let loopStart, let loopEnd, loopEnd > loopStart {
            let range = CMTimeRange(
                start: CMTime(seconds: loopStart, preferredTimescale: 600),
                end: CMTime(seconds: loopEnd, preferredTimescale: 600)
            )
            looper = AVPlayerLooper(player: player, templateItem: item, timeRange: range)
        } else {
            looper = AVPlayerLooper(player: player, templateItem: item)
        }
    }

    func setPlaybackRate(_ rate: Float) {
        guard rate > 0 else {
            player.pause()
            return
        }
        if player.timeControlStatus != .playing {
            player.play()
        }
        player.rate = rate
    }

    func stop() {
        player.pause()
        looper?.disableLooping()
    }
}
