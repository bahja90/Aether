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
    private var item: NSStatusItem?
    private var visibility: AnyCancellable?

    init(preferences: AppPreferences, engine: WallpaperEngine, library: WallpaperLibrary,
         displays: DisplayManager, system: SystemStateMonitor, automation: AutomationManager) {
        self.engine = engine; self.library = library; self.displays = displays
        self.system = system; self.automation = automation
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
            status.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Aether")
            status.button?.toolTip = "Aether wallpapers"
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
        let summary = NSMenuItem(title: engine.suspensionReason.map { "Paused for \($0)" } ?? engine.status,
                                 action: nil, keyEquivalent: "")
        menu.addItem(summary)
        menu.addItem(.separator())
        add("Open Aether", to: menu, action: #selector(openApp))
        add(engine.isManuallyPaused ? "Resume Animation" : "Pause Animation", to: menu,
            action: #selector(togglePause), enabled: !engine.assignments.isEmpty)
        let wallpapers = NSMenu()
        for wallpaper in library.wallpapers where wallpaper.playableURL != nil {
            let row = add(wallpaper.title, to: wallpapers, action: #selector(applyWallpaper(_:)))
            row.representedObject = wallpaper.id.uuidString
        }
        let parent = NSMenuItem(title: "Apply Wallpaper", action: nil, keyEquivalent: "")
        parent.submenu = wallpapers; menu.addItem(parent)
        let playlists = NSMenu()
        for playlist in automation.playlists {
            let row = add(playlist.name, to: playlists, action: #selector(startPlaylist(_:)))
            row.representedObject = playlist.id.uuidString
        }
        add("Stop Playlist", to: playlists, action: #selector(stopPlaylist))
        let playlistParent = NSMenuItem(title: "Playlist", action: nil, keyEquivalent: "")
        playlistParent.submenu = playlists; menu.addItem(playlistParent)
        let quality = NSMenu()
        for mode in PerformanceMode.allCases {
            let row = add(mode.rawValue, to: quality, action: #selector(setQuality(_:)))
            row.representedObject = mode.rawValue
            row.state = engine.performanceMode == mode ? .on : .off
        }
        let qualityParent = NSMenuItem(title: "Quality", action: nil, keyEquivalent: "")
        qualityParent.submenu = quality; menu.addItem(qualityParent)
        add("Stop All Wallpapers", to: menu, action: #selector(stopAll), enabled: !engine.assignments.isEmpty)
        menu.addItem(.separator())
        add("Quit Aether", to: menu, action: #selector(quit))
    }

    @discardableResult
    private func add(_ title: String, to menu: NSMenu, action: Selector, enabled: Bool = true) -> NSMenuItem {
        let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
        row.target = self; row.isEnabled = enabled
        menu.autoenablesItems = false; menu.addItem(row)
        return row
    }

    @objc private func openApp() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    }
    @objc private func togglePause() {
        engine.isManuallyPaused.toggle(); engine.updatePlaybackPolicy(system: system)
    }
    @objc private func stopAll() { engine.removeCurrentWallpaper() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func stopPlaylist() { automation.stop() }
    @objc private func setQuality(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = PerformanceMode(rawValue: raw) {
            engine.performanceMode = mode
        }
    }
    @objc private func applyWallpaper(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw),
              let wallpaper = library.wallpaper(id: id), let display = displays.displays.first else { return }
        engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays)
    }
    @objc private func startPlaylist(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw),
              let playlist = automation.playlists.first(where: { $0.id == id }) else { return }
        automation.activate(playlist)
    }
}
