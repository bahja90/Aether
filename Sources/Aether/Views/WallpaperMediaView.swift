import AppKit
import AVFoundation
import SwiftUI

struct WallpaperMediaView: View {
    let wallpaper: Wallpaper
    var playbackRate: Float = 1

    var body: some View {
        Group {
            if let url = wallpaper.sourceURL {
                if wallpaper.kind == .animated {
                    LoopingVideoView(url: url, playbackRate: playbackRate)
                } else if let image = NSImage(contentsOf: url) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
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

private struct LoopingVideoView: NSViewRepresentable {
    let url: URL
    let playbackRate: Float

    func makeNSView(context: Context) -> LoopingPlayerView {
        LoopingPlayerView(url: url, playbackRate: playbackRate)
    }

    func updateNSView(_ view: LoopingPlayerView, context: Context) {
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

    init(url: URL, playbackRate: Float) {
        super.init(frame: .zero)
        wantsLayer = true
        player.isMuted = true
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        player.playImmediately(atRate: playbackRate)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }

    func setPlaybackRate(_ rate: Float) {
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
