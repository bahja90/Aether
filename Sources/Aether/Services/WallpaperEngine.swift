import AppKit
import AVFoundation
import ImageIO
import Combine
import IOKit.pwr_mgt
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
    /// Mirrored displays: target display ID → the display it copies. A mirrored display always
    /// shows the same wallpaper as its source and follows every change on it.
    @Published private(set) var mirrorSources: [String: String] =
        (UserDefaults.standard.dictionary(forKey: "Aether.MirrorSources.v1") as? [String: String]) ?? [:]
    private weak var mirrorDisplayManager: DisplayManager?

    /// Makes `target` show the same wallpaper as `source` (nil stops mirroring). A display that
    /// is itself a copy can't be copied, so mirrors never form a loop.
    func setMirror(_ target: String, source: String?, library: WallpaperLibrary, displayManager: DisplayManager) {
        mirrorDisplayManager = displayManager
        if let source, source != target, mirrorSources[source] == nil,
           !mirrorSources.values.contains(target) {
            mirrorSources[target] = source
            if let assignment = assignments[source], let wallpaper = library.wallpaper(id: assignment.wallpaperID),
               let display = displayManager.profile(for: target) {
                apply(wallpaper, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager,
                      cropPosition: assignment.cropPosition, recordHistory: false)
            }
        } else {
            mirrorSources.removeValue(forKey: target)
        }
        UserDefaults.standard.set(mirrorSources, forKey: "Aether.MirrorSources.v1")
    }

    /// Displays that can be chosen as a source for `target`.
    func mirrorChoices(for target: String, among displays: [DisplayProfile]) -> [DisplayProfile] {
        guard !mirrorSources.values.contains(target) else { return [] }
        return displays.filter { $0.id != target && mirrorSources[$0.id] == nil }
    }

    private func copyToMirrors(_ wallpaper: Wallpaper, from sourceID: String, scalingMode: WallpaperScalingMode,
                               crop: CropPosition) {
        guard let displayManager = mirrorDisplayManager else { return }
        for (target, source) in mirrorSources where source == sourceID {
            guard let display = displayManager.profile(for: target),
                  assignments[target]?.wallpaperID != wallpaper.id else { continue }
            apply(wallpaper, to: display, scalingMode: scalingMode, displayManager: displayManager,
                  cropPosition: crop, recordHistory: false)
        }
    }

    @Published var mirrorToNewDisplays = true {
        didSet { UserDefaults.standard.set(mirrorToNewDisplays, forKey: mirrorKey) }
    }
    /// Displays this Mac has already seen; a display the user cleared is never refilled.
    private var knownDisplayIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "Aether.KnownDisplays.v1") ?? [])
    @Published var pauseForFullScreenApps = true {
        didSet { UserDefaults.standard.set(pauseForFullScreenApps, forKey: fullScreenKey) }
    }
    @Published var performanceMode: PerformanceMode = .maximum {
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
    /// How a new wallpaper replaces the old one (used when `crossfadeEnabled`).
    @Published var transitionStyle: WallpaperTransition = .fade {
        didSet { UserDefaults.standard.set(transitionStyle.rawValue, forKey: "Aether.TransitionStyle") }
    }
    /// Pause a display's animation while windows cover its whole desktop.
    @Published var pauseWhenCovered = true {
        didSet { UserDefaults.standard.set(pauseWhenCovered, forKey: "Aether.PauseWhenCovered") }
    }
    /// Screen saver mode settings.
    @Published var idleScreen = IdleScreenSettings.load() {
        didSet { idleScreen.save(); scheduleIdleCheck() }
    }
    @Published private(set) var isShowingIdleScreen = false
    /// Set by AppServices, so screen savers chosen per display can find their wallpapers.
    weak var screenSaverLibrary: WallpaperLibrary?
    weak var screenSaverDisplays: DisplayManager?
    private let screenSaverWindows = ScreenSaverWindows()
    /// Displays (screen numbers) whose desktop is fully covered by windows right now.
    @Published private(set) var coveredScreens: Set<UInt32> = []
    private var playingState: [String: Bool] = [:]
    private var onBatteryPower = false
    private weak var policySystem: SystemStateMonitor?
    private var idleTimer: Timer?
    private var idleShownAt = Date.distantPast
    /// The wallpaper each display shows, for effects that depend on it (layers, the author's clock).
    private var shownWallpapers: [String: Wallpaper] = [:]
    /// Imports recognised as copies of Aether wallpapers (see `CatalogArtMatcher`).
    private var catalogCopies: Set<UUID> = []
    /// Assignments before a Focus filter changed the wallpaper; restored when the Focus ends.
    private var focusSnapshot: [String: DisplayAssignment]?
    /// True while a Focus filter decides the wallpaper. A rule for an app waits until it ends.
    var isFocusActive: Bool { focusSnapshot != nil }
    let focusEnded = PassthroughSubject<Void, Never>()
    /// Assignments before a rule for an app changed the wallpaper (0.67); restored when the app is
    /// done. Also saved, so a crash or a force quit never leaves the rule's wallpaper behind.
    private var appRuleSnapshot: [String: DisplayAssignment]? {
        didSet {
            let data = appRuleSnapshot.flatMap { try? JSONEncoder().encode($0) }
            UserDefaults.standard.set(data, forKey: Self.appRuleSnapshotKey)
        }
    }
    static let appRuleSnapshotKey = "Aether.AppRuleSnapshot"
    /// Displays where the person chose a wallpaper while a rule was showing its own; they keep it.
    private var chosenDuringAppRule: Set<String> = []
    /// A rule for an app shows its wallpaper right now; playlists wait.
    var isAppRuleShowing: Bool { appRuleSnapshot != nil }
    /// A rule for an app asks for a pause.
    private(set) var isPausedForApp = false
    private var clickMonitor: Any?
    private var lookRefresh: Task<Void, Never>?
    private var retiringWindows: [String: NSWindow] = [:]
    private let historyKey = "Aether.WallpaperHistory.v1"
    private let pauseUntilKey = "Aether.PauseUntil"
    private var sceneFrameLimit = 0
    private var failureObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var didPrepareSession = false
    private var effectiveSceneFPS: Int {
        if performanceMode == .efficient { return 15 }
        if onBatteryPower, livingScene.lowerFrameRateOnBattery {
            return sceneFrameLimit == 0 ? 30 : min(sceneFrameLimit, 30)
        }
        return sceneFrameLimit
    }

    private var desktopWindows: [String: NSWindow] = [:]
    /// Frames for a video spread across displays, set just before each display's apply.
    private var pendingSpanFrames: [String: CGRect] = [:]
    private var spanSyncTask: Task<Void, Never>?
    private var pendingWindows: [String: NSWindow] = [:]
    /// What Next would show, decoded ahead of time (0.65.4).
    let prepared = PreparedWallpapers()
    /// Changes started inside `together`, shown in the same moment once all are ready (0.65.4).
    private struct ApplyBatch {
        let id = UUID()
        var waiting: Set<String> = []
        var ready: [(displayID: String, show: () -> Void)] = []
        var collecting = true
    }
    private var batch: ApplyBatch?
    private var isShowingBatch = false
    /// The longest a fast display waits for a slow one (a video whose first frame isn't ready).
    nonisolated static let batchWait: TimeInterval = 1.5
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

    /// 0.62 makes Maximum the default. Before 0.62 the setting was saved even when it was never changed,
    /// so a saved Balanced (the old default) moves to Maximum once; Efficient and Maximum were chosen and stay.
    nonisolated static func migratedPerformanceMode(stored: PerformanceMode, defaults: UserDefaults) -> PerformanceMode {
        let key = "Aether.PerformanceModeMigrated062"
        guard !defaults.bool(forKey: key) else { return stored }
        defaults.set(true, forKey: key)
        return stored == .balanced ? .maximum : stored
    }
    private let muteKey = "Aether.Muted"
    private let batteryKey = "Aether.PauseOnBattery"
    private let fullScreenKey = "Aether.PauseForFullScreen"
    private let mirrorKey = "Aether.MirrorToNewDisplays"

    init() {
        purchaseObserver = PurchaseStore.shared.$isWatermarkRemoved.sink { [weak self] removed in
            self?.watermarkViews.values.forEach { $0.isHidden = removed }
        }
        // Quitting: stop every player and close the desktop windows straight away, so nothing
        // keeps decoding video or holding the GPU while the app shuts down. Saved assignments
        // are untouched, so the same wallpapers return at the next launch.
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.shutDownForQuit() }
        }
        loadAssignments()
        if let data = UserDefaults.standard.data(forKey: historyKey) {
            history = Array(((try? JSONDecoder().decode([WallpaperHistoryEntry].self, from: data)) ?? []).prefix(WallpaperHistory.limit))
        }
        if UserDefaults.standard.object(forKey: "Aether.Crossfade") != nil {
            crossfadeEnabled = UserDefaults.standard.bool(forKey: "Aether.Crossfade")
        }
        if let raw = UserDefaults.standard.string(forKey: "Aether.TransitionStyle"),
           let style = WallpaperTransition(rawValue: raw) { transitionStyle = style }
        if UserDefaults.standard.object(forKey: "Aether.PauseWhenCovered") != nil {
            pauseWhenCovered = UserDefaults.standard.bool(forKey: "Aether.PauseWhenCovered")
        }
        if let value = UserDefaults.standard.string(forKey: performanceKey),
           let mode = PerformanceMode(rawValue: value) {
            performanceMode = Self.migratedPerformanceMode(stored: mode, defaults: .standard)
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
        refreshSceneFrameRates()
    }

    private func refreshSceneFrameRates() {
        for window in desktopWindows.values {
            Self.sceneView(in: window)?.frameRateLimit = effectiveSceneFPS
        }
    }

    /// The scene renderer of a desktop window: the still's renderer or the effects over a video.
    static func sceneView(in window: NSWindow) -> MetalSceneView? {
        (window.contentView as? MetalSceneView) ?? (window.contentView as? PlayerDesktopView)?.overlay
    }

    func isRendering(on displayID: String) -> Bool { desktopWindows[displayID] != nil }

    /// Assignments of the displays connected now. Assignments of a disconnected display are kept so its
    /// wallpaper returns with it, but it isn't running anywhere: "Running on 3 displays" with two
    /// screens counted those (0.65.3).
    func connectedAssignments(on displays: [DisplayProfile]) -> [DisplayAssignment] {
        Self.connectedAssignments(assignments, on: displays)
    }

    static func connectedAssignments(_ assignments: [String: DisplayAssignment],
                                     on displays: [DisplayProfile]) -> [DisplayAssignment] {
        displays.compactMap { display in
            assignments[display.id] ?? display.legacyID.flatMap { assignments[$0] }
        }
        .sorted { $0.displayID < $1.displayID }
    }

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
        }
        updateLivingViews()
        updateClickMonitor()
        if old.lowerFrameRateOnBattery != settings.lowerFrameRateOnBattery { refreshSceneFrameRates() }
    }

    /// Living settings for one display: the artist's clock for a Scene (unless replaced) and the display's clock position.
    /// Over videos the trail, light and clock follow the "effects on videos" switch.
    func effectiveLiving(for wallpaper: Wallpaper?, displayID: String) -> LivingSceneSettings {
        var living = livingScene.resolved(for: wallpaper?.id, displayID: displayID, authorClock: wallpaper?.authorClock)
        if wallpaper?.kind == .animated, !living.effectsOnVideos {
            living.trailEnabled = false
            living.pointerLight = false
            living.clickRipples = false
            living.clock.isEnabled = false
        }
        return living
    }

    /// Whether a Scene shows its artist's clock design (the default) or your clock.
    func usesArtistClock(for wallpaperID: UUID) -> Bool { !ArtistClockStore.load().contains(wallpaperID) }

    func setUsesArtistClock(_ uses: Bool, for wallpaperID: UUID) {
        ArtistClockStore.setUsesArtistClock(uses, for: wallpaperID)
        updateLivingViews()
        objectWillChange.send()
    }

    func isDepthEnabled(for wallpaperID: UUID) -> Bool {
        !LivingSceneSettings.depthDisabledIDs().contains(wallpaperID)
    }

    func setDepth(_ enabled: Bool, for wallpaperID: UUID) {
        LivingSceneSettings.setDepth(enabled, for: wallpaperID)
        updateLivingViews()
        objectWillChange.send()
    }

    /// Called after a wallpaper's effects, colours or clock design change. If it is on a desktop, the desktop
    /// shows the change at once: the scene renderer gets the new layers, a video gets a new overlay,
    /// and a plain still that now needs effects is switched to the renderer.
    func wallpaperDidChange(_ wallpaper: Wallpaper, library: WallpaperLibrary, displayManager: DisplayManager) {
        defer { updateSoundNeed() }
        refreshLook(of: wallpaper, library: library, displayManager: displayManager)
        for (displayID, window) in desktopWindows where assignments[displayID]?.wallpaperID == wallpaper.id {
            guard assignments[displayID]?.spanned != true else {
                // A video spread over the displays changes its colours while it plays.
                (window.contentView as? PlayerDesktopView)?.playback.setLook(wallpaper.activeLook)
                continue
            }
            var shown = wallpaper
            if let rate = assignments[displayID]?.playbackRate { shown.playbackRate = Wallpaper.safePlaybackRate(rate) }
            shownWallpapers[displayID] = shown
            if let scene = window.contentView as? MetalSceneView {
                scene.layers = shown.effectiveSceneLayers
                scene.look = shown.activeLook
                scene.living = effectiveLiving(for: shown, displayID: displayID)
            } else if let video = window.contentView as? PlayerDesktopView {
                video.playback.setLook(shown.activeLook)
                configureOverlay(on: video, wallpaper: shown, displayID: displayID)
            } else if shown.usesScene || shown.activeLook != nil,
                      let assignment = assignments[displayID],
                      let display = displayManager.displays.first(where: { $0.id == displayID }) {
                apply(shown, to: display, scalingMode: assignment.scalingMode, displayManager: displayManager,
                      cropPosition: assignment.cropPosition, recordHistory: false)
            }
        }
    }

    /// New colours also belong in the macOS desktop picture and in a picture spread over the
    /// displays. Both are made again, so this waits until the slider rests.
    private func refreshLook(of wallpaper: Wallpaper, library: WallpaperLibrary, displayManager: DisplayManager) {
        let showing = assignments.values.filter { $0.wallpaperID == wallpaper.id }
        guard !showing.isEmpty, shownLooks[wallpaper.id] != wallpaper.activeLook else { return }
        lookRefresh?.cancel()
        lookRefresh = Task { [weak self, weak library, weak displayManager] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self, let library, let displayManager,
                  let current = library.wallpaper(id: wallpaper.id) else { return }
            self.shownLooks[current.id] = current.activeLook
            let assignments = self.assignments.values.filter { $0.wallpaperID == current.id }
            if current.kind == .staticImage, assignments.contains(where: { $0.spanned == true }) {
                self.applySpanned(current, displayManager: displayManager, recordHistory: false)
                return
            }
            for assignment in assignments {
                guard let screen = displayManager.screen(for: assignment.displayID) else { continue }
                self.matchSystemDesktop(current, displayID: assignment.displayID, screen: screen,
                                        mode: assignment.scalingMode, spanned: assignment.spanned == true)
            }
        }
    }
    /// The colours each wallpaper had when the macOS desktop picture was made.
    private var shownLooks: [UUID: ColorLook] = [:]

    // MARK: Sound and clicks (0.67)

    /// Aether listens to the Mac's sound only while a wallpaper that moves with it is playing.
    private func updateSoundNeed() {
        let needed = !isSuspended && desktopWindows.contains { displayID, _ in
            playingState[displayID] == true && shownWallpapers[displayID]?.movesWithSound == true
        }
        AudioReactiveMonitor.shared.setNeeded(needed)
    }

    /// Clicks are watched only while the rings are on and a wallpaper is showing. Aether learns
    /// that the mouse button went down and where the pointer is, nothing about other apps.
    private func updateClickMonitor() {
        let wanted = livingScene.clickRipples && !desktopWindows.isEmpty
        if wanted, clickMonitor == nil {
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
                let point = NSEvent.mouseLocation
                MainActor.assumeIsolated { self?.desktopClicked(at: point) }
            }
        } else if !wanted, let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
            clickMonitor = nil
        }
    }

    private func desktopClicked(at point: CGPoint) {
        guard !isSuspended, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let (displayID, window) = desktopWindows.first(where: { $0.value.frame.contains(point) }),
              playingState[displayID] == true, let scene = Self.sceneView(in: window), scene.living.clickRipples,
              let primary = NSScreen.screens.first,
              !NSScreen.screens.contains(where: { DesktopClick.isInDockStrip(point, screen: $0.frame, visible: $0.visibleFrame) })
        else { return }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        // Window bounds use a top-left origin on the primary display.
        guard DesktopClick.reachesDesktop(CGPoint(x: point.x, y: primary.frame.maxY - point.y), windows: windows) else { return }
        scene.addClickRipple(atScreen: point)
    }

    private func updateLivingViews() {
        let disabled = LivingSceneSettings.depthDisabledIDs()
        for (displayID, window) in desktopWindows {
            let shown = shownWallpapers[displayID]
            if let video = window.contentView as? PlayerDesktopView {
                configureOverlay(on: video, wallpaper: shown, displayID: displayID)
                continue
            }
            guard let scene = window.contentView as? MetalSceneView else { continue }
            if let id = assignments[displayID]?.wallpaperID { scene.depthAllowed = !disabled.contains(id) }
            scene.living = effectiveLiving(for: shown, displayID: displayID)
        }
    }

    /// Adds, updates or removes the effects layer over a video wallpaper.
    private func configureOverlay(on video: PlayerDesktopView, wallpaper: Wallpaper?, displayID: String) {
        let living = effectiveLiving(for: wallpaper, displayID: displayID)
        let layers = (wallpaper?.effectiveSceneLayers ?? []).filter { $0.isEnabled && !$0.kind.needsPicture }
        let wanted = living.trailEnabled || living.pointerLight || living.clickRipples || living.clock.isEnabled || !layers.isEmpty
        guard wanted else {
            if let overlay = video.overlay { overlay.setPlaying(false); video.overlay = nil }
            return
        }
        let overlay = video.overlay ?? MetalSceneView.makeOverlay()
        guard let overlay else { return }
        overlay.isDesktop = true
        overlay.frameRateLimit = effectiveSceneFPS
        overlay.depthAllowed = false
        overlay.layers = layers
        overlay.living = living
        if video.overlay == nil {
            video.overlay = overlay
            overlay.setPlaying(playingState[displayID] ?? !isSuspended)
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
        if isAppRuleShowing { chosenDuringAppRule.insert(displayID) }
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

    /// Displays where the person just chose a wallpaper themselves. Playlists, Time of Day and
    /// schedules listen to this and pause on those displays ("your choice wins").
    let userChoices = PassthroughSubject<[String], Never>()

    /// Shows a wallpaper on a display. Pass `byUser: true` only where the person picked this
    /// wallpaper themselves; automatic changes (playlists, schedules, restoring) leave it false.
    @discardableResult
    func apply(
        _ wallpaper: Wallpaper,
        to display: DisplayProfile,
        scalingMode: WallpaperScalingMode,
        displayManager: DisplayManager,
        cropPosition: CropPosition? = nil,
        recordHistory: Bool = true,
        imageOverride: NSImage? = nil,
        spanned: Bool = false,
        byUser: Bool = false
    ) -> Bool {
        let applied = applyCore(wallpaper, to: display, scalingMode: scalingMode, displayManager: displayManager,
                                cropPosition: cropPosition, recordHistory: recordHistory,
                                imageOverride: imageOverride, spanned: spanned)
        if applied, byUser {
            if isAppRuleShowing { chosenDuringAppRule.insert(display.id) }
            userChoices.send([display.id])
            // Choosing a wallpaper for a mirrored display by hand gives it its own wallpaper again.
            if mirrorSources.removeValue(forKey: display.id) != nil {
                UserDefaults.standard.set(mirrorSources, forKey: "Aether.MirrorSources.v1")
            }
        }
        return applied
    }

    private func applyCore(
        _ wallpaper: Wallpaper,
        to display: DisplayProfile,
        scalingMode: WallpaperScalingMode,
        displayManager: DisplayManager,
        cropPosition: CropPosition?,
        recordHistory: Bool,
        imageOverride: NSImage?,
        spanned: Bool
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
        // Read only the picture's header: opening the whole file here kept a full copy in memory.
        let pictureSize = wallpaper.kind == .staticImage && imageOverride == nil ? Self.pictureSize(at: url) : nil
        if wallpaper.kind == .staticImage, imageOverride == nil, pictureSize == nil {
            fail(String(localized: "Aether can’t open this picture. Choose another wallpaper."), wallpaper: wallpaper, displayID: display.id)
            return false
        }
        if recordHistory, !isRestoringSnapshot {
            if trial != nil { finishTrialWithoutRestoring() }
            captureUndoSnapshot()
        }
        mirrorDisplayManager = displayManager

        let savedCrop = assignments[display.id].flatMap { $0.wallpaperID == wallpaper.id ? $0.cropPosition : nil }
        let crop = cropPosition ?? savedCrop ?? wallpaper.focusPoint ?? .center
        let request = PendingVideoRequest(wallpaperID: wallpaper.id, url: url, mode: scalingMode,
                                          crop: crop, loopStart: wallpaper.loopStart, loopEnd: wallpaper.loopEnd, rate: wallpaper.effectivePlaybackRate)
        // Automation may repeat a request while a decoder is warming up. Do not starve it.
        if pendingRequests[display.id] == request, !spanned { return true }
        cancelPendingWallpaper(on: display.id)
        if !spanned { joinBatch(display.id) }
        let window = makeDesktopWindow(for: screen)
        // Living Scenes: stills get the scene renderer for depth tilt, the cursor trail and the clock.
        let look = wallpaper.activeLook
        let living = (livingScene.needsRenderer || look != nil) && wallpaper.kind == .staticImage && imageOverride == nil && !spanned
        // 0.64.4: the picture is loaded at the size this display needs, not the file's full size.
        let pixelLimit = pictureSize.flatMap {
            MetalSceneView.desktopPixelLimit(imageSize: $0, screenPixels: Self.pixelSize(of: screen), mode: scalingMode)
        }
        // 0.65.4: decoded ahead of time when this is what Next was expected to show.
        let preparedPicture = pixelLimit.flatMap { prepared.image(for: PreparedWallpapers.Key(url: url, pixels: $0, start: 0)) }
        if wallpaper.usesScene || living,
           let scene = try? MetalSceneView(url: url, effect: wallpaper.sceneEffect ?? .fog, mode: scalingMode,
                                           previewMaxPixel: pixelLimit, keepsColorSpace: true, prepared: preparedPicture) {
            scene.speed = 1
            scene.crop = crop
            scene.layers = wallpaper.effectiveSceneLayers
            scene.look = look
            scene.frameRateLimit = effectiveSceneFPS
            scene.isDesktop = true
            scene.depthAllowed = !LivingSceneSettings.depthDisabledIDs().contains(wallpaper.id)
            scene.living = effectiveLiving(for: wallpaper, displayID: display.id)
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
            if let video = window.contentView as? PlayerDesktopView {
                if spanned, let frame = pendingSpanFrames[display.id] {
                    video.spanFrame = frame
                    // Spread videos start together at a set host time (see syncSpannedVideos).
                    video.player.automaticallyWaitsToMinimizeStalling = false
                }
                video.playback.setLook(look)
                configureOverlay(on: video, wallpaper: wallpaper, displayID: display.id)
            }
        } else {
            let picture = imageOverride ?? preparedPicture.map(PreviewImageCache.makeImage) ?? Self.desktopPicture(url, pixelLimit: pixelLimit)
            window.contentView = ImageDesktopView(image: look.flatMap { picture?.applying($0) } ?? picture,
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
            // 0.65.4: the video's first frame, decoded ahead of time, shows until the video is ready.
            if !spanned, let key = preparedKey(for: wallpaper, url: url, screen: screen, mode: scalingMode),
               let poster = prepared.image(for: key) {
                video.holdPreparedPoster(look.flatMap { ColorLookFilter.apply($0, to: poster) } ?? poster)
            }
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
                        self.fail(String(localized: "Aether can’t play this video. Your previous wallpaper is still showing."),
                                  wallpaper: wallpaper, displayID: display.id)
                        return
                    }
                    if video.playback.isLookReady, video.isReadyForDisplay || video.hasPreparedPoster || video.prepareDecodedPoster() {
                        video.playback.endFrameProbe()
                        // Stays pending until shown, so a newer change on this display still closes it.
                        self.show(on: display.id) { [weak self] in
                            guard let self, self.pendingWindows[display.id] === window else { return }
                            self.pendingWindows.removeValue(forKey: display.id)
                            self.pendingRequests.removeValue(forKey: display.id)
                            self.pendingTasks.removeValue(forKey: display.id)
                            video.playback.setMuted(self.isMuted)
                            video.showPreparedPosterIfNeeded()
                            self.finishApply(wallpaper, window: window, screen: screen, display: display,
                                             scalingMode: scalingMode, crop: crop, recordHistory: recordHistory,
                                             spanned: spanned)
                        }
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
            show(on: display.id) { [weak self] in
                self?.finishApply(wallpaper, window: window, screen: screen, display: display,
                                  scalingMode: scalingMode, crop: crop, recordHistory: recordHistory, spanned: spanned)
            }
        }
        return true
    }

    /// One still image spread across every connected display, following their arrangement.
    @discardableResult
    func applySpanned(_ wallpaper: Wallpaper, displayManager: DisplayManager, recordHistory: Bool = true,
                      byUser: Bool = false) -> Bool {
        let applied = applySpannedCore(wallpaper, displayManager: displayManager, recordHistory: recordHistory)
        if applied, byUser {
            if isAppRuleShowing { chosenDuringAppRule.formUnion(displayManager.displays.map(\.id)) }
            userChoices.send(displayManager.displays.map(\.id))
        }
        return applied
    }

    private func applySpannedCore(_ wallpaper: Wallpaper, displayManager: DisplayManager, recordHistory: Bool) -> Bool {
        if wallpaper.kind == .animated, !wallpaper.usesScene {
            return applySpannedVideo(wallpaper, displayManager: displayManager, recordHistory: recordHistory)
        }
        guard wallpaper.kind == .staticImage, !wallpaper.usesScene, let url = wallpaper.playableURL,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            status = String(localized: "Scenes can't span across displays")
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

    /// One video spread across every display. Each display plays the same file and shows its
    /// part of the picture; once all are ready they restart together so the seams line up.
    private func applySpannedVideo(_ wallpaper: Wallpaper, displayManager: DisplayManager, recordHistory: Bool) -> Bool {
        let screens = displayManager.displays.compactMap { display in
            displayManager.screen(for: display.id).map { (id: display.id, frame: $0.frame) }
        }
        let size = wallpaper.variants.first.map { CGSize(width: $0.pixelWidth, height: $0.pixelHeight) }
            ?? CGSize(width: 16, height: 9)
        let frames = SpanLayout.videoFrames(videoSize: size, screens: screens)
        guard frames.count == screens.count, screens.count > 1 else { return false }
        pendingSpanFrames = frames
        var applied = 0
        for display in displayManager.displays where frames[display.id] != nil {
            if apply(wallpaper, to: display, scalingMode: .fill, displayManager: displayManager,
                     recordHistory: recordHistory, spanned: true) { applied += 1 }
        }
        syncSpannedVideos(displayIDs: Array(frames.keys), rate: wallpaper.effectivePlaybackRate)
        return applied == frames.count
    }

    /// Waits until every display's video is on screen, then starts them all from the first
    /// frame at the same host time.
    private func syncSpannedVideos(displayIDs: [String], rate: Float) {
        spanSyncTask?.cancel()
        spanSyncTask = Task { [weak self] in
            for _ in 0..<200 {
                guard !Task.isCancelled, let self else { return }
                let views = displayIDs.compactMap { self.desktopWindows[$0]?.contentView as? PlayerDesktopView }
                if views.count == displayIDs.count, views.allSatisfy({ $0.spanFrame != nil && $0.isReadyForDisplay }) {
                    for view in views {
                        view.player.pause()
                        _ = await view.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                    }
                    guard !Task.isCancelled else { return }
                    let start = CMTimeAdd(CMClockGetTime(CMClockGetHostTimeClock()), CMTime(value: 1, timescale: 4))
                    for view in views where self.isSpanPlaying(view) {
                        view.player.setRate(rate, time: .invalid, atHostTime: start)
                    }
                    return
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    /// Only start a spread video on a display that is allowed to play right now.
    private func isSpanPlaying(_ view: PlayerDesktopView) -> Bool {
        guard let window = view.window,
              let displayID = desktopWindows.first(where: { $0.value === window })?.key else { return false }
        return shouldPlay(displayID: displayID, window: window)
    }

    private func cancelPendingWallpaper(on displayID: String) {
        leaveBatch(displayID)
        pendingTasks.removeValue(forKey: displayID)?.cancel()
        pendingRequests.removeValue(forKey: displayID)
        if let window = pendingWindows.removeValue(forKey: displayID) { closeDesktopWindow(window) }
    }

    private func finishApply(_ wallpaper: Wallpaper, window: NSWindow, screen: NSScreen,
                             display: DisplayProfile, scalingMode: WallpaperScalingMode,
                             crop: CropPosition, recordHistory: Bool, spanned: Bool = false) {
        window.isOpaque = true
        window.backgroundColor = .black
        // The change may have been prepared before the check that recognised the file (0.65.6).
        var wallpaper = wallpaper
        if catalogCopies.contains(wallpaper.id) { wallpaper.contentOrigin = .catalog }
        let previousAssignment = assignments[display.id]
        if !spanned, previousAssignment?.spanned == true {
            // Replacing one slice ends the panorama; the other displays keep their slice for now.
            for id in assignments.keys where assignments[id]?.spanned == true { assignments[id]?.spanned = nil }
        }
        closeRetiringWindow(on: display.id)
        let previousWindow = desktopWindows[display.id]
        installWatermark(for: wallpaper, in: window, screen: screen, displayID: display.id,
                         mode: scalingMode, crop: crop, spanned: spanned)
        if isShowingIdleScreen { window.level = .screenSaver }
        if let previousWindow, crossfadeEnabled, !isSuspended,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // Pause the retiring renderer; at most two surfaces exist per display during the change.
            Self.setPlaying(false, in: previousWindow)
            retiringWindows[display.id] = previousWindow
            let style = transitionStyle
            let content = window.contentView
            window.order(.above, relativeTo: previousWindow.windowNumber)
            if style == .slide, let content {
                // The picture slides in inside its own window, so it never crosses onto a neighbouring display.
                window.isOpaque = false
                window.backgroundColor = .clear
                content.setFrameOrigin(NSPoint(x: content.frame.width, y: 0))
            } else {
                window.alphaValue = 0
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = style.duration
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                if style == .slide, let content {
                    content.animator().setFrameOrigin(.zero)
                } else {
                    window.animator().alphaValue = 1
                }
            } completionHandler: { [weak self, weak window] in
                Task { @MainActor in
                    if let window {
                        window.contentView?.setFrameOrigin(.zero)
                        window.alphaValue = 1
                        window.isOpaque = true
                        window.backgroundColor = .black
                    }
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
        shownWallpapers[display.id] = wallpaper
        let playing = shouldPlay(displayID: display.id, window: window)
        playingState[display.id] = playing
        if !playing { Self.setPlaying(false, in: window) }
        shownLooks[wallpaper.id] = wallpaper.activeLook
        updateSoundNeed()
        updateClickMonitor()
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
        matchSystemDesktop(wallpaper, displayID: display.id, screen: screen, mode: scalingMode, spanned: spanned)
        status = String(localized: "Applied to \(display.name)")
        if playbackIssue?.displayID == display.id { playbackIssue = nil }
        if !spanned { copyToMirrors(wallpaper, from: display.id, scalingMode: scalingMode, crop: crop) }
        publishNowShowing()
        let event = "Applied \(DiagnosticsService.token(wallpaper.id.uuidString, kind: "wallpaper")) to \(DiagnosticsService.token(display.id, kind: "display")) using \(scalingMode.rawValue)"
        Task { await DiagnosticsService.shared.record(event) }

    }

    // MARK: Changing every display together (0.65.4)

    /// Runs `changes` (calls to `apply` or `restore`) and shows their results on every display in
    /// the same moment, then tells the widget once. A display that is not ready within
    /// `batchWait` (a video that has no first frame yet) changes as soon as it is.
    func together(_ changes: () -> Void) {
        guard batch == nil else { changes(); return }
        let current = ApplyBatch()
        batch = current
        changes()
        batch?.collecting = false
        showBatchIfReady()
        guard batch?.id == current.id else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.batchWait))
            guard let self, self.batch?.id == current.id else { return }
            self.showBatch()
        }
    }

    /// True while `together` is still waiting for a display.
    var isChangingTogether: Bool { batch != nil }

    private func joinBatch(_ displayID: String) {
        guard batch?.collecting == true else { return }
        batch?.waiting.insert(displayID)
    }

    /// Shows a finished change now, or holds it until the other displays in the batch are ready.
    private func show(on displayID: String, _ work: @escaping () -> Void) {
        guard batch?.waiting.contains(displayID) == true else { work(); return }
        batch?.ready.removeAll { $0.displayID == displayID }
        batch?.ready.append((displayID, work))
        showBatchIfReady()
    }

    /// A display whose change failed or was replaced no longer holds the others back.
    private func leaveBatch(_ displayID: String) {
        guard batch?.waiting.contains(displayID) == true else { return }
        batch?.waiting.remove(displayID)
        batch?.ready.removeAll { $0.displayID == displayID }
        showBatchIfReady()
    }

    private func showBatchIfReady() {
        guard let current = batch, !current.collecting,
              Set(current.ready.map(\.displayID)) == current.waiting else { return }
        showBatch()
    }

    private func showBatch() {
        guard let current = batch else { return }
        batch = nil
        guard !current.ready.isEmpty else { return }
        // The main display goes last, so the widget names the wallpaper on the main display.
        let mainID = mirrorDisplayManager?.displays.first(where: \.isMain)?.id
        let ordered = current.ready.filter { $0.displayID != mainID } + current.ready.filter { $0.displayID == mainID }
        // All in one turn of the run loop, so the window server shows them in the same frame.
        isShowingBatch = true
        ordered.forEach { $0.show() }
        isShowingBatch = false
        publishNowShowing()
    }

    /// Decodes, in the background, what Next would show on each display (see PreparedWallpapers).
    func prepareUpcoming(_ steps: [(wallpaper: Wallpaper, display: DisplayProfile, scalingMode: WallpaperScalingMode)],
                         displayManager: DisplayManager) {
        let wanted = steps.compactMap { step -> (key: PreparedWallpapers.Key, isVideo: Bool)? in
            guard let url = step.wallpaper.playableURL, let screen = displayManager.screen(for: step.display.id),
                  let key = preparedKey(for: step.wallpaper, url: url, screen: screen, mode: step.scalingMode)
            else { return nil }
            return (key, step.wallpaper.kind == .animated)
        }
        prepared.prepare(wanted)
        WidgetBridge.shared.prepareThumbnails(for: steps.map(\.wallpaper))
    }

    /// Stills that are larger than the display (the slow ones) and videos; small stills decode fast.
    func preparedKey(for wallpaper: Wallpaper, url: URL, screen: NSScreen, mode: WallpaperScalingMode) -> PreparedWallpapers.Key? {
        let screenPixels = Self.pixelSize(of: screen)
        switch wallpaper.kind {
        case .animated:
            let side = Int(max(screenPixels.width, screenPixels.height).rounded(.up))
            guard side > 0 else { return nil }
            return PreparedWallpapers.Key(url: url, pixels: side, start: max(0, wallpaper.loopStart ?? 0))
        case .staticImage:
            guard let size = Self.pictureSize(at: url),
                  let limit = MetalSceneView.desktopPixelLimit(imageSize: size, screenPixels: screenPixels, mode: mode)
            else { return nil }
            return PreparedWallpapers.Key(url: url, pixels: limit, start: 0)
        }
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
        if isAppRuleShowing { chosenDuringAppRule.formUnion(displayManager.displays.map(\.id)) }
        restoreSnapshot(snapshot, library: library, displayManager: displayManager)
        undoNotice = nil
        lastUndoCapture = .distantPast
        status = String(localized: "Wallpaper change undone")
        return true
    }

    func dismissUndoNotice() { undoNotice = nil }

    /// Puts every display back to a saved state without recording history or new undo steps.
    /// Displays in `keeping` are left alone.
    private func restoreSnapshot(_ snapshot: [String: DisplayAssignment], library: WallpaperLibrary, displayManager: DisplayManager,
                                 keeping: Set<String> = []) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }
        for display in displayManager.displays where !keeping.contains(display.id) {
            if let saved = snapshot[display.id] {
                // Still showing it: a video that was about to replace it must not appear any more.
                if assignments[display.id] == saved, pendingWindows[display.id] != nil { cancelPendingWallpaper(on: display.id) }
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
        // Keeping a tried wallpaper is the person's own choice, so automatic changes pause there.
        userChoices.send(Array(current.displayIDs))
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
        policySystem = system
        if idleTimer == nil { scheduleIdleCheck() }
        if onBatteryPower != system.isOnBattery {
            onBatteryPower = system.isOnBattery
            refreshSceneFrameRates()
        }
        // Covered displays and displays with a full-screen app pause on their own; the other
        // displays keep playing.
        let covered = (pauseWhenCovered ? system.coveredScreens : [])
            .union(pauseForFullScreenApps ? system.fullScreenScreens : [])
        let coverageChanged = covered != coveredScreens
        if coverageChanged { coveredScreens = covered }
        let reason = PlaybackPolicy.suspensionReason(
            manual: isManuallyPaused,
            sleeping: system.isDisplaySleeping,
            thermalPressure: system.isThermallyConstrained,
            lowPower: system.isLowPowerModeEnabled,
            battery: pauseOnBattery && system.isOnBattery,
            // Full-screen apps pause only the display they are on (handled through `covered`
            // above), so a game on one display no longer stops the wallpaper on another.
            fullScreen: false,
            reduceMotion: system.isReduceMotionEnabled,
            appRule: isPausedForApp
        )
        guard reason != suspensionReason else {
            if coverageChanged { applyPlaybackStates(force: false) }
            return
        }
        suspensionReason = reason
        isSuspended = reason != nil
        if isSuspended { AudioReactiveMonitor.shared.stop() }
        applyPlaybackStates(force: true)
        status = reason.map { String(localized: "Paused for \($0)") } ?? String(localized: "Playing")
        publishNowShowing()
        Task { await DiagnosticsService.shared.record(status) }
    }

    // MARK: Intro at login

    /// A video that plays once on every display when Aether starts at login; then the saved
    /// wallpapers come back. nil means no intro.
    @Published var introWallpaperID: UUID? =
        UserDefaults.standard.string(forKey: "Aether.IntroWallpaper").flatMap(UUID.init(uuidString:)) {
        didSet { UserDefaults.standard.set(introWallpaperID?.uuidString, forKey: "Aether.IntroWallpaper") }
    }
    private var introSnapshot: [String: DisplayAssignment]?
    private var introTask: Task<Void, Never>?

    /// Aether counts as started at login when it opens within ten minutes of the Mac starting
    /// up and "Launch at login" is on.
    nonisolated static func isLoginLaunch(uptime: TimeInterval, launchAtLoginEnabled: Bool) -> Bool {
        launchAtLoginEnabled && uptime < 600
    }

    /// Plays the intro once, then returns to the wallpapers that were showing before.
    @discardableResult
    func playIntroIfNeeded(library: WallpaperLibrary, displayManager: DisplayManager, launchAtLoginEnabled: Bool,
                           uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard Self.isLoginLaunch(uptime: uptime, launchAtLoginEnabled: launchAtLoginEnabled),
              let id = introWallpaperID, let intro = library.wallpaper(id: id),
              intro.kind == .animated, let url = intro.playableURL else { return false }
        introSnapshot = assignments
        for display in displayManager.displays {
            apply(intro, to: display, scalingMode: .fill, displayManager: displayManager, recordHistory: false)
        }
        introTask?.cancel()
        introTask = Task { [weak self] in
            let length = (try? await UntrustedMedia.video(url).load(.duration)).map(CMTimeGetSeconds) ?? 10
            let seconds = min(max(length.isFinite ? length : 10, 2), 60)
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self, let snapshot = self.introSnapshot else { return }
            self.introSnapshot = nil
            self.restoreSnapshot(snapshot, library: library, displayManager: displayManager)
            self.assignments = snapshot
            self.saveAssignments()
        }
        return true
    }

    /// Stops playback and closes the desktop windows without forgetting what was assigned.
    func shutDownForQuit() {
        // Quitting during the intro keeps the real wallpapers for next time.
        if let snapshot = introSnapshot { assignments = snapshot; saveAssignments(); introSnapshot = nil }
        // The same for a wallpaper that a rule for an app is showing.
        if let snapshot = appRuleSnapshot {
            assignments = afterAppRule(snapshot)
            saveAssignments()
            appRuleSnapshot = nil
        }
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        introTask?.cancel()
        idleTimer?.invalidate()
        AudioReactiveMonitor.shared.stop()
        for window in desktopWindows.values {
            Self.setPlaying(false, in: window)
            (window.contentView as? PlayerDesktopView)?.stop()
            window.orderOut(nil)
        }
        desktopWindows.removeAll()
    }

    /// Whether a display's wallpaper should animate now (not paused, not covered by windows).
    private func shouldPlay(displayID: String, window: NSWindow) -> Bool {
        guard !isSuspended else { return false }
        if isShowingIdleScreen { return true }
        guard let number = Self.screenNumber(of: window) else { return true }
        return !coveredScreens.contains(number)
    }

    /// Is this display's animation paused only because windows cover it? (Settings → Energy.)
    func isCovered(displayID: String) -> Bool {
        guard let window = desktopWindows[displayID], !isSuspended else { return false }
        return !shouldPlay(displayID: displayID, window: window)
    }

    private func applyPlaybackStates(force: Bool) {
        for (displayID, window) in desktopWindows {
            let playing = shouldPlay(displayID: displayID, window: window)
            if !force, playingState[displayID] == playing { continue }
            playingState[displayID] = playing
            Self.setPlaying(playing, in: window)
        }
        updateSoundNeed()
    }

    private static func setPlaying(_ playing: Bool, in window: NSWindow) {
        (window.contentView as? MetalSceneView)?.setPlaying(playing)
        if let video = window.contentView as? PlayerDesktopView {
            video.playback.setPlaying(playing)
            video.overlay?.setPlaying(playing)
        }
    }

    static func screenNumber(of window: NSWindow) -> UInt32? {
        (window.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    // MARK: Screen saver mode

    private func scheduleIdleCheck() {
        idleTimer?.invalidate()
        idleTimer = nil
        guard idleScreen.isEnabled || isShowingIdleScreen else { return }
        let interval: TimeInterval = isShowingIdleScreen ? 0.3 : 5
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIdle() }
        }
        idleTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func checkIdle() {
        let idle = IdleActivity.secondsSinceInput()
        if isShowingIdleScreen {
            // The click or key that started it (menu, Try It Now) must not end it at once.
            guard Date().timeIntervalSince(idleShownAt) > 1.5 else { return }
            if idle < 1 { setIdleScreen(false) }
            return
        }
        guard idleScreen.isEnabled, idle >= Double(idleScreen.safeMinutes * 60), !desktopWindows.isEmpty || hasScreenSaverPicks,
              policySystem?.hasFullScreenForegroundApp != true, policySystem?.isDisplaySleeping != true,
              !IdleActivity.isSomethingKeepingTheDisplayAwake() else { return }
        setIdleScreen(true)
    }

    /// Shows the wallpapers above every window now (from the menu bar), until the next input.
    func showIdleScreenNow() {
        guard !desktopWindows.isEmpty || hasScreenSaverPicks else { return }
        setIdleScreen(true)
    }

    private func setIdleScreen(_ show: Bool) {
        guard show != isShowingIdleScreen else { return }
        isShowingIdleScreen = show
        if show { idleShownAt = Date() }
        // Displays with a screen saver of their own get its window; the others raise their
        // desktop wallpaper above every window.
        let picks = show ? screenSaverPicks() : []
        if show { screenSaverWindows.show(picks) } else { screenSaverWindows.hide() }
        let ownScreenSaver = Set(picks.map(\.displayID))
        for (displayID, window) in desktopWindows {
            if show {
                guard !ownScreenSaver.contains(displayID) else { continue }
                window.level = .screenSaver
                window.orderFrontRegardless()
            } else {
                window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
                window.orderBack(nil)
            }
        }
        applyPlaybackStates(force: true)
        scheduleIdleCheck()
    }

    /// Keeps the macOS desktop picture (restart, lock and login screens, macOS's screen saver)
    /// matched to `wallpaper`: your own still images as they are, everything else as a sharp copy
    /// with the watermark unless it was removed.
    private func matchSystemDesktop(_ wallpaper: Wallpaper, displayID: String, screen: NSScreen,
                                    mode: WallpaperScalingMode, spanned: Bool,
                                    purpose: DesktopStandIn.Purpose = .desktop, watermarkRemoved: Bool? = nil) {
        guard syncSystemDesktop, let url = wallpaper.playableURL else { return }
        // While the lock screen shows a screen saver, a wallpaper change waits for the return.
        if purpose == .desktop, systemShowsScreenSavers.contains(displayID) { return }
        if !spanned, SystemDesktopSync.isEligible(wallpaper) {
            SystemDesktopSync.apply(url, to: screen, mode: mode)
        } else {
            // The copy is cut to the display's shape around the same point as the live wallpaper.
            let saved = purpose == .desktop ? assignments[displayID].flatMap { $0.wallpaperID == wallpaper.id ? $0.cropPosition : nil } : nil
            let crop = saved ?? wallpaper.focusPoint ?? .center
            // The copy is only the picture, so the mark inside it is enough where all of it shows.
            let showsMark = wallpaper.hasBurnedInMark && Self.mediaSize(of: wallpaper).flatMap {
                BurnedInMark.frame(picture: $0, on: screen.frame.size, mode: .fill, crop: crop)
            } != nil
            DesktopStandIn.apply(source: url, isVideo: wallpaper.kind == .animated,
                                 watermarked: wallpaper.requiresWatermark && !showsMark
                                     && !(watermarkRemoved ?? PurchaseStore.shared.isWatermarkRemoved),
                                 wallpaperID: wallpaper.id, displayID: displayID, screen: screen, purpose: purpose,
                                 crop: crop, burnedIn: wallpaper.hasBurnedInMark, look: wallpaper.activeLook)
        }
    }

    // MARK: Lock screen and macOS's screen saver (0.64.4)

    private var systemSaverRunning = false
    private var screenLocked = false
    /// Displays whose macOS desktop picture shows their screen saver right now.
    private var systemShowsScreenSavers: Set<String> = []

    /// macOS's own screen saver and the lock screen show the macOS desktop picture, which Aether
    /// keeps matched to the wallpaper. While either is up, a display with a screen saver of its
    /// own shows that picture there instead (a video as a still frame); the wallpaper's picture
    /// comes back when the person returns. AppServices calls this on macOS's notifications.
    func systemScreenSaverChanged(running: Bool? = nil, locked: Bool? = nil) {
        if let running { systemSaverRunning = running }
        if let locked { screenLocked = locked }
        let away = systemSaverRunning || screenLocked
        if away, systemShowsScreenSavers.isEmpty, syncSystemDesktop {
            let picks = screenSaverPicks()
            systemShowsScreenSavers = Set(picks.map(\.displayID))
            for pick in picks {
                matchSystemDesktop(pick.wallpaper, displayID: pick.displayID, screen: pick.screen, mode: .fill,
                                   spanned: false, purpose: .screenSaver)
            }
        } else if !away, !systemShowsScreenSavers.isEmpty {
            let shown = systemShowsScreenSavers
            systemShowsScreenSavers = []
            guard let library = screenSaverLibrary, let displays = screenSaverDisplays else { return }
            for displayID in shown {
                guard let assignment = assignments[displayID], let wallpaper = library.wallpaper(id: assignment.wallpaperID),
                      let screen = displays.screen(for: displayID) else { continue }
                matchSystemDesktop(wallpaper, displayID: displayID, screen: screen, mode: assignment.scalingMode,
                                   spanned: assignment.spanned == true)
            }
        }
    }

    /// After Support This Art (or Restore Purchases) the macOS desktop picture loses its watermark.
    /// `watermarkRemoved` is the purchase state just published (the store may not hold it yet).
    func refreshSystemDesktopPictures(library: WallpaperLibrary, displayManager: DisplayManager,
                                      watermarkRemoved: Bool? = nil) {
        for assignment in assignments.values {
            guard let wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  let screen = displayManager.screen(for: assignment.displayID) else { continue }
            matchSystemDesktop(wallpaper, displayID: assignment.displayID, screen: screen,
                               mode: assignment.scalingMode, spanned: assignment.spanned == true,
                               watermarkRemoved: watermarkRemoved)
        }
    }

    private var hasScreenSaverPicks: Bool { !(idleScreen.screenSavers ?? [:]).isEmpty }

    /// The screen savers chosen on the Screen Saver page that can play now (downloaded,
    /// display connected).
    private func screenSaverPicks() -> [ScreenSaverWindows.Pick] {
        guard let library = screenSaverLibrary, let displays = screenSaverDisplays else { return [] }
        return displays.displays.compactMap { display in
            guard let id = idleScreen.screenSaver(for: display.id), let wallpaper = library.wallpaper(id: id),
                  let url = wallpaper.playableURL, FileManager.default.isReadableFile(atPath: url.path),
                  let screen = displays.screen(for: display.id) else { return nil }
            return ScreenSaverWindows.Pick(displayID: display.id, wallpaper: wallpaper, url: url, screen: screen)
        }
    }

    // MARK: Focus filters

    /// A Focus filter turned on: show this wallpaper everywhere, remembering what was there.
    func applyForFocus(_ wallpaper: Wallpaper, displayManager: DisplayManager) {
        // A Focus outranks a rule for an app: when it ends, the wallpaper from before both returns.
        if focusSnapshot == nil { focusSnapshot = appRuleSnapshot.map(afterAppRule) ?? assignments }
        appRuleSnapshot = nil
        chosenDuringAppRule = []
        for display in displayManager.displays {
            apply(wallpaper, to: display, scalingMode: assignments[display.id]?.scalingMode ?? .fill,
                  displayManager: displayManager, recordHistory: false)
        }
    }

    /// The Focus ended: put back what was showing before it.
    func endFocus(library: WallpaperLibrary, displayManager: DisplayManager) {
        guard let snapshot = focusSnapshot else { return }
        focusSnapshot = nil
        restoreSnapshot(snapshot, library: library, displayManager: displayManager)
        focusEnded.send()
    }

    // MARK: Rules for apps and saved setups (0.67)

    /// Pauses every wallpaper while a chosen app is open or in front.
    func setPausedForApp(_ paused: Bool, system: SystemStateMonitor) {
        guard paused != isPausedForApp else { return }
        isPausedForApp = paused
        updatePlaybackPolicy(system: system)
    }

    /// A rule's app opened: show its wallpaper or setup, remembering what was there.
    func showForApp(_ target: [String: DisplayAssignment], library: WallpaperLibrary, displayManager: DisplayManager) {
        guard focusSnapshot == nil, !target.isEmpty else { return }
        if trial != nil { revertTrial(library: library, displayManager: displayManager) }
        // From one rule's app straight to another's: the first rule's wallpaper is not kept.
        let before = appRuleSnapshot.map(afterAppRule) ?? assignments
        appRuleSnapshot = before
        chosenDuringAppRule = []
        restoreSnapshot(before.merging(target) { $1 }, library: library, displayManager: displayManager)
    }

    /// The rule's app is done: put back what was showing, except where the person chose since.
    func endAppRule(library: WallpaperLibrary, displayManager: DisplayManager) {
        guard let snapshot = appRuleSnapshot else { return }
        let target = afterAppRule(snapshot), kept = chosenDuringAppRule
        appRuleSnapshot = nil
        chosenDuringAppRule = []
        restoreSnapshot(target, library: library, displayManager: displayManager, keeping: kept)
    }

    private func afterAppRule(_ snapshot: [String: DisplayAssignment]) -> [String: DisplayAssignment] {
        AppRulePolicy.restored(snapshot, current: assignments, chosen: chosenDuringAppRule)
    }

    /// Shows a saved setup because the person asked for it. Displays it doesn't name stay as they
    /// are. It can be undone, and playlists pause as after any other choice of theirs.
    @discardableResult
    func apply(_ setup: WallpaperSetup, library: WallpaperLibrary, displayManager: DisplayManager) -> Bool {
        let connected = Set(displayManager.displays.map(\.id))
        let wanted = setup.assignments.filter { id, assignment in
            connected.contains(id) && library.wallpaper(id: assignment.wallpaperID)?.playableURL != nil
        }
        guard !wanted.isEmpty else {
            status = String(localized: "This setup’s displays or wallpapers aren’t available right now")
            return false
        }
        if trial != nil { finishTrialWithoutRestoring() }
        captureUndoSnapshot()
        if isAppRuleShowing { chosenDuringAppRule.formUnion(wanted.keys) }
        together {
            restoreSnapshot(assignments.merging(wanted) { $1 }, library: library, displayManager: displayManager)
        }
        userChoices.send(Array(wanted.keys))
        undoNotice = UndoNotice(title: setup.name)
        status = String(localized: "Showing “\(setup.name)”")
        return true
    }

    /// Tells the desktop widget what is showing.
    func publishNowShowing() {
        // During `together` the widget is told once, after every display has changed.
        guard !isShowingBatch else { return }
        let count = mirrorDisplayManager.map { connectedAssignments(on: $0.displays).count } ?? assignments.count
        WidgetBridge.shared.publish(wallpaper: activeWallpaper, paused: isManuallyPaused || isSuspended,
                                    displayCount: count)
    }

    func removeCurrentWallpaper() {
        if !assignments.isEmpty { captureUndoSnapshot(); undoNotice = nil }
        if let snapshot = appRuleSnapshot { chosenDuringAppRule.formUnion(Set(assignments.keys).union(snapshot.keys)) }
        AudioReactiveMonitor.shared.stop()
        for displayID in Set(desktopWindows.keys).union(pendingWindows.keys) {
            removeWallpaper(from: displayID, preservingAssignment: false)
        }
        assignments.removeAll()
        playbackIssue = nil
        activeWallpaper = nil
        saveAssignments()
        status = String(localized: "Wallpaper stopped")
        publishNowShowing()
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
        shownWallpapers.removeValue(forKey: displayID)
        playingState.removeValue(forKey: displayID)
        guard let window = desktopWindows.removeValue(forKey: displayID) else { return }
        closeDesktopWindow(window)
        updateSoundNeed()
        updateClickMonitor()
    }

    /// Adds or removes the watermark on displays that show these wallpapers, after
    /// `WallpaperLibrary.recheckCatalogCopies` found out what the files are. Playback goes on.
    func originDidChange(for ids: Set<UUID>, library: WallpaperLibrary, displayManager: DisplayManager) {
        for id in ids {
            if library.wallpaper(id: id)?.requiresWatermark == true { catalogCopies.insert(id) }
            else { catalogCopies.remove(id) }
        }
        for (displayID, assignment) in assignments where ids.contains(assignment.wallpaperID) {
            guard let wallpaper = library.wallpaper(id: assignment.wallpaperID),
                  let screen = displayManager.screen(for: displayID) else { continue }
            if let window = desktopWindows[displayID] {
                watermarkViews[displayID]?.removeFromSuperview()
                installWatermark(for: wallpaper, in: window, screen: screen, displayID: displayID, mode: assignment.scalingMode,
                                 crop: assignment.cropPosition ?? wallpaper.focusPoint ?? .center, spanned: assignment.spanned == true)
            }
            shownWallpapers[displayID]?.contentOrigin = wallpaper.contentOrigin
            shownWallpapers[displayID]?.hasBurnedInMark = wallpaper.hasBurnedInMark
            matchSystemDesktop(wallpaper, displayID: displayID, screen: screen, mode: assignment.scalingMode,
                               spanned: assignment.spanned == true)
        }
    }

    /// The file of this wallpaper was replaced by its version with or without the watermark
    /// (`WallpaperLibrary.matchCopies`): shows the new file on the displays that show or load it.
    func fileDidChange(for id: UUID, library: WallpaperLibrary, displayManager: DisplayManager) {
        guard let current = library.wallpaper(id: id) else { return }
        let shown = assignments.values.filter { $0.wallpaperID == id }
        let loading = pendingRequests.filter { $0.value.wallpaperID == id }
        // A panorama always covers every display.
        if shown.contains(where: { $0.spanned == true })
            || loading.keys.contains(where: { (pendingWindows[$0]?.contentView as? PlayerDesktopView)?.spanFrame != nil }) {
            var wallpaper = current
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(loading.values.first?.rate ?? shown.first?.playbackRate ?? current.playbackRate)
            applySpanned(wallpaper, displayManager: displayManager, recordHistory: false)
            return
        }
        for display in displayManager.displays {
            let assignment = shown.first { $0.displayID == display.id }
            let request = loading[display.id]
            // A display that is already changing to another wallpaper is left alone.
            guard request != nil || (assignment != nil && pendingRequests[display.id] == nil),
                  let mode = request?.mode ?? assignment?.scalingMode else { continue }
            var wallpaper = current
            wallpaper.playbackRate = Wallpaper.safePlaybackRate(request?.rate ?? assignment?.playbackRate ?? current.playbackRate)
            apply(wallpaper, to: display, scalingMode: mode, displayManager: displayManager,
                  cropPosition: request?.crop ?? assignment?.cropPosition, recordHistory: false)
        }
    }

    /// The size of the picture or video, for finding the mark inside it.
    static func mediaSize(of wallpaper: Wallpaper) -> CGSize? {
        if wallpaper.kind == .staticImage { return wallpaper.playableURL.flatMap(pictureSize(at:)) }
        return wallpaper.variants.first.map { CGSize(width: $0.pixelWidth, height: $0.pixelHeight) }
    }

    private func installWatermark(for wallpaper: Wallpaper, in window: NSWindow, screen: NSScreen, displayID: String,
                                  mode: WallpaperScalingMode, crop: CropPosition, spanned: Bool) {
        watermarkViews.removeValue(forKey: displayID)
        guard wallpaper.requiresWatermark, let content = window.contentView else { return }
        // Keep clear of the Dock, including a Dock on the left side.
        let left = max(16, screen.visibleFrame.minX - screen.frame.minX + 16)
        let bottom = max(16, screen.visibleFrame.minY - screen.frame.minY + 16)
        // The part of the screen without the menu bar and the Dock, from the top left corner.
        let visible = CGRect(x: screen.visibleFrame.minX - screen.frame.minX, y: screen.frame.maxY - screen.visibleFrame.maxY,
                             width: screen.visibleFrame.width, height: screen.visibleFrame.height)
        let watermark = WallpaperWatermarkView.add(to: content, for: wallpaper, picture: spanned ? nil : Self.mediaSize(of: wallpaper),
                                                   mode: mode, crop: crop, corner: CGPoint(x: left, y: bottom), visible: visible)
        watermark.isHidden = PurchaseStore.shared.isWatermarkRemoved
        watermarkViews[displayID] = watermark
    }

    private func closeRetiringWindow(on displayID: String) {
        if let window = retiringWindows.removeValue(forKey: displayID) { closeDesktopWindow(window) }
    }

    private func closeDesktopWindow(_ window: NSWindow) {
        (window.contentView as? PlayerDesktopView)?.overlay?.setPlaying(false)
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
        let limit = Self.pictureSize(at: url).flatMap {
            MetalSceneView.desktopPixelLimit(imageSize: $0, screenPixels: Self.pixelSize(of: window.screen), mode: mode)
        }
        window.contentView = ImageDesktopView(image: Self.desktopPicture(url, pixelLimit: limit), mode: mode)
    }

    /// A picture's pixel size from its header, without decoding it; nil when macOS can't open it.
    nonisolated static func pictureSize(at url: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0 else { return nil }
        // EXIF orientations 5–8 turn the picture on its side.
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        return orientation >= 5 ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    static func pixelSize(of screen: NSScreen?) -> CGSize {
        guard let screen else { return .zero }
        return CGSize(width: screen.frame.width * screen.backingScaleFactor, height: screen.frame.height * screen.backingScaleFactor)
    }

    /// The picture at the size the display needs (or as it is, when it is no larger).
    static func desktopPicture(_ url: URL, pixelLimit: Int?) -> NSImage? {
        if let pixelLimit, let small = PreviewImageCache.downsample(url: url, maxPixel: pixelLimit) {
            return PreviewImageCache.makeImage(small)
        }
        // Already no larger than the display: decode it once at its own size (#43).
        if let size = pictureSize(at: url),
           let decoded = PreviewImageCache.downsample(url: url, maxPixel: Int(max(size.width, size.height).rounded(.up))) {
            return PreviewImageCache.makeImage(decoded)
        }
        return NSImage(contentsOf: url)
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
        // Aether ended without closing down while a rule for an app was showing its wallpaper.
        if let saved = UserDefaults.standard.data(forKey: Self.appRuleSnapshotKey) {
            if let before = try? JSONDecoder().decode([String: DisplayAssignment].self, from: saved) { assignments = before }
            UserDefaults.standard.removeObject(forKey: Self.appRuleSnapshotKey)
            saveAssignments()
        }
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
    /// A first frame decoded ahead of time (0.65.4): the change needn't wait for the decoder.
    private var preparedPoster: CGImage?
    var hasPreparedPoster: Bool { preparedPoster != nil }
    func holdPreparedPoster(_ image: CGImage) { preparedPoster = image }
    /// Shown as the change happens (not before, or it would flash ahead of the crossfade),
    /// and only until the video draws.
    func showPreparedPosterIfNeeded() {
        guard let poster = preparedPoster else { return }
        preparedPoster = nil
        surface.showDecodedPoster(poster)
    }
    var readinessDescription: String {
        let itemStatus = player.currentItem.map { String($0.status.rawValue) } ?? "none"
        return "Player=\(player.status.rawValue), item=\(itemStatus), rate=\(player.rate), surface=\(Int(surface.bounds.width))×\(Int(surface.bounds.height)), visible=\(window?.isVisible ?? false)."
    }
    private let mode: WallpaperScalingMode
    private let sourceSize: CGSize
    private let crop: CropPosition
    /// Cursor trail, light, clock and particle effects drawn over the video.
    var overlay: MetalSceneView? {
        didSet {
            guard oldValue !== overlay else { return }
            oldValue?.removeFromSuperview()
            if let overlay {
                overlay.frame = bounds
                overlay.autoresizingMask = [.width, .height]
                addSubview(overlay, positioned: .above, relativeTo: surface)
            }
        }
    }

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
    /// Set when one video is spread across several displays: the whole video's frame in this
    /// view's coordinates. The window clips everything outside this display.
    var spanFrame: CGRect? { didSet { needsLayout = true } }

    private func layoutVideo() {
        if let spanFrame {
            surface.frame = spanFrame
        } else {
            let rect = CropLayout.frame(source: sourceSize, container: bounds.size, mode: mode, position: crop)
            surface.frame = CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
        }
        overlay?.frame = bounds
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
        // The decoded bitmap itself, not the NSImage: Core Animation then keeps one copy of the
        // picture instead of the image plus its own rendering of it (#43, wallpaper-only memory).
        imageLayer.contents = image.flatMap { Self.bitmap(of: $0) } ?? image
        imageLayer.contentsGravity = mode == .fill ? .resizeAspectFill : .resizeAspect
        imageLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        layer?.addSublayer(imageLayer)
    }

    required init?(coder: NSCoder) { nil }

    static func bitmap(of image: NSImage) -> CGImage? {
        image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    override func layout() {
        super.layout()
        let rect = CropLayout.frame(source: sourceSize, container: bounds.size, mode: mode, position: crop)
        imageLayer.frame = CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }
}



/// How long since the last keyboard, mouse or trackpad input, and whether an app (a video
/// player, a presentation) is keeping the display awake. Neither needs a permission.
enum IdleActivity {
    static func secondsSinceInput() -> TimeInterval {
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    static func isSomethingKeepingTheDisplayAwake() -> Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let dictionary = status?.takeRetainedValue() as? [String: Any] else { return false }
        let count = (dictionary["PreventUserIdleDisplaySleep"] as? NSNumber)?.intValue ?? 0
        return count > 0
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
            && !wallpaper.requiresWatermark && !wallpaper.usesScene && wallpaper.activeLook == nil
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
