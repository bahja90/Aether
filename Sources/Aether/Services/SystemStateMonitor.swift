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
}
