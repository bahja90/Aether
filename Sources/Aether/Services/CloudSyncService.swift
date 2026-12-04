import Combine
import Foundation

/// Optional iCloud sync (off by default) of favourites, playlists, effect settings and clock
/// presets, through iCloud key-value storage. No Aether account; nothing else leaves the Mac.
/// The last change wins for each item; favourites merge the first time sync is turned on.
@MainActor
final class CloudSyncService: ObservableObject {
    static let shared = CloudSyncService()
    static let enabledKey = "Aether.iCloudSync"

    @Published var isEnabled = UserDefaults.standard.bool(forKey: CloudSyncService.enabledKey) {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { start(firstTime: true) } else { stop() }
        }
    }
    @Published private(set) var status = String(localized: "Off")
    @Published private(set) var lastSync: Date?

    private let store = NSUbiquitousKeyValueStore.default
    private weak var library: WallpaperLibrary?
    private weak var automation: AutomationManager?
    private weak var engine: WallpaperEngine?
    private weak var displays: DisplayManager?
    private var observers: [AnyCancellable] = []
    private var remoteObserver: NSObjectProtocol?
    private var applyingRemote = false
    private var lastPushed: [String: Data] = [:]

    func connect(library: WallpaperLibrary, automation: AutomationManager, engine: WallpaperEngine, displays: DisplayManager) {
        self.library = library; self.automation = automation; self.engine = engine; self.displays = displays
        if isEnabled { start(firstTime: false) }
    }

    private func start(firstTime: Bool) {
        guard library != nil, remoteObserver == nil else { return }
        guard store.synchronize() else {
            status = String(localized: "iCloud isn’t available. Check that you are signed in to iCloud in System Settings.")
            return
        }
        remoteObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.pull(merge: false) } }
        pull(merge: firstTime)
        push()
        guard let library, let automation, let engine else { return }
        observers = [
            library.$wallpapers.dropFirst().debounce(for: .seconds(3), scheduler: RunLoop.main).sink { [weak self] _ in self?.push() },
            automation.$playlists.dropFirst().debounce(for: .seconds(3), scheduler: RunLoop.main).sink { [weak self] _ in self?.push() },
            engine.$livingScene.dropFirst().debounce(for: .seconds(3), scheduler: RunLoop.main).sink { [weak self] _ in self?.push() }
        ]
        status = String(localized: "On")
    }

    private func stop() {
        observers.removeAll()
        if let remoteObserver { NotificationCenter.default.removeObserver(remoteObserver) }
        remoteObserver = nil
        status = String(localized: "Off")
    }

    /// Writes what changed since the last push.
    func push() {
        guard isEnabled, !applyingRemote, let library, let automation, let engine else { return }
        var effects = engine.livingScene
        effects.clockPlacementByDisplay = [:] // display positions belong to this Mac
        let values: [String: Data?] = [
            "favorites": try? JSONEncoder().encode(library.favoriteIDs.map(\.uuidString).sorted()),
            "playlists": try? JSONEncoder().encode(automation.playlists),
            "effects": try? JSONEncoder().encode(effects),
            "clockPresets": try? JSONEncoder().encode(ClockPreset.saved()),
            "artistClockOff": try? JSONEncoder().encode(ArtistClockStore.load().map(\.uuidString).sorted())
        ]
        var changed = false
        for (key, value) in values {
            guard let value, value.count < 200_000, lastPushed[key] != value else { continue }
            store.set(value, forKey: key)
            lastPushed[key] = value
            changed = true
        }
        if changed {
            _ = store.synchronize()
            lastSync = Date()
        }
    }

    /// Applies what another Mac stored. `merge` keeps local favourites too (first sync).
    private func pull(merge: Bool) {
        guard isEnabled, let library, let automation, let engine, let displays else { return }
        applyingRemote = true
        defer { applyingRemote = false }
        if let data = store.data(forKey: "favorites"), let ids = try? JSONDecoder().decode([String].self, from: data) {
            var remote = Set(ids.compactMap(UUID.init(uuidString:)))
            if merge { remote.formUnion(library.favoriteIDs) }
            library.setFavorites(remote)
            lastPushed["favorites"] = data
        }
        if let data = store.data(forKey: "playlists"), let remote = try? JSONDecoder().decode([WallpaperPlaylist].self, from: data) {
            var playlists = remote
            if merge {
                // Keep local playlists the cloud doesn't have yet.
                playlists += automation.playlists.filter { local in !remote.contains { $0.id == local.id } }
            }
            automation.replacePlaylists(playlists, knownDisplayIDs: Set(displays.displays.map(\.id)))
            lastPushed["playlists"] = data
        }
        if !merge, let data = store.data(forKey: "effects"), var remote = try? JSONDecoder().decode(LivingSceneSettings.self, from: data) {
            remote.clockPlacementByDisplay = engine.livingScene.clockPlacementByDisplay
            engine.setLivingScene(remote, library: library, displayManager: displays)
            lastPushed["effects"] = data
        }
        if let data = store.data(forKey: "clockPresets"), let presets = try? JSONDecoder().decode([ClockPreset].self, from: data) {
            ClockPreset.save(presets)
            lastPushed["clockPresets"] = data
        }
        if !merge, let data = store.data(forKey: "artistClockOff"), let ids = try? JSONDecoder().decode([String].self, from: data) {
            UserDefaults.standard.set(ids, forKey: ArtistClockStore.storageKey)
            lastPushed["artistClockOff"] = data
        }
        lastSync = Date()
    }
}
