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
                .forEach { $0.playback.setMuted(isMuted) }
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
                .forEach { $0.frameRateLimit = effectiveSceneFPS }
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
    private var sceneFrameLimit = 0
    private var failureObserver: NSObjectProtocol?
    private var didPrepareSession = false
    private var effectiveSceneFPS: Int { performanceMode == .efficient ? 15 : sceneFrameLimit }

    private var desktopWindows: [String: NSWindow] = [:]
    private var pendingWindows: [String: NSWindow] = [:]
    private struct PendingVideoRequest: Equatable {
        let wallpaperID: UUID
        let url: URL
        let mode: WallpaperScalingMode
        let crop: CropPosition
        let loopStart: Double?
        let loopEnd: Double?
        let rate: Float
    }
    private var pendingRequests: [String: PendingVideoRequest] = [:]
    private var pendingTasks: [String: Task<Void, Never>] = [:]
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
        sceneFrameLimit = AppPreferences.validFPS(fps)
        for view in desktopWindows.values.compactMap({ $0.contentView as? MetalSceneView }) {
            view.frameRateLimit = effectiveSceneFPS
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
        let request = PendingVideoRequest(wallpaperID: wallpaper.id, url: url, mode: scalingMode,
                                          crop: crop, loopStart: wallpaper.loopStart, loopEnd: wallpaper.loopEnd, rate: wallpaper.effectivePlaybackRate)
        // Automation may repeat a request while a decoder is warming up. Do not starve it.
        if pendingRequests[display.id] == request { return true }
        cancelPendingWallpaper(on: display.id)
        let window = makeDesktopWindow(for: screen)
        if wallpaper.usesScene,
           let scene = try? MetalSceneView(url: url, effect: wallpaper.sceneEffect ?? .fog, mode: scalingMode) {
            scene.speed = 1
            scene.crop = crop
            scene.layers = wallpaper.effectiveSceneLayers
            scene.frameRateLimit = effectiveSceneFPS
            window.contentView = scene
        } else if wallpaper.kind == .animated {
            installVideo(
                url: url,
                in: window,
                mode: scalingMode,
                loopStart: wallpaper.loopStart,
                loopEnd: wallpaper.loopEnd,
                rate: wallpaper.effectivePlaybackRate,
                sourceSize: wallpaper.variants.first.map { CGSize(width: $0.pixelWidth, height: $0.pixelHeight) } ?? CGSize(width: 16, height: 9), crop: crop
            )
        } else {
            window.contentView = ImageDesktopView(image: NSImage(contentsOf: url), mode: scalingMode, crop: crop)
        }
        if let video = window.contentView as? PlayerDesktopView {
            // A transparent on-screen candidate lets WindowServer attach the video surface.
            // Its empty player layer shows the previous wallpaper through it until decoding starts.
            video.playback.setMuted(true)
            window.isOpaque = false
            window.backgroundColor = .clear
            video.frame = CGRect(origin: .zero, size: screen.frame.size)
            video.layout()
            if let previous = desktopWindows[display.id] {
                window.order(.above, relativeTo: previous.windowNumber)
            } else { window.orderBack(nil) }
            window.displayIfNeeded()
            CATransaction.flush()
            pendingWindows[display.id] = window
            pendingRequests[display.id] = request
            status = "Preparing video on \(display.name)…"
            pendingTasks[display.id] = Task { [weak self, weak window, weak video] in
                for _ in 0..<400 {
                    guard !Task.isCancelled, let self, let window, let video,
                          self.pendingWindows[display.id] === window else { return }
                    if video.player.currentItem?.status == .failed || video.player.status == .failed {
                        self.cancelPendingWallpaper(on: display.id)
                        self.fail("This video could not be decoded. The previous wallpaper was kept.",
                                  wallpaper: wallpaper, displayID: display.id)
                        return
                    }
                    if video.isReadyForDisplay || video.prepareDecodedPoster() {
                        video.playback.endFrameProbe()
                        self.pendingWindows.removeValue(forKey: display.id)
                        self.pendingRequests.removeValue(forKey: display.id)
                        self.pendingTasks.removeValue(forKey: display.id)
                        video.playback.setMuted(self.isMuted)
                        self.finishApply(wallpaper, window: window, screen: screen, display: display,
                                         scalingMode: scalingMode, crop: crop, recordHistory: recordHistory)
                        return
                    }
                    do { try await Task.sleep(nanoseconds: 50_000_000) }
                    catch { return }
                }
                guard let self, let window, self.pendingWindows[display.id] === window else { return }
                let detail = video?.readinessDescription ?? "Video view unavailable"
                self.cancelPendingWallpaper(on: display.id)
                self.fail("Video did not become ready. The previous wallpaper was kept. Export diagnostics from Settings for details.",
                          wallpaper: wallpaper, displayID: display.id)
                Task { await DiagnosticsService.shared.record("Video readiness timeout: " + detail) }
            }
        } else {
            finishApply(wallpaper, window: window, screen: screen, display: display,
                        scalingMode: scalingMode, crop: crop, recordHistory: recordHistory)
        }
        return true
    }

    private func cancelPendingWallpaper(on displayID: String) {
        pendingTasks.removeValue(forKey: displayID)?.cancel()
        pendingRequests.removeValue(forKey: displayID)
        if let window = pendingWindows.removeValue(forKey: displayID) { closeDesktopWindow(window) }
    }

    private func finishApply(_ wallpaper: Wallpaper, window: NSWindow, screen: NSScreen,
                             display: DisplayProfile, scalingMode: WallpaperScalingMode,
                             crop: CropPosition, recordHistory: Bool) {
        window.isOpaque = true
        window.backgroundColor = .black
        let previousAssignment = assignments[display.id]
        closeRetiringWindow(on: display.id)
        let previousWindow = desktopWindows[display.id]
        installWatermark(for: wallpaper, in: window, screen: screen, displayID: display.id)
        if let previousWindow, crossfadeEnabled, !isSuspended,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           wallpaper.kind == .staticImage {
            // Pause the retiring renderer; at most two surfaces exist per display during the fade.
            (previousWindow.contentView as? PlayerDesktopView)?.playback.setPlaying(false)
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
            if let previousWindow {
                window.order(.above, relativeTo: previousWindow.windowNumber)
                closeDesktopWindow(previousWindow)
            } else { window.orderBack(nil) }
        }
        desktopWindows[display.id] = window
        if isSuspended {
            (window.contentView as? PlayerDesktopView)?.playback.setPlaying(false)
            (window.contentView as? MetalSceneView)?.setPlaying(false)
        }
        assignments[display.id] = DisplayAssignment(
            displayID: display.id,
            wallpaperID: wallpaper.id,
            scalingMode: scalingMode,
            playbackRate: wallpaper.effectivePlaybackRate,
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

    }

    func restore(_ entry: WallpaperHistoryEntry, library: WallpaperLibrary, displayManager: DisplayManager) {
        guard var wallpaper = library.wallpaper(id: entry.assignment.wallpaperID),
              let display = displayManager.profile(for: entry.assignment.displayID) else {
            status = "History item unavailable: reconnect its display or restore its media file."
            return
        }
        wallpaper.playbackRate = Wallpaper.safePlaybackRate(entry.assignment.playbackRate)
        if apply(wallpaper, to: display, scalingMode: entry.assignment.scalingMode,
                 displayManager: displayManager, cropPosition: entry.assignment.cropPosition) {
            history.removeAll { $0.id == entry.id }
            saveHistory()
        }
    }

    func setPlaybackRate(_ value: Float, for wallpaperID: UUID) {
        let rate = Wallpaper.safePlaybackRate(value)
        for (id, assignment) in Array(assignments) where assignment.wallpaperID == wallpaperID {
            (desktopWindows[id]?.contentView as? PlayerDesktopView)?.playback.setRate(rate)
            assignments[id]?.playbackRate = rate
        }
        saveAssignments()
    }

    func clearHistory() { history.removeAll(); saveHistory() }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data, forKey: historyKey) }
    }

    private func migrateDisplayIDs(_ displays: DisplayManager) {
        var changed = false
        for display in displays.displays {
            guard let oldID = display.legacyID, oldID != display.id,
                  var old = assignments.removeValue(forKey: oldID) else { continue }
            old.displayID = display.id
            if assignments[display.id] == nil { assignments[display.id] = old }
            changed = true
        }
        if changed { saveAssignments() }
    }

    func restoreAssignments(library: WallpaperLibrary, displayManager: DisplayManager) {
        migrateDisplayIDs(displayManager)
        for assignment in Array(assignments.values) {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }) else { continue }
            guard var wallpaper = library.wallpaper(id: assignment.wallpaperID) else {
                playbackIssue = PlaybackIssue(wallpaperID: assignment.wallpaperID, displayID: display.id,
                    message: "A saved wallpaper is no longer in your library. Choose another wallpaper.")
                status = "Saved wallpaper unavailable"
                continue
            }
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(assignment.playbackRate)
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager, recordHistory: false)
        }
    }

    func reconcileDisplays(library: WallpaperLibrary, displayManager: DisplayManager) {
        migrateDisplayIDs(displayManager)
        let connected = Set(displayManager.displays.map(\.id))
        for (displayID, window) in desktopWindows {
            if let screen = displayManager.screen(for: displayID) {
                window.setFrame(screen.frame, display: true)
                window.orderBack(nil)
            }
        }
        for displayID in Set(desktopWindows.keys).union(pendingWindows.keys) where !connected.contains(displayID) {
            removeWallpaper(from: displayID, preservingAssignment: true)
        }
        for assignment in Array(assignments.values)
        where connected.contains(assignment.displayID) && desktopWindows[assignment.displayID] == nil && pendingWindows[assignment.displayID] == nil {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }),
                  var wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  wallpaper.playableURL != nil else { continue }
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(assignment.playbackRate)
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager, recordHistory: false)
        }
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
        for window in desktopWindows.values {
            (window.contentView as? MetalSceneView)?.setPlaying(!isSuspended)
            guard let view = window.contentView as? PlayerDesktopView else { continue }
            if isSuspended {
                view.playback.setPlaying(false)
            } else {
                view.playback.setPlaying(true)
            }
        }
        status = reason.map { "Paused for \($0)" } ?? "Playing"
        Task { await DiagnosticsService.shared.record(status) }
    }

    func removeCurrentWallpaper() {
        AudioReactiveMonitor.shared.stop()
        for displayID in Set(desktopWindows.keys).union(pendingWindows.keys) {
            removeWallpaper(from: displayID, preservingAssignment: false)
        }
        assignments.removeAll()
        playbackIssue = nil
        activeWallpaper = nil
        saveAssignments()
        status = "Wallpaper stopped"
    }

    func removeAssignments(for wallpaperID: UUID) {
        let displayIDs = Set(assignments.values.filter { $0.wallpaperID == wallpaperID }.map(\.displayID))
            .union(pendingRequests.filter { $0.value.wallpaperID == wallpaperID }.map(\.key))
        for displayID in displayIDs {
            removeWallpaper(from: displayID, preservingAssignment: false)
        }
        saveAssignments()
        if assignments.isEmpty { AudioReactiveMonitor.shared.stop() }
    }

    private func removeWallpaper(from displayID: String, preservingAssignment: Bool) {
        cancelPendingWallpaper(on: displayID)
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
            watermark.widthAnchor.constraint(equalToConstant: 360),
            watermark.heightAnchor.constraint(equalToConstant: 76)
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
        Self.makeDesktopWindow(frame: screen.frame, screen: screen)
    }

    /// `NSWindow(contentRect:…screen:)` treats the rect's origin as relative to `screen`.
    /// Passing a screen's global frame therefore double-offsets every display that is not
    /// at (0,0) and pushes the wallpaper off-screen on secondary displays. Create the
    /// window at the screen-relative origin, then pin the global frame explicitly.
    static func makeDesktopWindow(frame: CGRect, screen: NSScreen?) -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: frame.size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.setFrame(frame, display: false)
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
        mode: WallpaperScalingMode,
        loopStart: Double?, loopEnd: Double?, rate: Float, sourceSize: CGSize, crop: CropPosition
    ) {
        let playback = OriginalVideoPlayback(url: url, loopStart: loopStart, loopEnd: loopEnd,
            muted: true,
            configureItem: { [weak self] item in self?.configure(item: item) })
        playback.setRate(rate)
        window.contentView = PlayerDesktopView(playback: playback, mode: mode, sourceSize: sourceSize, crop: crop)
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

final class PlayerDesktopView: NSView {
    let playback: OriginalVideoPlayback
    var player: AVQueuePlayer { playback.player }
    private let surface: VideoSurfaceView
    var isReadyForDisplay: Bool { surface.videoLayer.isReadyForDisplay }
    var videoFrame: CGRect { surface.frame }
    func prepareDecodedPoster() -> Bool {
        guard let image = playback.decodedSourceFrame() else { return false }
        surface.showDecodedPoster(image)
        return true
    }
    var readinessDescription: String {
        let itemStatus = player.currentItem.map { String($0.status.rawValue) } ?? "none"
        return "Player=\(player.status.rawValue), item=\(itemStatus), rate=\(player.rate), surface=\(Int(surface.bounds.width))×\(Int(surface.bounds.height)), visible=\(window?.isVisible ?? false)."
    }
    private let mode: WallpaperScalingMode
    private let sourceSize: CGSize
    private let crop: CropPosition

    init(playback: OriginalVideoPlayback, mode: WallpaperScalingMode, sourceSize: CGSize, crop: CropPosition) {
        self.mode = mode; self.sourceSize = sourceSize; self.crop = crop
        self.playback = playback
        surface = VideoSurfaceView(player: playback.player)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor
        addSubview(surface)
    }

    required init?(coder: NSCoder) { nil }
    func stop() {
        playback.stop()
    }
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

