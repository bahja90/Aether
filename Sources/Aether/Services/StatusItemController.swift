import AppKit
import Combine

/// Native status item: model updates never rebuild a SwiftUI menu-bar scene.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let engine: WallpaperEngine
    private let library: WallpaperLibrary
    private let displays: DisplayManager
    private let system: SystemStateMonitor
    private let automation: AutomationManager
    private let desktopRules: DesktopRules
    private var item: NSStatusItem?
    private var visibility: AnyCancellable?

    init(preferences: AppPreferences, engine: WallpaperEngine, library: WallpaperLibrary,
         displays: DisplayManager, system: SystemStateMonitor, automation: AutomationManager,
         desktopRules: DesktopRules) {
        self.engine = engine; self.library = library; self.displays = displays
        self.system = system; self.automation = automation; self.desktopRules = desktopRules
        super.init()
        setVisible(preferences.showMenuBar)
        visibility = preferences.objectWillChange.sink { [weak self, weak preferences] _ in
            // objectWillChange precedes the new value. Read after the transaction.
            DispatchQueue.main.async { [weak self, weak preferences] in
                guard let preferences else { return }
                self?.setVisible(preferences.showMenuBar)
            }
        }
    }

    private func setVisible(_ visible: Bool) {
        if visible, item == nil {
            let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            status.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Aether Engine")
            status.button?.toolTip = "Aether Engine wallpapers"
            let menu = NSMenu(); menu.delegate = self
            status.menu = menu
            item = status
        } else if !visible, let existing = item {
            NSStatusBar.system.removeStatusItem(existing)
            item = nil
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let summary = NSMenuItem(title: engine.suspensionReason.map { String(localized: "Paused for \($0)") } ?? engine.status,
                                 action: nil, keyEquivalent: "")
        menu.addItem(summary)
        // What runs where, so multi-display users can verify every screen at a glance.
        for display in displays.displays {
            let title = engine.assignments[display.id].flatMap { library.wallpaper(id: $0.wallpaperID)?.title }
                ?? String(localized: "No wallpaper")
            let row = NSMenuItem(title: "\(display.name): \(title)", action: nil, keyEquivalent: "")
            row.image = NSImage(systemSymbolName: display.isMain ? "menubar.rectangle" : "display", accessibilityDescription: nil)
            row.isEnabled = false
            menu.addItem(row)
        }
        menu.addItem(.separator())
        if let trial = engine.trial {
            let note = NSMenuItem(title: String(localized: "Trying “\(trial.title)”"), action: nil, keyEquivalent: "")
            note.isEnabled = false; menu.addItem(note)
            add(String(localized: "Keep This Wallpaper"), to: menu, action: #selector(keepTrial))
            add(String(localized: "Revert"), to: menu, action: #selector(revertTrial))
            menu.addItem(.separator())
        }
        if automation.isAutomationPaused {
            let note = NSMenuItem(title: String(localized: "Playlist paused: you chose a wallpaper"), action: nil, keyEquivalent: "")
            note.isEnabled = false; menu.addItem(note)
            add(String(localized: "Resume Playlist"), to: menu, action: #selector(resumeAutomation))
            menu.addItem(.separator())
        }
        if let rule = desktopRules.activeRule {
            let note = NSMenuItem(title: String(localized: "A rule for \(rule.appName) is active"), action: nil, keyEquivalent: "")
            note.isEnabled = false; menu.addItem(note)
            menu.addItem(.separator())
        }
        add(String(localized: "Open Aether Engine"), to: menu, action: #selector(openApp))
        add(String(localized: "Next Wallpaper"), to: menu, action: #selector(nextWallpaper))
        add(String(localized: "Previous Wallpaper"), to: menu, action: #selector(previousWallpaper), enabled: !engine.history.isEmpty)
        add(engine.isManuallyPaused ? String(localized: "Resume Animation") : String(localized: "Pause Animation"), to: menu,
            action: #selector(togglePause), enabled: !engine.assignments.isEmpty)
        let pauses = NSMenu()
        for duration in PauseDuration.allCases {
            let row = add(duration.title, to: pauses, action: #selector(pauseFor(_:)))
            row.representedObject = duration.rawValue
        }
        let pauseParent = NSMenuItem(title: String(localized: "Pause For"), action: nil, keyEquivalent: "")
        pauseParent.submenu = pauses; pauseParent.isEnabled = !engine.assignments.isEmpty; menu.addItem(pauseParent)
        add(String(localized: "Undo Wallpaper Change"), to: menu, action: #selector(undoChange), enabled: engine.canUndo)
        let wallpapers = NSMenu()
        for wallpaper in library.wallpapers where wallpaper.playableURL != nil {
            let row = add(wallpaper.title, to: wallpapers, action: #selector(applyWallpaper(_:)))
            row.representedObject = wallpaper.id.uuidString
        }
        let parent = NSMenuItem(title: String(localized: "Apply to All Displays"), action: nil, keyEquivalent: "")
        parent.submenu = wallpapers; menu.addItem(parent)
        let playlists = NSMenu()
        for playlist in automation.playlists {
            let row = add(playlist.name, to: playlists, action: #selector(startPlaylist(_:)))
            row.representedObject = playlist.id.uuidString
        }
        add(String(localized: "Stop Playlist"), to: playlists, action: #selector(stopPlaylist))
        let playlistParent = NSMenuItem(title: String(localized: "Playlist"), action: nil, keyEquivalent: "")
        playlistParent.submenu = playlists; menu.addItem(playlistParent)
        if !desktopRules.setups.isEmpty {
            let setups = NSMenu()
            for setup in desktopRules.setups {
                let row = add(setup.name, to: setups, action: #selector(showSetup(_:)))
                row.representedObject = setup.id.uuidString
            }
            let setupParent = NSMenuItem(title: String(localized: "Saved Setups"), action: nil, keyEquivalent: "")
            setupParent.submenu = setups; menu.addItem(setupParent)
        }
        let quality = NSMenu()
        for mode in PerformanceMode.allCases {
            let row = add(String(localized: String.LocalizationValue(mode.rawValue)), to: quality, action: #selector(setQuality(_:)))
            row.representedObject = mode.rawValue
            row.state = engine.performanceMode == mode ? .on : .off
        }
        let qualityParent = NSMenuItem(title: String(localized: "Quality"), action: nil, keyEquivalent: "")
        qualityParent.submenu = quality; menu.addItem(qualityParent)
        add(String(localized: "Show Wallpaper Over Everything"), to: menu, action: #selector(showIdleScreen),
            enabled: !engine.assignments.isEmpty)
        add(String(localized: "Stop All Wallpapers"), to: menu, action: #selector(stopAll), enabled: !engine.assignments.isEmpty)
        menu.addItem(.separator())
        add(String(localized: "Quit Aether Engine"), to: menu, action: #selector(quit))
    }

    @discardableResult
    private func add(_ title: String, to menu: NSMenu, action: Selector, enabled: Bool = true) -> NSMenuItem {
        let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
        row.target = self; row.isEnabled = enabled
        menu.autoenablesItems = false; menu.addItem(row)
        return row
    }

    @objc private func openApp() {
        MainWindowCoordinator.shared.show()
    }
    @objc private func togglePause() {
        engine.isManuallyPaused.toggle(); engine.updatePlaybackPolicy(system: system)
    }
    @objc private func pauseFor(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let duration = PauseDuration(rawValue: raw) else { return }
        engine.pause(for: duration, system: system)
    }
    @objc private func undoChange() { engine.undoLastChange(library: library, displayManager: displays) }
    @objc private func keepTrial() { engine.keepTrial() }
    @objc private func revertTrial() { engine.revertTrial(library: library, displayManager: displays) }
    @objc private func stopAll() { engine.removeCurrentWallpaper() }
    @objc private func showIdleScreen() {
        // Give the menu a moment to close so the click that chose this doesn't end it at once.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            self?.engine.showIdleScreenNow()
        }
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func stopPlaylist() { automation.stop() }
    @objc private func resumeAutomation() { automation.resume() }
    @objc private func setQuality(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = PerformanceMode(rawValue: raw) {
            engine.performanceMode = mode
        }
    }
    @objc private func applyWallpaper(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw),
              let wallpaper = library.wallpaper(id: id) else { return }
        for display in displays.displays {
            engine.apply(wallpaper, to: display, scalingMode: engine.assignments[display.id]?.scalingMode ?? .fill,
                         displayManager: displays, byUser: true)
        }
    }
    @objc private func showSetup(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw),
              let setup = desktopRules.setups.first(where: { $0.id == id }) else { return }
        engine.apply(setup, library: library, displayManager: displays)
    }
    @objc private func nextWallpaper() {
        automation.skip(.next, library: library, engine: engine, displayManager: displays)
    }
    @objc private func previousWallpaper() {
        automation.skip(.previous, library: library, engine: engine, displayManager: displays)
    }
    @objc private func startPlaylist(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw),
              let playlist = automation.playlists.first(where: { $0.id == id }) else { return }
        automation.activate(playlist)
    }
}
