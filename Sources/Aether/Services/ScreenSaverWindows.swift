import AppKit
import AVFoundation

/// The screen savers chosen per display (the Screen Saver page in the sidebar). Each one is its own window
/// above everything, so the desktop wallpaper underneath and its saved settings never change.
/// Displays without a screen saver of their own keep showing their desktop wallpaper, raised
/// above the windows as before.
@MainActor
final class ScreenSaverWindows {
    struct Pick {
        let displayID: String
        let wallpaper: Wallpaper
        let url: URL
        let screen: NSScreen
    }

    private var windows: [String: NSWindow] = [:]
    private var loopers: [String: AVPlayerLooper] = [:]
    private var players: [String: AVQueuePlayer] = [:]
    private var looks: [String: Task<Void, Never>] = [:]

    var shownDisplayIDs: Set<String> { Set(windows.keys) }

    func show(_ picks: [Pick]) {
        hide()
        for pick in picks {
            let window = NSWindow(contentRect: pick.screen.frame, styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.setFrame(pick.screen.frame, display: false)
            window.level = .screenSaver
            window.backgroundColor = .black
            window.isOpaque = true
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            let content = NSView(frame: CGRect(origin: .zero, size: pick.screen.frame.size))
            content.wantsLayer = true
            content.layer?.backgroundColor = NSColor.black.cgColor
            window.contentView = content
            if pick.wallpaper.kind == .animated {
                let player = AVQueuePlayer()
                player.isMuted = true
                player.preventsDisplaySleepDuringVideoPlayback = false
                let looper = AVPlayerLooper(player: player, templateItem: UntrustedMedia.playerItem(pick.url))
                if let look = pick.wallpaper.activeLook {
                    looks[pick.displayID] = Task { [weak looper] in
                        let composition = try? await LiveColorLook(look).composition(for: UntrustedMedia.video(pick.url))
                        guard !Task.isCancelled, let composition else { return }
                        for item in looper?.loopingPlayerItems ?? [] { item.videoComposition = composition }
                    }
                }
                let layer = AVPlayerLayer(player: player)
                layer.videoGravity = .resizeAspectFill
                layer.frame = content.bounds
                layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
                content.layer?.addSublayer(layer)
                players[pick.displayID] = player
                loopers[pick.displayID] = looper
                player.play()
            } else if let image = WallpaperEngine.desktopPicture(pick.url, pixelLimit: WallpaperEngine.pictureSize(at: pick.url).flatMap {
                MetalSceneView.desktopPixelLimit(imageSize: $0, screenPixels: WallpaperEngine.pixelSize(of: pick.screen), mode: .fill)
            }) {
                let layer = CALayer()
                layer.contents = pick.wallpaper.activeLook.flatMap { image.applying($0) } ?? image
                layer.contentsGravity = .resizeAspectFill
                layer.frame = content.bounds
                layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
                content.layer?.addSublayer(layer)
            }
            if pick.wallpaper.requiresWatermark, !PurchaseStore.shared.isWatermarkRemoved {
                _ = WallpaperWatermarkView.add(to: content, for: pick.wallpaper, picture: WallpaperEngine.mediaSize(of: pick.wallpaper),
                                               mode: .fill, crop: .center, corner: CGPoint(x: 24, y: 24))
            }
            window.orderFrontRegardless()
            windows[pick.displayID] = window
        }
    }

    func hide() {
        for task in looks.values { task.cancel() }
        looks.removeAll()
        for player in players.values { player.pause(); player.removeAllItems() }
        players.removeAll()
        loopers.removeAll()
        for window in windows.values {
            window.orderOut(nil)
            window.contentView = nil
        }
        windows.removeAll()
    }
}
