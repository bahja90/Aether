import AppKit
import AVFoundation
import SwiftUI

@MainActor
final class WallpaperEngine: ObservableObject {
    @Published var playbackRate: Float = 1
    @Published var isMuted = true {
        didSet {
            desktopWindows.compactMap { $0.contentView as? PlayerDesktopView }
                .forEach { $0.player.isMuted = isMuted }
        }
    }
    @Published var pauseOnBattery = true
    @Published var pauseForFullScreenApps = true
    @Published private(set) var activeWallpaper: Wallpaper?
    @Published private(set) var status = "Ready"

    private var desktopWindows: [NSWindow] = []

    func apply(_ wallpaper: Wallpaper) {
        guard let url = wallpaper.sourceURL else {
            status = "Import a file to apply this preview"
            return
        }
        removeCurrentWallpaper()

        for screen in NSScreen.screens {
            let window = makeDesktopWindow(for: screen)
            if wallpaper.kind == .animated {
                installVideo(url: url, in: window)
            } else {
                installImage(url: url, in: window)
            }
            window.orderBack(nil)
            desktopWindows.append(window)
        }
        activeWallpaper = wallpaper
        status = "Applied to \(desktopWindows.count) display\(desktopWindows.count == 1 ? "" : "s")"
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        desktopWindows.compactMap { $0.contentView as? PlayerDesktopView }
            .forEach { $0.player.rate = rate }
    }

    func removeCurrentWallpaper() {
        desktopWindows.forEach { window in
            (window.contentView as? PlayerDesktopView)?.player.pause()
            window.orderOut(nil)
            window.close()
        }
        desktopWindows.removeAll()
        activeWallpaper = nil
    }

    private func makeDesktopWindow(for screen: NSScreen) -> NSWindow {
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.isOpaque = true
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        return window
    }

    private func installVideo(url: URL, in window: NSWindow) {
        let player = AVQueuePlayer()
        player.isMuted = isMuted
        let item = AVPlayerItem(url: url)
        let looper = AVPlayerLooper(player: player, templateItem: item)
        let view = PlayerDesktopView(player: player, looper: looper)
        window.contentView = view
        player.playImmediately(atRate: playbackRate)
    }

    private func installImage(url: URL, in window: NSWindow) {
        let view = NSImageView(frame: window.contentView?.bounds ?? .zero)
        view.imageScaling = .scaleProportionallyUpOrDown
        view.imageAlignment = .alignCenter
        view.image = NSImage(contentsOf: url)
        window.contentView = view
    }
}

private final class PlayerDesktopView: NSView {
    let player: AVQueuePlayer
    private let looper: AVPlayerLooper
    private let playerLayer = AVPlayerLayer()

    init(player: AVQueuePlayer, looper: AVPlayerLooper) {
        self.player = player
        self.looper = looper
        super.init(frame: .zero)
        wantsLayer = true
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }
}
