import AppKit
import Combine
import SwiftUI

/// Everything that keeps the desktop running, owned by the app rather than by a window.
///
/// Until 0.64, restoring the saved wallpapers, playlists, the menu-bar icon, shortcuts and the
/// widget buttons started when the main window appeared. After a restart macOS does not reopen a
/// window that was closed, so Aether started at login without any of this until the Dock icon was
/// clicked. Now `start()` runs once when the app finishes launching, with or without a window.
@MainActor
final class AppServices {
    static let shared = AppServices()

    let preferences = AppPreferences()
    let library = WallpaperLibrary()
    let engine = WallpaperEngine()
    let displays = DisplayManager()
    let automation = AutomationManager()
    let system = SystemStateMonitor()
    let launchAtLogin = LaunchAtLoginManager()

    private(set) var hasStarted = false
    private var statusItem: StatusItemController?
    private var subscriptions: Set<AnyCancellable> = []
    private var catalogRefresh: Task<Void, Never>?
    private var lockObservers: [NSObjectProtocol] = []

    private init() {}

    /// Starts the desktop once. Safe to call again; later calls do nothing.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        // Old small copies of imports go in the background; it never delays the wallpapers.
        Task.detached(priority: .background) { PreviewDiskCache.prune() }
        // Pages always start on Discover now; drop the page saved by older versions.
        UserDefaults.standard.removeObject(forKey: "Aether.LastSection")

        // 0. Repairs after an update (migrations, launch at login); never blocks launch.
        UpdateCoordinator.live(launchAtLogin: launchAtLogin).run()

        // 1. The wallpapers first, so the desktop is back as soon as possible.
        engine.screenSaverLibrary = library
        engine.screenSaverDisplays = displays
        observeLockAndScreenSaver()
        engine.setSceneFrameLimit(preferences.sceneFPS)
        system.bindPlaybackPolicy(to: engine)
        // The widget always gets fresh data at launch, also when nothing changed (update safety).
        WidgetBridge.shared.republish()
        if library.hasUnopenedDownloads {
            // Downloaded catalog wallpapers are decrypted off the main thread first (#37); the
            // window and menus work meanwhile.
            Task { [weak self] in
                await self?.library.openDownloadedWallpapers()
                self?.restoreDesktop()
            }
        } else {
            restoreDesktop()
        }

