import AppKit
import AVFoundation
import ImageIO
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
    /// Also set personal still images as the real macOS desktop picture (lock screen,
    /// Mission Control and after Aether quits). Never used for catalog or pack artwork.
    @Published var syncSystemDesktop = true {
        didSet { UserDefaults.standard.set(syncSystemDesktop, forKey: "Aether.SyncSystemDesktop") }
    }
    /// Give a display connected for the first time the main display's wallpaper.
    @Published var mirrorToNewDisplays = true {
        didSet { UserDefaults.standard.set(mirrorToNewDisplays, forKey: mirrorKey) }
    }
    /// Displays this Mac has already seen; a display the user cleared is never refilled.
    private var knownDisplayIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "Aether.KnownDisplays.v1") ?? [])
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
    @Published private(set) var status = String(localized: "Ready")
    @Published private(set) var isSuspended = false
    @Published private(set) var suspensionReason: String?
    @Published var isManuallyPaused = false {
        didSet {
            // Resuming by hand ends any timed pause.
            if !isManuallyPaused, pauseUntil != nil || pauseUntilNextLogin { endTimedPause() }
        }
    }
    /// Timed pause ("for 1 hour", "until tomorrow"); nil with `pauseUntilNextLogin` means until next launch.
    @Published private(set) var pauseUntil: Date?
    @Published private(set) var pauseUntilNextLogin = false
    private var resumeTask: Task<Void, Never>?
    /// Shown as "Applied … · Undo" after a user change.
    @Published private(set) var undoNotice: UndoNotice?
    private var undoStack: [[String: DisplayAssignment]] = []
    private var lastUndoCapture = Date.distantPast
    private var isRestoringSnapshot = false
    /// "Try before applying": the wallpaper shows briefly, then the previous state returns unless kept.
    @Published private(set) var trial: WallpaperTrial?
    private var trialSnapshot: [String: DisplayAssignment] = [:]
    private var trialTask: Task<Void, Never>?
    @Published var playbackIssue: PlaybackIssue?
    @Published private(set) var history: [WallpaperHistoryEntry] = []
    @Published var crossfadeEnabled = true {
        didSet { UserDefaults.standard.set(crossfadeEnabled, forKey: "Aether.Crossfade") }
    }
    private var retiringWindows: [String: NSWindow] = [:]
    private let historyKey = "Aether.WallpaperHistory.v1"
    private let pauseUntilKey = "Aether.PauseUntil"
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
    private let mirrorKey = "Aether.MirrorToNewDisplays"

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
        if UserDefaults.standard.object(forKey: "Aether.SyncSystemDesktop") != nil {
            syncSystemDesktop = UserDefaults.standard.bool(forKey: "Aether.SyncSystemDesktop")
        }
        if UserDefaults.standard.object(forKey: mirrorKey) != nil {
            mirrorToNewDisplays = UserDefaults.standard.bool(forKey: mirrorKey)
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

    // MARK: Living Scenes

    @Published private(set) var livingScene = LivingSceneSettings.load()

    /// Saves new Living Scenes settings and updates every desktop. Stills switch between the plain
    /// image view and the scene renderer only when that is actually needed.
    func setLivingScene(_ settings: LivingSceneSettings, library: WallpaperLibrary, displayManager: DisplayManager) {
        let old = livingScene
        guard settings != old else { return }
        livingScene = settings
        settings.save()
        if old.needsRenderer != settings.needsRenderer {
            reapplyStills(library: library, displayManager: displayManager)
        } else {
            updateLivingViews()
        }
    }

    func isDepthEnabled(for wallpaperID: UUID) -> Bool {
        !LivingSceneSettings.depthDisabledIDs().contains(wallpaperID)
    }

    func setDepth(_ enabled: Bool, for wallpaperID: UUID) {
        LivingSceneSettings.setDepth(enabled, for: wallpaperID)
        updateLivingViews()
        objectWillChange.send()
    }

    private func updateLivingViews() {
        let disabled = LivingSceneSettings.depthDisabledIDs()
        for (displayID, window) in desktopWindows {
            guard let scene = window.contentView as? MetalSceneView else { continue }
            if let id = assignments[displayID]?.wallpaperID { scene.depthAllowed = !disabled.contains(id) }
            scene.living = livingScene
        }
    }

    private func reapplyStills(library: WallpaperLibrary, displayManager: DisplayManager) {
        for assignment in Array(assignments.values) where assignment.spanned != true {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }),
                  var wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  wallpaper.kind == .staticImage else { continue }
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(assignment.playbackRate)
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager,
                  cropPosition: assignment.cropPosition, recordHistory: false)
        }
    }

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
                message: String(localized: "Video playback failed. Retry or choose another wallpaper."))
            status = String(localized: "Video playback failed")
        }
    }

    @discardableResult
    func apply(
        _ wallpaper: Wallpaper,
        to display: DisplayProfile,
        scalingMode: WallpaperScalingMode,
        displayManager: DisplayManager,
        cropPosition: CropPosition? = nil,
        recordHistory: Bool = true,
        imageOverride: NSImage? = nil,
        spanned: Bool = false
    ) -> Bool {
        guard let url = wallpaper.playableURL else {
            fail(String(localized: "The wallpaper artwork is unavailable"), wallpaper: wallpaper, displayID: display.id)
            return false
        }
        guard let screen = displayManager.screen(for: display.id) else {
            fail(String(localized: "The selected display is no longer connected"), wallpaper: wallpaper, displayID: display.id)
            return false
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            fail(String(localized: "The wallpaper file is missing or unreadable"), wallpaper: wallpaper, displayID: display.id)
            return false
        }
        if wallpaper.kind == .staticImage, imageOverride == nil, NSImage(contentsOf: url) == nil {
            fail(String(localized: "The image cannot be decoded. Choose another wallpaper."), wallpaper: wallpaper, displayID: display.id)
            return false
        }
        if recordHistory, !isRestoringSnapshot {
            if trial != nil { finishTrialWithoutRestoring() }
            captureUndoSnapshot()
        }

        let savedCrop = assignments[display.id].flatMap { $0.wallpaperID == wallpaper.id ? $0.cropPosition : nil }
        let crop = cropPosition ?? savedCrop ?? .center
        let request = PendingVideoRequest(wallpaperID: wallpaper.id, url: url, mode: scalingMode,
                                          crop: crop, loopStart: wallpaper.loopStart, loopEnd: wallpaper.loopEnd, rate: wallpaper.effectivePlaybackRate)
        // Automation may repeat a request while a decoder is warming up. Do not starve it.
        if pendingRequests[display.id] == request, !spanned { return true }
        cancelPendingWallpaper(on: display.id)
        let window = makeDesktopWindow(for: screen)
        // Living Scenes: stills get the scene renderer for depth tilt, the cursor trail and the clock.
        let living = livingScene.needsRenderer && wallpaper.kind == .staticImage && imageOverride == nil && !spanned
        if wallpaper.usesScene || living,
           let scene = try? MetalSceneView(url: url, effect: wallpaper.sceneEffect ?? .fog, mode: scalingMode) {
            scene.speed = 1
            scene.crop = crop
            scene.layers = wallpaper.effectiveSceneLayers
            scene.frameRateLimit = effectiveSceneFPS
            scene.isDesktop = true
            scene.depthAllowed = !LivingSceneSettings.depthDisabledIDs().contains(wallpaper.id)
            scene.living = livingScene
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
            window.contentView = ImageDesktopView(image: imageOverride ?? NSImage(contentsOf: url),
                                                  mode: imageOverride == nil ? scalingMode : .fill, crop: imageOverride == nil ? crop : .center)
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
            status = String(localized: "Preparing video on \(display.name)…")
            pendingTasks[display.id] = Task { [weak self, weak window, weak video] in
                for _ in 0..<400 {
                    guard !Task.isCancelled, let self, let window, let video,
                          self.pendingWindows[display.id] === window else { return }
                    if video.player.currentItem?.status == .failed || video.player.status == .failed {
                        self.cancelPendingWallpaper(on: display.id)
                        self.fail(String(localized: "This video could not be decoded. The previous wallpaper was kept."),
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
                self.fail(String(localized: "Video did not become ready. The previous wallpaper was kept. Export diagnostics from Settings for details."),
                          wallpaper: wallpaper, displayID: display.id)
                Task { await DiagnosticsService.shared.record("Video readiness timeout: " + detail) }
            }
        } else {
            finishApply(wallpaper, window: window, screen: screen, display: display,
                        scalingMode: scalingMode, crop: crop, recordHistory: recordHistory, spanned: spanned)
        }
        return true
    }

    /// One still image spread across every connected display, following their arrangement.
    @discardableResult
    func applySpanned(_ wallpaper: Wallpaper, displayManager: DisplayManager, recordHistory: Bool = true) -> Bool {
        guard wallpaper.kind == .staticImage, !wallpaper.usesScene, let url = wallpaper.playableURL,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            status = String(localized: "Only still images can span across displays")
            return false
        }
        let screens = displayManager.displays.compactMap { display in
            displayManager.screen(for: display.id).map { (id: display.id, frame: $0.frame) }
        }
        let regions = SpanLayout.regions(imageSize: CGSize(width: image.width, height: image.height), screens: screens)
        guard regions.count == screens.count, screens.count > 1 else { return false }
        var applied = 0
        for display in displayManager.displays {
            guard let rect = regions[display.id], let slice = image.cropping(to: rect) else { continue }
            let piece = NSImage(cgImage: slice, size: CGSize(width: slice.width, height: slice.height))
            if apply(wallpaper, to: display, scalingMode: .fill, displayManager: displayManager,
                     recordHistory: recordHistory, imageOverride: piece, spanned: true) { applied += 1 }
        }
        return applied == regions.count
    }

    private func cancelPendingWallpaper(on displayID: String) {
        pendingTasks.removeValue(forKey: displayID)?.cancel()
        pendingRequests.removeValue(forKey: displayID)
        if let window = pendingWindows.removeValue(forKey: displayID) { closeDesktopWindow(window) }
    }

    private func finishApply(_ wallpaper: Wallpaper, window: NSWindow, screen: NSScreen,
                             display: DisplayProfile, scalingMode: WallpaperScalingMode,
                             crop: CropPosition, recordHistory: Bool, spanned: Bool = false) {
        window.isOpaque = true
        window.backgroundColor = .black
        let previousAssignment = assignments[display.id]
        if !spanned, previousAssignment?.spanned == true {
            // Replacing one slice ends the panorama; the other displays keep their slice for now.
            for id in assignments.keys where assignments[id]?.spanned == true { assignments[id]?.spanned = nil }
        }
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
            cropPosition: crop,
            spanned: spanned ? true : nil
        )
        activeWallpaper = wallpaper
        if recordHistory, !isRestoringSnapshot { undoNotice = UndoNotice(title: wallpaper.title) }
        if recordHistory, let previousAssignment,
           previousAssignment.wallpaperID != wallpaper.id {
            history = WallpaperHistory.recording(previousAssignment, in: history)
            saveHistory()
        }
        saveAssignments()
        if syncSystemDesktop, !spanned, SystemDesktopSync.isEligible(wallpaper), let url = wallpaper.playableURL {
            SystemDesktopSync.apply(url, to: screen, mode: scalingMode)
        }
        status = String(localized: "Applied to \(display.name)")
        if playbackIssue?.displayID == display.id { playbackIssue = nil }
        let event = "Applied \(DiagnosticsService.token(wallpaper.id.uuidString, kind: "wallpaper")) to \(DiagnosticsService.token(display.id, kind: "display")) using \(scalingMode.rawValue)"
        Task { await DiagnosticsService.shared.record(event) }

    }

    func restore(_ entry: WallpaperHistoryEntry, library: WallpaperLibrary, displayManager: DisplayManager,
                 recordHistory: Bool = true) {
        guard var wallpaper = library.wallpaper(id: entry.assignment.wallpaperID),
              let display = displayManager.profile(for: entry.assignment.displayID) else {
            status = String(localized: "History item unavailable: reconnect its display or restore its media file.")
            return
        }
        wallpaper.playbackRate = Wallpaper.safePlaybackRate(entry.assignment.playbackRate)
        if apply(wallpaper, to: display, scalingMode: entry.assignment.scalingMode,
                 displayManager: displayManager, cropPosition: entry.assignment.cropPosition,
                 recordHistory: recordHistory) {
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

    // MARK: Undo

    var canUndo: Bool { !undoStack.isEmpty }

    /// One undo step per user action; applying to several displays within a moment counts as one.
    private func captureUndoSnapshot(now: Date = Date()) {
        guard now.timeIntervalSince(lastUndoCapture) > 1.5 else { return }
        lastUndoCapture = now
        undoStack.append(assignments)
        if undoStack.count > 20 { undoStack.removeFirst(undoStack.count - 20) }
    }

    @discardableResult
    func undoLastChange(library: WallpaperLibrary, displayManager: DisplayManager) -> Bool {
        if trial != nil { revertTrial(library: library, displayManager: displayManager); return true }
        guard let snapshot = undoStack.popLast() else { return false }
        restoreSnapshot(snapshot, library: library, displayManager: displayManager)
        undoNotice = nil
        lastUndoCapture = .distantPast
        status = String(localized: "Wallpaper change undone")
        return true
    }

    func dismissUndoNotice() { undoNotice = nil }

    /// Puts every display back to a saved state without recording history or new undo steps.
    private func restoreSnapshot(_ snapshot: [String: DisplayAssignment], library: WallpaperLibrary, displayManager: DisplayManager) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }
        for display in displayManager.displays {
            if let saved = snapshot[display.id] {
                guard saved.spanned != true, assignments[display.id] != saved,
                      var wallpaper = library.wallpaper(id: saved.wallpaperID), wallpaper.playableURL != nil else { continue }
                wallpaper.playbackRate = Wallpaper.safePlaybackRate(saved.playbackRate)
                apply(wallpaper, to: display, scalingMode: saved.scalingMode, displayManager: displayManager,
                      cropPosition: saved.cropPosition, recordHistory: false)
            } else if assignments[display.id] != nil {
                removeWallpaper(from: display.id, preservingAssignment: false)
            }
        }
        if let spanned = snapshot.values.first(where: { $0.spanned == true }),
           !assignments.values.contains(where: { $0.spanned == true && $0.wallpaperID == spanned.wallpaperID }),
           let wallpaper = library.wallpaper(id: spanned.wallpaperID) {
            applySpanned(wallpaper, displayManager: displayManager, recordHistory: false)
        }
        saveAssignments()
    }

    // MARK: Try before applying

    func startTrial(_ wallpaper: Wallpaper, on targets: [DisplayProfile], scalingMode: WallpaperScalingMode,
                    cropPosition: CropPosition?, library: WallpaperLibrary, displayManager: DisplayManager,
                    seconds: TimeInterval = WallpaperTrial.defaultDuration) {
        guard !targets.isEmpty else { return }
        if trial != nil { revertTrial(library: library, displayManager: displayManager) }
        trialSnapshot = assignments
        var applied = false
        for display in targets {
            applied = apply(wallpaper, to: display, scalingMode: scalingMode, displayManager: displayManager,
                            cropPosition: cropPosition, recordHistory: false) || applied
        }
        guard applied else { trialSnapshot = [:]; return }
        let current = WallpaperTrial(wallpaperID: wallpaper.id, title: wallpaper.title,
                                     displayIDs: targets.map(\.id), endsAt: Date().addingTimeInterval(seconds))
        trial = current
        status = String(localized: "Trying “\(wallpaper.title)”")
        trialTask?.cancel()
        trialTask = Task { [weak self, weak library, weak displayManager] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, let library, let displayManager, self.trial == current else { return }
            self.revertTrial(library: library, displayManager: displayManager)
        }
    }

    /// Keeps the trial wallpaper; it becomes a normal change with history and undo.
    func keepTrial() {
        guard let current = trial else { return }
        for id in current.displayIDs {
            if let previous = trialSnapshot[id], previous.wallpaperID != current.wallpaperID {
                history = WallpaperHistory.recording(previous, in: history)
            }
        }
        saveHistory()
        undoStack.append(trialSnapshot)
        if undoStack.count > 20 { undoStack.removeFirst() }
        undoNotice = UndoNotice(title: current.title)
        finishTrialWithoutRestoring()
        status = String(localized: "Kept “\(current.title)”")
    }

    func revertTrial(library: WallpaperLibrary, displayManager: DisplayManager) {
        guard trial != nil else { return }
        let snapshot = trialSnapshot
        finishTrialWithoutRestoring()
        restoreSnapshot(snapshot, library: library, displayManager: displayManager)
        status = String(localized: "Trial ended; previous wallpaper restored")
    }

    private func finishTrialWithoutRestoring() {
        trialTask?.cancel(); trialTask = nil
        trial = nil; trialSnapshot = [:]
    }

    // MARK: Pause for a while

    func pause(for duration: PauseDuration, system: SystemStateMonitor, now: Date = Date()) {
        resumeTask?.cancel()
        pauseUntilNextLogin = duration == .untilNextLogin
        pauseUntil = duration.end(from: now)
        if let pauseUntil { UserDefaults.standard.set(pauseUntil, forKey: pauseUntilKey) }
        else { UserDefaults.standard.removeObject(forKey: pauseUntilKey) }
        if !isManuallyPaused { isManuallyPaused = true }
        updatePlaybackPolicy(system: system)
        scheduleResume(system: system)
    }

    /// Re-arms a timed pause that was running when the app quit (call once at launch).
    func restoreTimedPause(system: SystemStateMonitor, now: Date = Date()) {
        guard let saved = UserDefaults.standard.object(forKey: pauseUntilKey) as? Date else { return }
        guard saved > now else { UserDefaults.standard.removeObject(forKey: pauseUntilKey); return }
        pauseUntil = saved
        isManuallyPaused = true
        updatePlaybackPolicy(system: system)
        scheduleResume(system: system)
    }

    private func scheduleResume(system: SystemStateMonitor) {
        guard let end = pauseUntil else { return }
        resumeTask = Task { [weak self, weak system] in
            // Short steps so the pause also ends correctly after the Mac wakes from sleep.
            while !Task.isCancelled, Date() < end {
                try? await Task.sleep(for: .seconds(min(30, max(1, end.timeIntervalSinceNow))))
            }
            guard !Task.isCancelled, let self, let system else { return }
            self.isManuallyPaused = false
            self.updatePlaybackPolicy(system: system)
            self.status = String(localized: "Animation resumed")
        }
    }

    private func endTimedPause() {
        resumeTask?.cancel(); resumeTask = nil
        pauseUntil = nil; pauseUntilNextLogin = false
        UserDefaults.standard.removeObject(forKey: pauseUntilKey)
    }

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
        // Displays present at launch count as seen, so only later connections are mirrored.
        defer {
            knownDisplayIDs.formUnion(displayManager.displays.map(\.id))
            UserDefaults.standard.set(Array(knownDisplayIDs).sorted(), forKey: "Aether.KnownDisplays.v1")
        }
        migrateDisplayIDs(displayManager)
        var spannedWallpaper: Wallpaper?
        for assignment in Array(assignments.values) {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }) else { continue }
            if assignment.spanned == true {
                spannedWallpaper = spannedWallpaper ?? library.wallpaper(id: assignment.wallpaperID)
                continue
            }
            guard var wallpaper = library.wallpaper(id: assignment.wallpaperID) else {
                playbackIssue = PlaybackIssue(wallpaperID: assignment.wallpaperID, displayID: display.id,
                    message: String(localized: "A saved wallpaper is no longer in your library. Choose another wallpaper."))
                status = String(localized: "Saved wallpaper unavailable")
                continue
            }
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(assignment.playbackRate)
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager, recordHistory: false)
        }
        if let spannedWallpaper { applySpanned(spannedWallpaper, displayManager: displayManager, recordHistory: false) }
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
        where connected.contains(assignment.displayID) && desktopWindows[assignment.displayID] == nil
            && pendingWindows[assignment.displayID] == nil && assignment.spanned != true {
            guard let display = displayManager.displays.first(where: { $0.id == assignment.displayID }),
                  var wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  wallpaper.playableURL != nil else { continue }
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(assignment.playbackRate)
            apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager, recordHistory: false)
        }
        let mainID = displayManager.displays.first(where: \.isMain)?.id
        for target in NewDisplayPolicy.mirrorTargets(connected: displayManager.displays.map(\.id), known: knownDisplayIDs,
                                                      assigned: Set(assignments.keys), mainID: mainID,
                                                      enabled: mirrorToNewDisplays) {
            guard let source = mainID.flatMap({ assignments[$0] }) ?? assignments.values.first,
                  let display = displayManager.profile(for: target),
                  var wallpaper = library.wallpaper(id: source.wallpaperID), wallpaper.playableURL != nil else { continue }
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(source.playbackRate)
            apply(wallpaper, to: display, scalingMode: source.scalingMode, displayManager: displayManager, recordHistory: false)
        }
        // A changed arrangement needs new slices for a spanned image.
        if let spanned = assignments.values.first(where: { $0.spanned == true }),
           let wallpaper = library.wallpaper(id: spanned.wallpaperID), displayManager.displays.count > 1 {
            applySpanned(wallpaper, displayManager: displayManager, recordHistory: false)
        }
        knownDisplayIDs.formUnion(connected)
        UserDefaults.standard.set(Array(knownDisplayIDs).sorted(), forKey: "Aether.KnownDisplays.v1")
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
        status = reason.map { String(localized: "Paused for \($0)") } ?? String(localized: "Playing")
        Task { await DiagnosticsService.shared.record(status) }
    }

    func removeCurrentWallpaper() {
        if !assignments.isEmpty { captureUndoSnapshot(); undoNotice = nil }
        AudioReactiveMonitor.shared.stop()
        for displayID in Set(desktopWindows.keys).union(pendingWindows.keys) {
            removeWallpaper(from: displayID, preservingAssignment: false)
        }
        assignments.removeAll()
        playbackIssue = nil
        activeWallpaper = nil
        saveAssignments()
        status = String(localized: "Wallpaper stopped")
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



enum NewDisplayPolicy {
    /// Displays that should receive the main display's wallpaper: connected now, never seen
    /// before, without an assignment, while at least one display already has a wallpaper.
    static func mirrorTargets(connected: [String], known: Set<String>, assigned: Set<String>,
                              mainID: String?, enabled: Bool) -> [String] {
        guard enabled, !assigned.isEmpty, !known.isEmpty else { return [] }
        return connected.filter { !known.contains($0) && !assigned.contains($0) }
    }
}


enum SystemDesktopSync {
    /// Only the user's own still images: catalog and pack artwork carry the support
    /// watermark and may not leave Aether's protected storage.
    static func isEligible(_ wallpaper: Wallpaper) -> Bool {
        wallpaper.kind == .staticImage && wallpaper.remoteAsset == nil && wallpaper.sourceURL != nil
            && !wallpaper.requiresWatermark && !wallpaper.usesScene
    }

    static func options(for mode: WallpaperScalingMode) -> [NSWorkspace.DesktopImageOptionKey: Any] {
        switch mode {
        case .fit:
            [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: false,
             .fillColor: NSColor.black]
        case .fill:
            [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true]
        }
    }

    static func apply(_ url: URL, to screen: NSScreen, mode: WallpaperScalingMode) {
        do { try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options(for: mode)) }
        catch { Task { await DiagnosticsService.shared.record("macOS desktop picture sync failed: \(error.localizedDescription)") } }
    }
}


struct UndoNotice: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let date = Date()
}

struct WallpaperTrial: Equatable {
    static let defaultDuration: TimeInterval = 15
    let wallpaperID: UUID
    let title: String
    let displayIDs: [String]
    let endsAt: Date
}

enum PauseDuration: String, CaseIterable, Identifiable {
    case oneHour, untilTomorrow, untilNextLogin
    var id: String { rawValue }

    var title: String {
        switch self {
        case .oneHour: String(localized: "Pause for 1 Hour")
        case .untilTomorrow: String(localized: "Pause Until Tomorrow")
        case .untilNextLogin: String(localized: "Pause Until Next Login")
        }
    }

    /// "Until tomorrow" ends at 7:00 the next morning in the Mac's time zone.
    func end(from now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .oneHour: return now.addingTimeInterval(3600)
        case .untilTomorrow:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
            return calendar.date(bySettingHour: 7, minute: 0, second: 0, of: tomorrow)
        case .untilNextLogin: return nil
        }
    }
}
