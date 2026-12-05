import AppKit
import IOKit.ps
import SwiftUI

@MainActor
final class SystemStateMonitor: ObservableObject {
    @Published private(set) var isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published private(set) var isOnBattery = false
    @Published private(set) var hasFullScreenForegroundApp = false
    @Published private(set) var isDisplaySleeping = false
    @Published private(set) var isReduceMotionEnabled = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    @Published private(set) var isThermallyConstrained = false
    /// Screens (NSScreenNumber) whose desktop is completely hidden behind a window.
    @Published private(set) var coveredScreens: Set<UInt32> = []
    /// Screens (NSScreenNumber) where the frontmost app is full screen (including games that
    /// draw above other windows). Only these displays pause, not every display.
    @Published private(set) var fullScreenScreens: Set<UInt32> = []

    private var powerObserver: NSObjectProtocol?
    private var workspaceObserver: NSObjectProtocol?
    private var timer: Timer?
    private var lifecycleObservers: [NSObjectProtocol] = []
    private weak var playbackEngine: WallpaperEngine?

    func bindPlaybackPolicy(to engine: WallpaperEngine) {
        playbackEngine = engine
        engine.updatePlaybackPolicy(system: self)
    }

    init() {
        refreshPowerState()
        refreshForegroundState()
        powerObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.refreshPowerState() } }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.refreshForegroundState() } }
        // Entering or leaving a full-screen Space changes what covers each display at once,
        // so check right away instead of waiting for the 3-second timer.
        lifecycleObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.refreshForegroundState() } })
        // Minimising, hiding or closing windows doesn't switch apps, so nothing above notices it.
        // macOS reports right away when Aether's own wallpaper windows become visible or hidden,
        // and when other apps hide, show or quit; check on each of these, so effects start without
        // waiting for the timer (which macOS slows down while Aether's windows are hidden).
        lifecycleObservers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.refreshSoon() } })
        for name in [NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
                     NSWorkspace.didDeactivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            lifecycleObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in Task { @MainActor in self?.refreshSoon() } })
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshForegroundState()
                self?.refreshPowerState()
            }
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            lifecycleObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.isDisplaySleeping = true
                    self.playbackEngine?.updatePlaybackPolicy(system: self)
                }
            })
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            lifecycleObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isDisplaySleeping = false
                    self?.refreshPowerState()
                    self?.refreshForegroundState()
                }
            })
        }
    }

    private var followUps: [Task<Void, Never>] = []

    /// Checks now and twice more over the next second: a window that is being minimised still
    /// counts as on screen until its animation ends.
    func refreshSoon() {
        refreshForegroundState()
        for task in followUps { task.cancel() }
        followUps = [0.45, 1.1].map { delay in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.refreshForegroundState()
            }
        }
    }

    deinit {
        if let powerObserver { NotificationCenter.default.removeObserver(powerObserver) }
        if let workspaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver) }
        timer?.invalidate()
        for observer in lifecycleObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refreshPowerState() {
        defer { playbackEngine?.updatePlaybackPolicy(system: self) }
        // Assign only real changes: every assignment to a @Published value, even of the same
        // value, makes the views that watch this monitor (the whole main window and Settings)
        // redraw, and this runs every 3 seconds.
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if isReduceMotionEnabled != reduceMotion { isReduceMotionEnabled = reduceMotion }
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        if isLowPowerModeEnabled != lowPower { isLowPowerModeEnabled = lowPower }
        let thermal = ProcessInfo.processInfo.thermalState
        let constrained = thermal == .serious || thermal == .critical
        if isThermallyConstrained != constrained { isThermallyConstrained = constrained }
        var battery = false
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() {
            battery = (source as String) == kIOPSBatteryPowerValue
        }
        if isOnBattery != battery { isOnBattery = battery }
    }

    func refreshForegroundState() {
        defer { playbackEngine?.updatePlaybackPolicy(system: self) }
        let onScreen = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let covered = Self.coveredScreens(windows: onScreen)
        if covered != coveredScreens { coveredScreens = covered }
        guard let application = NSWorkspace.shared.frontmostApplication,
              application.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            if !fullScreenScreens.isEmpty { fullScreenScreens = [] }
            if hasFullScreenForegroundApp { hasFullScreenForegroundApp = false }
            return
        }
        let screens = Self.fullScreenScreens(windows: onScreen, ownerPID: application.processIdentifier)
        if screens != fullScreenScreens { fullScreenScreens = screens }
        if hasFullScreenForegroundApp != !screens.isEmpty { hasFullScreenForegroundApp = !screens.isEmpty }
    }

    /// Normal windows (layer 0) and the top "shielding" layer that full-screen games use.
    nonisolated static func isCoveringLayer(_ layer: Int) -> Bool {
        layer == 0 || layer == Int(CGShieldingWindowLevel())
    }

    /// The screens on which `ownerPID` has a window as large as the whole screen.
    static func fullScreenScreens(windows: [[String: Any]], ownerPID: pid_t,
                                  screens: [NSScreen] = NSScreen.screens) -> Set<UInt32> {
        guard let primary = screens.first else { return [] }
        var result = Set<UInt32>()
        for window in windows {
            guard let owner = window[kCGWindowOwnerPID as String] as? NSNumber, owner.int32Value == ownerPID,
                  let layer = window[kCGWindowLayer as String] as? Int, isCoveringLayer(layer),
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { continue }
            for screen in screens {
                guard let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
                else { continue }
                // Window bounds use a top-left origin on the primary display.
                let frame = CGRect(x: screen.frame.minX, y: primary.frame.maxY - screen.frame.maxY,
                                   width: screen.frame.width, height: screen.frame.height)
                if isFullScreen(rect, on: frame) { result.insert(number) }
            }
        }
        return result
    }

    /// A window fills a screen when it covers at least 99% of the whole screen, menu bar included.
    nonisolated static func isFullScreen(_ window: CGRect, on screen: CGRect) -> Bool {
        guard screen.width > 0, screen.height > 0 else { return false }
        let overlap = window.intersection(screen)
        guard !overlap.isNull else { return false }
        return overlap.width * overlap.height >= screen.width * screen.height * 0.99
    }

    /// A screen counts as covered when one normal window hides at least 97% of its usable area
    /// (a zoomed or full-size window). Window titles are never read; only position and size.
    static func coveredScreens(windows: [[String: Any]], screens: [NSScreen] = NSScreen.screens) -> Set<UInt32> {
        guard let primary = screens.first else { return [] }
        let rects: [CGRect] = windows.compactMap { window in
            guard let layer = window[kCGWindowLayer as String] as? Int, Self.isCoveringLayer(layer),
                  ((window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1) > 0.1,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            return rect
        }
        var result = Set<UInt32>()
        for screen in screens {
            guard let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { continue }
            // Window bounds use a top-left origin on the primary display.
            let visible = screen.visibleFrame
            let area = CGRect(x: visible.minX, y: primary.frame.maxY - visible.maxY, width: visible.width, height: visible.height)
            if Self.isCovered(area, by: rects) { result.insert(number) }
        }
        return result
    }

    nonisolated static func isCovered(_ area: CGRect, by windows: [CGRect]) -> Bool {
        guard area.width > 0, area.height > 0 else { return false }
        let target = area.width * area.height * 0.97
        return windows.contains { rect in
            let overlap = rect.intersection(area)
            return !overlap.isNull && overlap.width * overlap.height >= target
        }
    }
}