        startControlsAndHousekeeping()
    }

    /// Puts the saved wallpapers back and starts playlists.
    private func restoreDesktop() {
        if engine.prepareSession(restoreSaved: preferences.restoreOnLaunch) {
            if preferences.restoreOnLaunch {
                engine.restoreAssignments(library: library, displayManager: displays)
            }
            let playsIntro = engine.playIntroIfNeeded(library: library, displayManager: displays,
                                                      launchAtLoginEnabled: launchAtLogin.isEnabled)
            engine.updatePlaybackPolicy(system: system)
            automation.start(library: library, engine: engine, displayManager: displays)
            // During the intro, playlists wait for their next regular check.
            if !playsIntro { automation.tick(library: library, engine: engine, displayManager: displays) }
        }
        engine.restoreTimedPause(system: system)
        // Also when nothing was restored: the widget then says "Open Aether" instead of keeping
        // what an older version wrote.
        engine.publishNowShowing()
    }

    private func startControlsAndHousekeeping() {
        // 2. Controls that work without the window.
        AetherIntentBridge.shared.connect(library: library, engine: engine, displays: displays,
                                          automation: automation, system: system)
        let perform: (HotKeyManager.Action) -> Void = { [library, engine, displays, automation, system] action in
            switch action {
            case .next: automation.skip(.next, library: library, engine: engine, displayManager: displays)
            case .previous: automation.skip(.previous, library: library, engine: engine, displayManager: displays)
            case .pause:
                engine.isManuallyPaused.toggle()
                engine.updatePlaybackPolicy(system: system)
            }
        }
        HotKeyManager.shared.start(handler: perform)
        // The desktop widget's Next and Pause buttons.
        WidgetBridge.shared.start(perform)
        if statusItem == nil {
            statusItem = StatusItemController(preferences: preferences, engine: engine,
                library: library, displays: displays, system: system, automation: automation)
        }
        CloudSyncService.shared.connect(library: library, automation: automation, engine: engine, displays: displays)
        // Popular counts what people keep for a day (only reported with usage sharing on).
        KeepTally.shared.start(engine: engine, library: library, system: system)

        // 3. Housekeeping.
        library.removeStalePartialDownloads()
        if preferences.autoCleanDownloads {
            let lastUsed = Dictionary(engine.history.map { ($0.assignment.wallpaperID, $0.date) },
                                      uniquingKeysWith: { max($0, $1) })
            let applied = Set(engine.assignments.values.map(\.wallpaperID))
                .union(automation.playlists.flatMap(\.wallpaperIDs))
            let unused = library.unusedCatalogDownloads(applied: applied, lastUsed: lastUsed, olderThanDays: 30)
            library.removeDownloads(unused)
        }

        observeChanges()
        Task { [library] in
            await PurchaseStore.shared.start()
            // The calendar line under the clock, only if it is on and access was already given.
            if AppServices.shared.engine.livingScene.clock.showsNextEvent, NextEventProvider.currentAccess() == .allowed {
                await NextEventProvider.shared.start()
            }
            await library.refreshCatalog()
            await CommunityStore.shared.recordActiveDay()
        }
        // Keep the wallpapers current while Aether runs for days; the list is small.
        catalogRefresh = Task { [library] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6 * 3600))
                if !Task.isCancelled { await library.refreshCatalog() }
            }
        }
    }

    /// Changes that used to be watched by the main window, so they now work while it is closed.
    /// macOS announces its screen saver and the lock screen to every app (0.64.4); the lock screen
    /// then shows each display's chosen screen saver. Receiving these needs no permission.
    private func observeLockAndScreenSaver() {
        let center = DistributedNotificationCenter.default()
        let events: [(String, Bool?, Bool?)] = [
            ("com.apple.screensaver.didstart", true, nil), ("com.apple.screensaver.didstop", false, nil),
            ("com.apple.screenIsLocked", nil, true), ("com.apple.screenIsUnlocked", nil, false)
        ]
        for (name, running, locked) in events {
            lockObservers.append(center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.engine.systemScreenSaverChanged(running: running, locked: locked) }
            })
        }
    }

    private func observeChanges() {
        displays.$displays
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                engine.reconcileDisplays(library: library, displayManager: displays)
            }
            .store(in: &subscriptions)
        system.$isDisplaySleeping
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] sleeping in
                guard let self else { return }
                if !sleeping {
                    displays.refresh()
                    engine.reconcileDisplays(library: library, displayManager: displays)
                }
                engine.updatePlaybackPolicy(system: system)
            }
            .store(in: &subscriptions)
        engine.$pauseOnBattery
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                engine.updatePlaybackPolicy(system: system)
            }
            .store(in: &subscriptions)
        engine.$pauseForFullScreenApps
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                engine.updatePlaybackPolicy(system: system)
            }
            .store(in: &subscriptions)
        PurchaseStore.shared.$isWatermarkRemoved
            .removeDuplicates()
            .dropFirst()
            .filter { $0 }
            .sink { [weak self] removed in
                guard let self else { return }
                // @Published sends the new value before the property changes, so the store still
                // reads false here: pass the value on (0.64.16; supporters' lock screen had the watermark).
                engine.refreshSystemDesktopPictures(library: library, displayManager: displays,
                                                    watermarkRemoved: removed)
            }
            .store(in: &subscriptions)
        library.$newlyArrived
            .map { $0.map(\.id) }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                NotificationService.shared.announceArrivals(library.newlyArrived)
            }
            .store(in: &subscriptions)
    }
}
