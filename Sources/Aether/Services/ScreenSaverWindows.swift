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
                layer.contents = image
                layer.contentsGravity = .resizeAspectFill
                layer.frame = content.bounds
                layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
                content.layer?.addSublayer(layer)
            }
            if pick.wallpaper.requiresWatermark, !PurchaseStore.shared.isWatermarkRemoved {
                let watermark = WallpaperWatermarkView(frame: .zero)
                watermark.translatesAutoresizingMaskIntoConstraints = false
                watermark.wantsLayer = true
                content.addSubview(watermark)
                NSLayoutConstraint.activate([
                    watermark.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
                    watermark.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -24),
                    watermark.widthAnchor.constraint(equalToConstant: 360),
                    watermark.heightAnchor.constraint(equalToConstant: 76)
                ])
            }
            window.orderFrontRegardless()
            windows[pick.displayID] = window
        }
    }

    func hide() {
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
