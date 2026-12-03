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

    deinit {
        if let powerObserver { NotificationCenter.default.removeObserver(powerObserver) }
        if let workspaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver) }
        timer?.invalidate()
        for observer in lifecycleObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    func refreshPowerState() {
        defer { playbackEngine?.updatePlaybackPolicy(system: self) }
        isReduceMotionEnabled = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        let thermal = ProcessInfo.processInfo.thermalState
        isThermallyConstrained = thermal == .serious || thermal == .critical
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else {
            isOnBattery = false
            return
        }
        isOnBattery = (source as String) == kIOPSBatteryPowerValue
    }

    func refreshForegroundState() {
        defer { playbackEngine?.updatePlaybackPolicy(system: self) }
        let onScreen = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let covered = Self.coveredScreens(windows: onScreen)
        if covered != coveredScreens { coveredScreens = covered }
        guard let application = NSWorkspace.shared.frontmostApplication,
              application.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            hasFullScreenForegroundApp = false
            return
        }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            hasFullScreenForegroundApp = false
            return
        }
        hasFullScreenForegroundApp = windows.contains { window in
            guard let owner = window[kCGWindowOwnerPID as String] as? NSNumber,
                  owner.int32Value == application.processIdentifier,
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return NSScreen.screens.contains { screen in
                abs(rect.width - screen.frame.width) < 2 && abs(rect.height - screen.frame.height) < 2
            }
        }
    }

    /// A screen counts as covered when one normal window hides at least 97% of its usable area
    /// (a zoomed or full-size window). Window titles are never read; only position and size.
    static func coveredScreens(windows: [[String: Any]], screens: [NSScreen] = NSScreen.screens) -> Set<UInt32> {
        guard let primary = screens.first else { return [] }
        let rects: [CGRect] = windows.compactMap { window in
            guard (window[kCGWindowLayer as String] as? Int) == 0,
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
