import Foundation

/// Backup and restore of favourites, effects per wallpaper, playlists, schedules, time-of-day
/// wallpapers and preferences, as one `.aetherbackup` file (an XML property list the user keeps).
/// Wallpaper files are not included: imports stay where they are, catalog art downloads again.
@MainActor
enum BackupService {
    static let fileExtension = "aetherbackup"
    static let format = 1

    /// Keys that only make sense on this Mac or in this session, or identify it.
    static let excludedKeys: Set<String> = [
        "Aether.CommunityID", "Aether.KnownDisplays.v1", "Aether.PauseUntil", "Aether.CatalogDownloadDates.v1",
        "Aether.WallpaperHistory.v1", "Aether.Review.Applies", "Aether.Review.FirstUse",
        "Aether.Review.PromptedVersion", "Aether.log",
        // 0.65.6: a file must not switch on sharing, sync or opening at login (the person does), and
        // which upgrade steps ran belongs to this Mac's data, not to the backup.
        "Aether.ShareUsage", CommunityStore.countDownloadsKey, "Aether.OwnRatings", CloudSyncService.enabledKey, LaunchAtLoginManager.wantedKey,
        UpdateCoordinator.lastRunVersionKey, UpdateCoordinator.lastRunBuildKey, UpdateCoordinator.migrationLevelKey,
        UpdateCoordinator.lastFailureKey, "Aether.PerformanceModeMigrated062", KeepTally.tallyKey, KeepTally.reportedKey,
        // 0.67: a file must not switch on listening to this Mac's sound, and what was showing
        // before an app rule belongs to this Mac.
        AudioReactiveMonitor.macSoundKey, AudioReactiveMonitor.sourceKey, WallpaperEngine.appRuleSnapshotKey
    ]
    /// A real backup is a few hundred kilobytes.
    static let maximumBytes = 32 * 1024 * 1024

    struct Summary: Equatable {
        var favorites = 0
        var playlists = 0
        var settings = 0
    }

    enum Failure: LocalizedError {
        case notABackup, newerFormat
        var errorDescription: String? {
            switch self {
            case .notABackup: String(localized: "This file is not an Aether backup.")
            case .newerFormat: String(localized: "This backup was made by a newer version of Aether. Update Aether to restore it.")
            }
        }
    }

    static func preferences(from defaults: UserDefaults = .standard) -> [String: Any] {
        defaults.dictionaryRepresentation().filter { key, value in
            key.hasPrefix("Aether.") && !excludedKeys.contains(key)
                && PropertyListSerialization.propertyList(value, isValidFor: .xml)
        }
    }

    static func makeBackup(library: WallpaperLibrary, automation: AutomationManager,
                           defaults: UserDefaults = .standard) throws -> Data {
        var root: [String: Any] = [
            "format": format,
            "created": Date(),
            "appVersion": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development",
            "preferences": preferences(from: defaults),
            "favorites": library.favoriteIDs.map(\.uuidString).sorted(),
            "sceneLayers": try JSONEncoder().encode(library.sceneLayersByID),
            "colorLooks": try JSONEncoder().encode(library.colorLooksByID)
        ]
        if let state = automation.exportedState() { root["automation"] = state }
        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }

    /// Reads a chosen file, unless it is far too large to be a backup.
    static func read(_ url: URL) throws -> Data {
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumBytes else {
            throw Failure.notABackup
        }
        return try Data(contentsOf: url)
    }

    /// The settings in a backup that this Mac takes over.
    static func restorable(_ preferences: [String: Any]) -> [String: Any] {
        preferences.filter { key, _ in key.hasPrefix("Aether.") && !excludedKeys.contains(key) }
    }

    /// Reads a backup without changing anything (for the confirmation message).
    static func summary(of data: Data) throws -> Summary {
        let root = try decode(data)
        var summary = Summary()
        summary.favorites = (root["favorites"] as? [String])?.count ?? 0
        summary.settings = (root["preferences"] as? [String: Any]).map { restorable($0).count } ?? 0
        if let state = root["automation"] as? Data,
           let decoded = try? JSONDecoder().decode(AutomationState.self, from: state) {
            summary.playlists = decoded.playlists.count
        }
        return summary
    }

    /// Restores a backup. Preferences other than effects are read again when Aether restarts.
    @discardableResult
    static func restore(_ data: Data, library: WallpaperLibrary, automation: AutomationManager,
                        engine: WallpaperEngine, displays: DisplayManager,
                        defaults: UserDefaults = .standard) throws -> Summary {
        let root = try decode(data)
        let result = try Self.summary(of: data)
        if let preferences = root["preferences"] as? [String: Any] {
            for (key, value) in restorable(preferences) { defaults.set(value, forKey: key) }
        }
        if let ids = root["favorites"] as? [String] {
            library.setFavorites(Set(ids.compactMap(UUID.init(uuidString:))))
        }
        if let layers = root["sceneLayers"] as? Data,
           let decoded = try? JSONDecoder().decode([String: [SceneLayer]].self, from: layers) {
            library.applySceneLayers(decoded)
        }
        if let looks = root["colorLooks"] as? Data,
           let decoded = try? JSONDecoder().decode([String: ColorLook].self, from: looks) {
            library.applyColorLooks(decoded)
        }
        if let state = root["automation"] as? Data {
            _ = automation.restore(from: state, knownDisplayIDs: Set(displays.displays.map(\.id)))
        }
        engine.setLivingScene(LivingSceneSettings.load(from: defaults), library: library, displayManager: displays)
        return result
    }

    private static func decode(_ data: Data) throws -> [String: Any] {
        guard data.count <= maximumBytes,
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let version = root["format"] as? Int else { throw Failure.notABackup }
        guard version <= format else { throw Failure.newerFormat }
        return root
    }
}
