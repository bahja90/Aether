import AppKit
import AVFoundation
import Combine
import SwiftUI

struct PlaybackIssue: Equatable {
    let wallpaperID: UUID
    let displayID: String
    let message: String
}

@MainActor
final class WallpaperEngine: ObservableObject {
    @Published var isMuted = true {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: muteKey)
            desktopWindows.values.compactMap { $0.contentView as? PlayerDesktopView }
                .forEach { $0.player.isMuted = isMuted }
        }
    }
    @Published var pauseOnBattery = true {
        didSet { UserDefaults.standard.set(pauseOnBattery, forKey: batteryKey) }
    }
    @Published var pauseForFullScreenApps = true {
        didSet { UserDefaults.standard.set(pauseForFullScreenApps, forKey: fullScreenKey) }
    }
    @Published var performanceMode: PerformanceMode = .balanced {
        didSet {
            UserDefaults.standard.set(performanceMode.rawValue, forKey: performanceKey)
            desktopWindows.values.compactMap { $0.contentView as? PlayerDesktopView }
                .flatMap { $0.player.items() }
                .forEach(configure)
            desktopWindows.values.compactMap { $0.contentView as? MetalSceneView }
                .forEach { $0.preferredFramesPerSecond = effectiveSceneFPS }
        }
    }
    @Published private(set) var assignments: [String: DisplayAssignment] = [:]
    @Published private(set) var activeWallpaper: Wallpaper?
    @Published private(set) var status = "Ready"
    @Published private(set) var isSuspended = false
    @Published private(set) var suspensionReason: String?
    @Published var isManuallyPaused = false
    @Published var playbackIssue: PlaybackIssue?
    @Published private(set) var history: [WallpaperHistoryEntry] = []
    @Published var crossfadeEnabled = true {
        didSet { UserDefaults.standard.set(crossfadeEnabled, forKey: "Aether.Crossfade") }
    }
    private var retiringWindows: [String: NSWindow] = [:]
    private let historyKey = "Aether.WallpaperHistory.v1"
    private var sceneFrameLimit = 30
    private var failureObserver: NSObjectProtocol?
    private var didPrepareSession = false
    private var effectiveSceneFPS: Int { performanceMode == .efficient ? 15 : sceneFrameLimit }

    private var desktopWindows: [String: NSWindow] = [:]
    private var watermarkViews: [String: WallpaperWatermarkView] = [:]
    private var purchaseObserver: AnyCancellable?

    private let assignmentKey = "Aether.DisplayAssignments.v1"
    private let performanceKey = "Aether.PerformanceMode"
    private let muteKey = "Aether.Muted"
    private let batteryKey = "Aether.PauseOnBattery"
    private let fullScreenKey = "Aether.PauseForFullScreen"

    init() {
        purchaseObserver = PurchaseStore.shared.$isWatermarkRemoved.sink { [weak self] removed in
            self?.watermarkViews.values.forEach { $0.isHidden = removed }
        }
        loadAssignments()
        if let data = UserDefaults.standard.data(forKey: historyKey) {
            history = Array(((try? JSONDecoder().decode([WallpaperHistoryEntry].self, from: data)) ?? []).prefix(WallpaperHistory.limit))
        }
        if UserDefaults.standard.object(forKey: "Aether.Crossfade") != nil {
            crossfadeEnabled = UserDefaults.standard.bool(forKey: "Aether.Crossfade")
        }
        if let value = UserDefaults.standard.string(forKey: performanceKey),
           let mode = PerformanceMode(rawValue: value) {
            performanceMode = mode
        }
        if UserDefaults.standard.object(forKey: muteKey) != nil {
            isMuted = UserDefaults.standard.bool(forKey: muteKey)
        }
        if UserDefaults.standard.object(forKey: batteryKey) != nil {
            pauseOnBattery = UserDefaults.standard.bool(forKey: batteryKey)
        }
        if UserDefaults.standard.object(forKey: fullScreenKey) != nil {
            pauseForFullScreenApps = UserDefaults.standard.bool(forKey: fullScreenKey)
        }
        failureObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: nil, queue: .main
        ) { [weak self] notification in
            guard let item = notification.object as? AVPlayerItem else { return }
            Task { @MainActor in self?.recordPlaybackFailure(item) }
        }
    }

    deinit {
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
    }

    func setSceneFrameLimit(_ fps: Int) {
        sceneFrameLimit = [15, 30, 60].contains(fps) ? fps : 30
        for view in desktopWindows.values.compactMap({ $0.contentView as? MetalSceneView }) {
            view.preferredFramesPerSecond = effectiveSceneFPS
        }
    }

    func isRendering(on displayID: String) -> Bool { desktopWindows[displayID] != nil }

    @discardableResult
    func prepareSession(restoreSaved: Bool) -> Bool {
        guard !didPrepareSession else { return false }
        didPrepareSession = true
        // Leave stored assignments intact until the user makes a new selection.
        if !restoreSaved { assignments.removeAll() }
        return true
    }

    func stopWallpaper(on displayID: String) {
        removeWallpaper(from: displayID, preservingAssignment: false)
        saveAssignments()
        if assignments.isEmpty { AudioReactiveMonitor.shared.stop() }
        status = assignments.isEmpty ? "Wallpaper stopped" : "Display wallpaper stopped"
        if playbackIssue?.displayID == displayID { playbackIssue = nil }
    }

    private func fail(_ message: String, wallpaper: Wallpaper, displayID: String) {
        status = message
        playbackIssue = PlaybackIssue(wallpaperID: wallpaper.id, displayID: displayID, message: message)
    }

    private func recordPlaybackFailure(_ item: AVPlayerItem) {
        for (displayID, window) in desktopWindows {
            guard let view = window.contentView as? PlayerDesktopView,
                  view.player.currentItem === item || view.player.items().contains(where: { $0 === item }),
                  let assignment = assignments[displayID] else { continue }
            playbackIssue = PlaybackIssue(wallpaperID: assignment.wallpaperID, displayID: displayID,
                message: "Video playback failed. Retry or choose another wallpaper.")
            status = "Video playback failed"
        }
    }

    @discardableResult
    func apply(
        _ wallpaper: Wallpaper,
        to display: DisplayProfile,
        scalingMode: WallpaperScalingMode,
        displayManager: DisplayManager,
        cropPosition: CropPosition? = nil,
        recordHistory: Bool = true
    ) -> Bool {
        guard let url = wallpaper.playableURL else {
            fail("The wallpaper artwork is unavailable", wallpaper: wallpaper, displayID: display.id)
            return false
        }
        guard let screen = displayManager.screen(for: display.id) else {
            fail("The selected display is no longer connected", wallpaper: wallpaper, displayID: display.id)
            return false
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            fail("The wallpaper file is missing or unreadable", wallpaper: wallpaper, displayID: display.id)
            return false
        }
        if wallpaper.kind == .staticImage, NSImage(contentsOf: url) == nil {
            fail("The image cannot be decoded. Choose another wallpaper.", wallpaper: wallpaper, displayID: display.id)
            return false
        }

        let savedCrop = assignments[display.id].flatMap { $0.wallpaperID == wallpaper.id ? $0.cropPosition : nil }
        let crop = cropPosition ?? savedCrop ?? .center
        let previousAssignment = assignments[display.id]
        closeRetiringWindow(on: display.id)
        let previousWindow = desktopWindows[display.id]
        let window = makeDesktopWindow(for: screen)
        if wallpaper.usesScene,
           let scene = try? MetalSceneView(url: url, effect: wallpaper.sceneEffect ?? .fog, mode: scalingMode) {
            scene.speed = wallpaper.playbackRate
            scene.crop = crop
            scene.layers = wallpaper.effectiveSceneLayers
            scene.preferredFramesPerSecond = effectiveSceneFPS
            window.contentView = scene
        } else if wallpaper.kind == .animated {
            installVideo(
                url: url,
                in: window,
                mode: scalingMode,
                rate: wallpaper.playbackRate,
                loopStart: wallpaper.loopStart,
                loopEnd: wallpaper.loopEnd,
                sourceSize: wallpaper.variants.first.map { CGSize(width: $0.pixelWidth, height: $0.pixelHeight) } ?? CGSize(width: 16, height: 9), crop: crop
            )
        } else {
            window.contentView = ImageDesktopView(image: NSImage(contentsOf: url), mode: scalingMode, crop: crop)
        }
        installWatermark(for: wallpaper, in: window, screen: screen, displayID: display.id)
        if let previousWindow, crossfadeEnabled, !isSuspended,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           wallpaper.kind == .staticImage {
            // Pause the retiring renderer; at most two surfaces exist per display during the fade.
            (previousWindow.contentView as? PlayerDesktopView)?.player.pause()
            (previousWindow.contentView as? MetalSceneView)?.setPlaying(false)
            retiringWindows[display.id] = previousWindow
            window.alphaValue = 0
            window.order(.above, relativeTo: previousWindow.windowNumber)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.35
                window.animator().alphaValue = 1
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard self?.retiringWindows[display.id] === previousWindow else { return }
                    self?.closeRetiringWindow(on: display.id)
                }
            }
        } else {
            if let previousWindow { closeDesktopWindow(previousWindow) }
            window.orderBack(nil)
        }
        desktopWindows[display.id] = window
        if isSuspended {
            (window.contentView as? PlayerDesktopView)?.player.pause()
            (window.contentView as? MetalSceneView)?.setPlaying(false)
        }
        assignments[display.id] = DisplayAssignment(
            displayID: display.id,
            wallpaperID: wallpaper.id,
            scalingMode: scalingMode,
            playbackRate: wallpaper.playbackRate,
            cropPosition: crop
        )
        activeWallpaper = wallpaper
        if recordHistory, let previousAssignment,
           previousAssignment.wallpaperID != wallpaper.id {
            history = WallpaperHistory.recording(previousAssignment, in: history)
            saveHistory()
        }
        saveAssignments()
        status = "Applied to \(display.name)"
        if playbackIssue?.displayID == display.id { playbackIssue = nil }
        Task { await DiagnosticsService.shared.record("Applied \(wallpaper.title) to \(display.name) using \(scalingMode.rawValue)") }
        return true
    }

    func restore(_ entry: WallpaperHistoryEntry, library: WallpaperLibrary, displayManager: DisplayManager) {
        guard var wallpaper = library.wallpaper(id: entry.assignment.wallpaperID),
              let display = displayManager.displays.first(where: { $0.id == entry.assignment.displayID }) else {
            status = "History item unavailable: reconnect its display or restore its media file."
            return
        }
        wallpaper.playbackRate = entry.assignment.playbackRate
        if apply(wallpaper, to: display, scalingMode: entry.assignment.scalingMode,
                 displayManager: displayManager, cropPosition: entry.assignment.cropPosition) {
            history.removeAll { $0.id == entry.id }
            saveHistory()
        }
    }

    func clearHistory() { history.removeAll(); saveHistory() }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data, forKey: historyKey) }
    }

    func restoreAssignments(library: WallpaperLibrary, displayManager: DisplayManager) {
        for assignment in Array(assignments.values) {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }) else { continue }
            guard var wallpaper = library.wallpaper(id: assignment.wallpaperID) else {
                playbackIssue = PlaybackIssue(wallpaperID: assignment.wallpaperID, displayID: display.id,
                    message: "A saved wallpaper is no longer in your library. Choose another wallpaper.")
                status = "Saved wallpaper unavailable"
                continue
            }
            wallpaper.playbackRate = assignment.playbackRate
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager, recordHistory: false)
        }
    }

    func reconcileDisplays(library: WallpaperLibrary, displayManager: DisplayManager) {
        let connected = Set(displayManager.displays.map(\.id))
        for (displayID, window) in desktopWindows {
            if let screen = displayManager.screen(for: displayID) {
                window.setFrame(screen.frame, display: true)
                window.orderBack(nil)
            }
        }
        for displayID in Array(desktopWindows.keys) where !connected.contains(displayID) {
            removeWallpaper(from: displayID, preservingAssignment: true)
        }
        for assignment in Array(assignments.values)
        where connected.contains(assignment.displayID) && desktopWindows[assignment.displayID] == nil {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }),
                  var wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  wallpaper.playableURL != nil else { continue }
            wallpaper.playbackRate = assignment.playbackRate
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager, recordHistory: false)
        }
    }

    func setRate(_ rate: Float, for wallpaperID: UUID) {
        for (displayID, assignment) in assignments where assignment.wallpaperID == wallpaperID {
            (desktopWindows[displayID]?.contentView as? MetalSceneView)?.speed = rate
            if !isSuspended {
                (desktopWindows[displayID]?.contentView as? PlayerDesktopView)?
                    .player.playImmediately(atRate: rate)
            }
            assignments[displayID]?.playbackRate = rate
        }
        saveAssignments()
    }

    func updatePlaybackPolicy(system: SystemStateMonitor) {
        let reason = PlaybackPolicy.suspensionReason(
            manual: isManuallyPaused,
            sleeping: system.isDisplaySleeping,
            thermalPressure: system.isThermallyConstrained,
            lowPower: system.isLowPowerModeEnabled,
            battery: pauseOnBattery && system.isOnBattery,
            fullScreen: pauseForFullScreenApps && system.hasFullScreenForegroundApp,
            reduceMotion: system.isReduceMotionEnabled
        )
        guard reason != suspensionReason else { return }
        suspensionReason = reason
        isSuspended = reason != nil
        if isSuspended { AudioReactiveMonitor.shared.stop() }
        for (displayID, window) in desktopWindows {
            (window.contentView as? MetalSceneView)?.setPlaying(!isSuspended)
            guard let view = window.contentView as? PlayerDesktopView else { continue }
            if isSuspended {
                view.player.pause()
            } else {
                view.player.playImmediately(atRate: assignments[displayID]?.playbackRate ?? 1)
            }
        }
        status = reason.map { "Paused for \($0)" } ?? "Playing"
        Task { await DiagnosticsService.shared.record(status) }
    }

    func removeCurrentWallpaper() {
        AudioReactiveMonitor.shared.stop()
        for displayID in Array(desktopWindows.keys) {
            removeWallpaper(from: displayID, preservingAssignment: false)
        }
        assignments.removeAll()
        playbackIssue = nil
        activeWallpaper = nil
        saveAssignments()
        status = "Wallpaper stopped"
    }

    func removeAssignments(for wallpaperID: UUID) {
        let displayIDs = assignments.values
            .filter { $0.wallpaperID == wallpaperID }
            .map(\.displayID)
        for displayID in displayIDs {
            removeWallpaper(from: displayID, preservingAssignment: false)
        }
        saveAssignments()
        if assignments.isEmpty { AudioReactiveMonitor.shared.stop() }
    }

    private func removeWallpaper(from displayID: String, preservingAssignment: Bool) {
        watermarkViews.removeValue(forKey: displayID)?.removeFromSuperview()
        closeRetiringWindow(on: displayID)
        if !preservingAssignment { assignments.removeValue(forKey: displayID) }
        guard let window = desktopWindows.removeValue(forKey: displayID) else { return }
        closeDesktopWindow(window)
    }

    private func installWatermark(for wallpaper: Wallpaper, in window: NSWindow, screen: NSScreen, displayID: String) {
        watermarkViews.removeValue(forKey: displayID)
        guard wallpaper.requiresWatermark, let content = window.contentView else { return }
        let watermark = WallpaperWatermarkView(frame: .zero)
        watermark.translatesAutoresizingMaskIntoConstraints = false
        watermark.wantsLayer = true
        watermark.isHidden = PurchaseStore.shared.isWatermarkRemoved
        content.addSubview(watermark, positioned: .above, relativeTo: nil)
        // Keep clear of the Dock, including a Dock on the left side.
        let left = max(16, screen.visibleFrame.minX - screen.frame.minX + 16)
        let bottom = max(16, screen.visibleFrame.minY - screen.frame.minY + 16)
        NSLayoutConstraint.activate([
            watermark.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: left),
            watermark.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -bottom),
            watermark.widthAnchor.constraint(equalToConstant: 220),
            watermark.heightAnchor.constraint(equalToConstant: 36)
        ])
        watermarkViews[displayID] = watermark
    }

    private func closeRetiringWindow(on displayID: String) {
        if let window = retiringWindows.removeValue(forKey: displayID) { closeDesktopWindow(window) }
    }

    private func closeDesktopWindow(_ window: NSWindow) {
        (window.contentView as? PlayerDesktopView)?.stop()
        (window.contentView as? MetalSceneView)?.setPlaying(false)
        window.orderOut(nil)
        window.close()
        // Animation completion closures can briefly retain a closed window. Drop heavy media immediately.
        window.contentView = nil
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
        mode: WallpaperScalingMode, rate: Float,
        loopStart: Double?, loopEnd: Double?, sourceSize: CGSize, crop: CropPosition
    ) {
        let player = AVQueuePlayer()
        player.isMuted = isMuted
        let item = AVPlayerItem(url: url)
        configure(item: item)
        let looper: AVPlayerLooper
        if let loopStart, let loopEnd, loopEnd > loopStart {
            let range = CMTimeRange(
                start: CMTime(seconds: loopStart, preferredTimescale: 600),
                end: CMTime(seconds: loopEnd, preferredTimescale: 600)
            )
            looper = AVPlayerLooper(player: player, templateItem: item, timeRange: range)
        } else {
            looper = AVPlayerLooper(player: player, templateItem: item)
        }
        window.contentView = PlayerDesktopView(player: player, looper: looper, mode: mode, sourceSize: sourceSize, crop: crop)
        player.playImmediately(atRate: rate)
    }

    private func installImage(url: URL, in window: NSWindow, mode: WallpaperScalingMode) {
        window.contentView = ImageDesktopView(image: NSImage(contentsOf: url), mode: mode)
    }

    private func configure(item: AVPlayerItem) {
        let maximum = performanceMode.maximumResolution
        item.preferredMaximumResolution = maximum
        switch performanceMode {
        case .efficient:
            item.preferredPeakBitRate = 12_000_000
            item.preferredForwardBufferDuration = 2
        case .balanced:
            item.preferredPeakBitRate = 35_000_000
            item.preferredForwardBufferDuration = 4
        case .maximum:
            item.preferredPeakBitRate = 0
            item.preferredForwardBufferDuration = 6
        }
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
    private let mode: WallpaperScalingMode
    private let sourceSize: CGSize
    private let crop: CropPosition

    init(player: AVQueuePlayer, looper: AVPlayerLooper, mode: WallpaperScalingMode, sourceSize: CGSize, crop: CropPosition) {
        self.mode = mode; self.sourceSize = sourceSize; self.crop = crop
        self.player = player
        self.looper = looper
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        playerLayer.player = player
        playerLayer.videoGravity = mode == .fill ? .resizeAspectFill : .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { nil }
    func stop() {
        player.pause()
        looper.disableLooping()
        player.removeAllItems()
    }
    override func layout() {
        super.layout()
        let rect = CropLayout.frame(source: sourceSize, container: bounds.size, mode: mode, position: crop)
        playerLayer.frame = CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }
}

private final class ImageDesktopView: NSView {
    private let imageLayer = CALayer()
    private let mode: WallpaperScalingMode
    private let crop: CropPosition
    private let sourceSize: CGSize

    init(image: NSImage?, mode: WallpaperScalingMode, crop: CropPosition = .center) {
        self.mode = mode; self.crop = crop; sourceSize = image?.size ?? CGSize(width: 16, height: 9)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.black.cgColor
        imageLayer.contents = image
        imageLayer.contentsGravity = mode == .fill ? .resizeAspectFill : .resizeAspect
        imageLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        layer?.addSublayer(imageLayer)
    }

    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        let rect = CropLayout.frame(source: sourceSize, container: bounds.size, mode: mode, position: crop)
        imageLayer.frame = CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }
}
