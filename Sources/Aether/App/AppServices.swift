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
    let desktopRules = DesktopRules()

    private(set) var hasStarted = false
    private var statusItem: StatusItemController?
    private var subscriptions: Set<AnyCancellable> = []
    private var catalogRefresh: Task<Void, Never>?
    private var copyMatch: Task<Void, Never>?
    private var copyMatchIsForSupporter = false
    private var copyMatchRun: UUID?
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
                self?.matchCopies()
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
        // Rules for apps start once the saved wallpapers are back, so there is something to return to.
        desktopRules.start(library: library, engine: engine, displays: displays, system: system)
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
                library: library, displays: displays, system: system, automation: automation,
                desktopRules: desktopRules)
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
        library.cleanCopyMissing = { [weak self] in self?.matchCopies() }
        Task { [library] in
            await PurchaseStore.shared.start()
            // The calendar line under the clock, only if it is on and access was already given.
            if AppServices.shared.engine.livingScene.clock.showsNextEvent, NextEventProvider.currentAccess() == .allowed {
                await NextEventProvider.shared.start()
            }
            await CommunityStore.shared.recordActiveDay()
        }
        // Keep the wallpapers current while Aether runs for days; the list is small. A check that
        // fails (at login the network is often not up yet) is tried again within minutes, not in
        // 6 hours, so "Can't check for new wallpapers" goes away by itself (0.65 QA).
        catalogRefresh = Task { [weak self, library] in
            var failures = 0
            // Also before the first network check, which can take long or fail.
            await self?.checkSupportState()
            while !Task.isCancelled {
                failures = await library.refreshCatalog() ? 0 : failures + 1
                await self?.checkSupportState()
                try? await Task.sleep(for: Self.nextCatalogCheck(afterFailures: failures))
            }
        }
    }

    /// Keeps "Support this art" true while Aether runs: reads Apple's purchase record again, and
    /// gives copies of Aether wallpapers found among the imports their watermark (0.65.6).
    private func checkSupportState() async {
        await PurchaseStore.shared.refreshEntitlements()
        let changed = await library.recheckCatalogCopies()
        if !changed.isEmpty { engine.originDidChange(for: changed, library: library, displayManager: displays) }
        matchCopies()
    }

    /// Swaps downloaded Aether wallpapers for the version that fits the purchase (0.66): after
    /// Support This Art or a refund, at launch, and with every catalog check. When Aether's server
    /// can't be reached it tries again after the same waits as the catalog check.
    private func matchCopies() {
        let store = PurchaseStore.shared
        // Before Apple's records were read once, a supporter would look like someone who isn't.
        guard store.hasReadEntitlements else { return }
        let isSupporter = store.signedPurchase != nil
        if copyMatch != nil {
            if copyMatchIsForSupporter == isSupporter { return }
            copyMatch?.cancel()
        }
        guard library.needsCopyMatch(isSupporter: isSupporter) else {
            copyMatch = nil
            copyMatchRun = nil
            store.cleanCopies = .ready
            return
        }
        copyMatchIsForSupporter = isSupporter
        let run = UUID()
        copyMatchRun = run
        copyMatch = Task { [weak self, library, engine, displays] in
            var failures = 0
            var outcome = WallpaperLibrary.CopyMatch.done
            while !Task.isCancelled {
                if isSupporter, failures == 0 { store.cleanCopies = .downloading }
                outcome = await library.matchCopies(isSupporter: isSupporter, first: Set(engine.assignments.values.map(\.wallpaperID))) {
                    engine.fileDidChange(for: $0, library: library, displayManager: displays)
                }
                guard !Task.isCancelled, outcome == .tryAgainSoon else { break }
                failures += 1
                if isSupporter { store.cleanCopies = .waitingForServer }
                try? await Task.sleep(for: Self.nextCatalogCheck(afterFailures: failures))
            }
            // A newer run took over.
            guard let self, copyMatchRun == run else { return }
            copyMatch = nil
            store.cleanCopies = isSupporter && outcome == .tryAgainLater ? .refused : .ready
        }
    }

    /// Waits after a failed catalog check: 30 s, 2 min, 10 min, then every 30 min; 6 hours after a good one.
    nonisolated static let catalogRetryDelays: [Duration] = [.seconds(30), .seconds(120), .seconds(600), .seconds(1800)]
    nonisolated static func nextCatalogCheck(afterFailures failures: Int) -> Duration {
        guard failures > 0 else { return .seconds(6 * 3600) }
        return catalogRetryDelays[min(failures, catalogRetryDelays.count) - 1]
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
        // 0.65.4: once the wallpapers or the playlist settle, decode what Next would show next,
        // so Next changes every screen and the widget at once. (Read a second later: `$assignments`
        // fires before the new value is stored.)
        engine.$assignments.map { _ in () }
            .merge(with: automation.$activePlaylistID.map { _ in () }, automation.$playlists.map { _ in () },
                   library.$wallpapers.map { _ in () }, displays.displaysChanged.map { _ in () })
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { [weak self] in
                guard let self else { return }
                automation.prepareUpcoming(library: library, engine: engine, displayManager: displays)
            }
            .store(in: &subscriptions)
        // After the list is stored (not `$displays`, which fires before): the engine reads it.
        displays.displaysChanged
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
            // Both ways (0.65.6): after a refund the macOS desktop picture gets its watermark back.
            .sink { [weak self] removed in
                guard let self else { return }
                // @Published sends the new value before the property changes, so the store still
                // reads false here: pass the value on (0.64.16; supporters' lock screen had the watermark).
                engine.refreshSystemDesktopPictures(library: library, displayManager: displays,
                                                    watermarkRemoved: removed)
                matchCopies()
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
