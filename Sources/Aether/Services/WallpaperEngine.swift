import AppKit
import AVFoundation
import SwiftUI

@MainActor
final class WallpaperEngine: ObservableObject {
    @Published var isMuted = true {
        didSet {
            desktopWindows.values.compactMap { $0.contentView as? PlayerDesktopView }
                .forEach { $0.player.isMuted = isMuted }
        }
    }
    @Published var pauseOnBattery = true
    @Published var pauseForFullScreenApps = true
    @Published private(set) var assignments: [String: DisplayAssignment] = [:]
    @Published private(set) var activeWallpaper: Wallpaper?
    @Published private(set) var status = "Ready"

    private var desktopWindows: [String: NSWindow] = [:]
    private let assignmentKey = "Aether.DisplayAssignments.v1"

    init() {
        loadAssignments()
    }

    func apply(
        _ wallpaper: Wallpaper,
        to display: DisplayProfile,
        scalingMode: WallpaperScalingMode,
        displayManager: DisplayManager
    ) {
        guard let url = wallpaper.sourceURL else {
            status = "Import this wallpaper before applying it"
            return
        }
        guard let screen = displayManager.screen(for: display.id) else {
            status = "The selected display is no longer connected"
            return
        }

        removeWallpaper(from: display.id, preservingAssignment: true)
        let window = makeDesktopWindow(for: screen)
        if wallpaper.kind == .animated {
            installVideo(url: url, in: window, mode: scalingMode, rate: wallpaper.playbackRate)
        } else {
            installImage(url: url, in: window, mode: scalingMode)
        }
        window.orderBack(nil)
        desktopWindows[display.id] = window
        assignments[display.id] = DisplayAssignment(
            displayID: display.id,
            wallpaperID: wallpaper.id,
            scalingMode: scalingMode,
            playbackRate: wallpaper.playbackRate
        )
        activeWallpaper = wallpaper
        saveAssignments()
        status = "Applied to \(display.name)"
    }

    func restoreAssignments(library: WallpaperLibrary, displayManager: DisplayManager) {
        for assignment in Array(assignments.values) {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }),
                  var wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  wallpaper.sourceURL != nil else { continue }
            wallpaper.playbackRate = assignment.playbackRate
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager)
        }
    }

    func reconcileDisplays(library: WallpaperLibrary, displayManager: DisplayManager) {
        let connected = Set(displayManager.displays.map(\.id))
        for displayID in Array(desktopWindows.keys) where !connected.contains(displayID) {
            removeWallpaper(from: displayID, preservingAssignment: true)
        }
        for assignment in Array(assignments.values)
        where connected.contains(assignment.displayID) && desktopWindows[assignment.displayID] == nil {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }),
                  var wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  wallpaper.sourceURL != nil else { continue }
            wallpaper.playbackRate = assignment.playbackRate
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager)
        }
    }

    func setRate(_ rate: Float, for wallpaperID: UUID) {
        for (displayID, assignment) in assignments where assignment.wallpaperID == wallpaperID {
            (desktopWindows[displayID]?.contentView as? PlayerDesktopView)?.player.rate = rate
            assignments[displayID]?.playbackRate = rate
        }
        saveAssignments()
    }

    func removeCurrentWallpaper() {
        for displayID in Array(desktopWindows.keys) {
            removeWallpaper(from: displayID, preservingAssignment: false)
        }
        assignments.removeAll()
        activeWallpaper = nil
        saveAssignments()
        status = "Wallpaper stopped"
    }

    private func removeWallpaper(from displayID: String, preservingAssignment: Bool) {
        guard let window = desktopWindows.removeValue(forKey: displayID) else { return }
        (window.contentView as? PlayerDesktopView)?.player.pause()
        window.orderOut(nil)
        window.close()
        if !preservingAssignment { assignments.removeValue(forKey: displayID) }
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

    private func installVideo(
        url: URL, in window: NSWindow,
        mode: WallpaperScalingMode, rate: Float
    ) {
        let player = AVQueuePlayer()
        player.isMuted = isMuted
        let looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        window.contentView = PlayerDesktopView(player: player, looper: looper, mode: mode)
        player.playImmediately(atRate: rate)
    }

    private func installImage(url: URL, in window: NSWindow, mode: WallpaperScalingMode) {
        window.contentView = ImageDesktopView(image: NSImage(contentsOf: url), mode: mode)
    }

    private func loadAssignments() {
        guard let data = UserDefaults.standard.data(forKey: assignmentKey),
              let decoded = try? JSONDecoder().decode([String: DisplayAssignment].self, from: data) else { return }
        assignments = decoded
    }

    private func saveAssignments() {
        guard let data = try? JSONEncoder().encode(assignments) else { return }
        UserDefaults.standard.set(data, forKey: assignmentKey)
    }
}

private final class PlayerDesktopView: NSView {
    let player: AVQueuePlayer
    private let looper: AVPlayerLooper
    private let playerLayer = AVPlayerLayer()

    init(player: AVQueuePlayer, looper: AVPlayerLooper, mode: WallpaperScalingMode) {
        self.player = player
        self.looper = looper
        super.init(frame: .zero)
        wantsLayer = true
        playerLayer.player = player
        playerLayer.videoGravity = mode == .fill ? .resizeAspectFill : .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }
}

private final class ImageDesktopView: NSView {
    private let imageLayer = CALayer()

    init(image: NSImage?, mode: WallpaperScalingMode) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        imageLayer.contents = image
        imageLayer.contentsGravity = mode == .fill ? .resizeAspectFill : .resizeAspect
        imageLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        layer?.addSublayer(imageLayer)
    }

    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        imageLayer.frame = bounds
    }
}
