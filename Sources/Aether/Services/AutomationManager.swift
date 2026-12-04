import Foundation
import SwiftUI
import Combine

@MainActor
final class AutomationManager: ObservableObject {
    @Published private(set) var playlists: [WallpaperPlaylist] = []
    @Published private(set) var schedules: [WallpaperSchedule] = []
    @Published private(set) var activePlaylistID: UUID?
    @Published private(set) var nextRotationDate: Date?
    @Published private(set) var dayNight = DayNightProfile()
    @Published private(set) var dayNightStatus = "Disabled"
    private var nextDayNightRotation: Date?
    private var lastDayNightPhase: String?
    private var scheduler: Timer?
    private var shuffleMemory: [UUID: ShuffleMemory] = [:]
    /// Displays where automatic changes are paused because the person chose a wallpaper there.
    @Published private(set) var pausedDisplayIDs: Set<String> = []
    /// The latest "paused" notice for the main window; cleared when dismissed or resumed.
    @Published var pauseNotice: PauseNotice?
    private var userChoiceSubscription: AnyCancellable?
    private weak var displayManagerRef: DisplayManager?

    struct PauseNotice: Identifiable, Equatable {
        let id = UUID()
        let message: String
        let displayIDs: [String]
    }

    func start(library: WallpaperLibrary, engine: WallpaperEngine, displayManager: DisplayManager) {
        guard scheduler == nil else { return }
        displayManagerRef = displayManager
        userChoiceSubscription = engine.userChoices
            .sink { [weak self] ids in
                Task { @MainActor in self?.personChose(on: ids) }
            }
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self, weak library, weak engine, weak displayManager] _ in
            Task { @MainActor in
                guard let self, let library, let engine, let displayManager else { return }
                self.tick(library: library, engine: engine, displayManager: displayManager)
            }
        }
        scheduler = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    deinit { scheduler?.invalidate() }

    func setDayNight(_ profile: DayNightProfile) {
        dayNight = profile
        lastDayNightPhase = nil
        save()
    }

    private let stateURL: URL
    private var playlistIndexes: [UUID: Int] = [:]

    init(storageDirectory: URL? = nil) {
        let support = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        let folder = storageDirectory ?? support.appendingPathComponent("Aether", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        stateURL = folder.appendingPathComponent("Automation.json")
        load()
    }

    func createPlaylist(name: String, wallpaperIDs: [UUID], intervalMinutes: Int, shuffles: Bool, usesFavorites: Bool = false, displayID: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, usesFavorites || !wallpaperIDs.isEmpty else { return }
        playlists.append(.init(
            name: clean,
            wallpaperIDs: wallpaperIDs,
            intervalMinutes: RotationInterval.clampedMinutes(intervalMinutes),
            shuffles: shuffles, usesFavorites: usesFavorites, displayID: displayID
        ))
        save()
    }

    func updatePlaylist(_ playlist: WallpaperPlaylist) {
        guard let index = playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        var updated = playlist
        updated.intervalMinutes = RotationInterval.clampedMinutes(updated.intervalMinutes)
        let intervalChanged = playlists[index].intervalMinutes != updated.intervalMinutes
        playlists[index] = updated
        if intervalChanged { scheduleNextRotation(for: updated) }
        save()
    }

    func deletePlaylist(_ playlist: WallpaperPlaylist) {
        if dayNight.dayPlaylistID == playlist.id { dayNight.dayPlaylistID = nil }
        if dayNight.nightPlaylistID == playlist.id { dayNight.nightPlaylistID = nil }
        lastDayNightPhase = nil
        playlists.removeAll { $0.id == playlist.id }
        schedules.removeAll { $0.playlistID == playlist.id }
        if activePlaylistID == playlist.id {
            activePlaylistID = nil
            nextRotationDate = nil
        }
        save()
    }

    func activate(_ playlist: WallpaperPlaylist) {
        // Starting a playlist by hand (or a Focus filter starting one) resumes its display.
        pausedDisplayIDs.subtract(automationDisplayIDs(playlist: playlist))
        pauseNotice = nil
        lastDayNightPhase = nil
        activePlaylistID = playlist.id
        playlistIndexes[playlist.id] = 0
        nextRotationDate = Date()
        save()
    }

    func stop() {
        if let playlist = activePlaylistID.flatMap({ id in playlists.first { $0.id == id } }) {
            pausedDisplayIDs.subtract(automationDisplayIDs(playlist: playlist))
        }
        pauseNotice = nil
        activePlaylistID = nil
        nextRotationDate = nil
        save()
    }

    func addSchedule(name: String, playlistID: UUID, date: Date) {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        schedules.append(.init(
            name: name.isEmpty ? "Wallpaper schedule" : name,
            playlistID: playlistID,
            hour: components.hour ?? 9,
            minute: components.minute ?? 0
        ))
        save()
    }

    func toggleSchedule(_ schedule: WallpaperSchedule) {
        guard let index = schedules.firstIndex(where: { $0.id == schedule.id }) else { return }
        schedules[index].isEnabled.toggle()
        save()
    }

    func deleteSchedule(_ schedule: WallpaperSchedule) {
        schedules.removeAll { $0.id == schedule.id }
        save()
    }

    // MARK: Your choice wins

    /// The displays an automatic change would touch right now: the active playlist's display,
    /// or Time of Day's display when no playlist is running.
    func automationDisplayIDs(playlist: WallpaperPlaylist? = nil) -> Set<String> {
        let firstDisplay = displayManagerRef?.displays.first?.id
        if let playlist = playlist ?? activePlaylistID.flatMap({ id in playlists.first { $0.id == id } }) {
            return Set([playlist.displayID ?? firstDisplay].compactMap { $0 })
        }
        if dayNight.isEnabled, let id = dayNight.displayID { return [id] }
        return []
    }

    /// The person applied a wallpaper themselves: pause automatic changes on those displays.
    func personChose(on displayIDs: [String]) {
        let affected = automationDisplayIDs().intersection(displayIDs)
        guard !affected.isEmpty else { return }
        pausedDisplayIDs.formUnion(affected)
        let names = affected.compactMap { id in displayManagerRef?.profile(for: id)?.name }.sorted()
        let where_ = names.isEmpty ? String(localized: "this display") : names.joined(separator: ", ")
        if let playlist = activePlaylistID.flatMap({ id in playlists.first { $0.id == id } }) {
            pauseNotice = PauseNotice(message: String(localized: "Playlist “\(playlist.name)” paused on \(where_)"),
                                      displayIDs: Array(affected))
        } else {
            pauseNotice = PauseNotice(message: String(localized: "Time of Day paused on \(where_)"),
                                      displayIDs: Array(affected))
        }
        save()
    }

    func isPaused(displayID: String?) -> Bool {
        guard let displayID else { return false }
        return pausedDisplayIDs.contains(displayID)
    }

    /// True when the running playlist or Time of Day is paused on its display.
    var isAutomationPaused: Bool { !automationDisplayIDs().isDisjoint(with: pausedDisplayIDs) }

    /// Resume automatic changes; with no displays given, resumes everywhere.
    func resume(displayIDs: [String]? = nil) {
        if let displayIDs { pausedDisplayIDs.subtract(displayIDs) } else { pausedDisplayIDs.removeAll() }
        pauseNotice = nil
        lastDayNightPhase = nil          // Time of Day shows the right wallpaper again at once
        nextRotationDate = Date()        // a playlist continues with its next wallpaper
        save()
    }

    func tick(
        library: WallpaperLibrary,
        engine: WallpaperEngine,
        displayManager: DisplayManager,
        now: Date = Date()
    ) {
        displayManagerRef = displayManager
        migrateDisplayIDs(displayManager)
        evaluateSchedules(at: now)
        if activePlaylistID == nil {
            if let id = dayNight.displayID, pausedDisplayIDs.contains(id) {
                dayNightStatus = "Paused because you chose a wallpaper"
                return
            }
            evaluateDayNight(now: now, library: library, engine: engine, displays: displayManager)
        } else if dayNight.isEnabled {
            lastDayNightPhase = nil
            dayNightStatus = "Paused while a playlist is active"
        }
        let rotationIsDue = nextRotationDate.map { now >= $0 } ?? true
        guard let activePlaylistID,
              let playlist = playlists.first(where: { $0.id == activePlaylistID }),
              rotationIsDue else { return }
        guard automationDisplayIDs(playlist: playlist).isDisjoint(with: pausedDisplayIDs) else { return }
        applyNext(in: playlist, library: library, engine: engine, displayManager: displayManager)
    }

    enum SkipDirection { case next, previous }

    /// Next/previous for the menu bar, shortcuts and Apple Shortcuts. Next advances the active
    /// playlist; without one it cycles favorites, then all downloaded wallpapers. Previous walks
    /// back through the display's wallpaper history.
    @discardableResult
    func skip(_ direction: SkipDirection, library: WallpaperLibrary, engine: WallpaperEngine,
              displayManager: DisplayManager) -> Bool {
        let playlist = activePlaylistID.flatMap { id in playlists.first { $0.id == id } }
        let display = playlist?.displayID.flatMap(displayManager.profile(for:))
            ?? displayManager.displays.first { engine.assignments[$0.id] != nil }
            ?? displayManager.displays.first
        guard let display else { return false }
        switch direction {
        case .previous:
            guard let entry = engine.history.first(where: { $0.assignment.displayID == display.id }) else { return false }
            engine.restore(entry, library: library, displayManager: displayManager, recordHistory: false)
            return true
        case .next:
            if let playlist {
                applyNext(in: playlist, library: library, engine: engine, displayManager: displayManager)
                return true
            }
            let playable = library.wallpapers.filter { $0.playableURL != nil }
            let favorites = playable.filter(\.isFavorite)
            let pool = favorites.count > 1 ? favorites : playable
            guard let next = WallpaperCycle.next(after: engine.assignments[display.id]?.wallpaperID, in: pool.map(\.id)),
                  let wallpaper = library.wallpaper(id: next) else { return false }
            return engine.apply(wallpaper, to: display,
                                scalingMode: engine.assignments[display.id]?.scalingMode ?? .fill,
                                displayManager: displayManager)
        }
    }

    private func migrateDisplayIDs(_ displays: DisplayManager) {
        var changed = false
        if let id = dayNight.displayID, let display = displays.profile(for: id), id != display.id {
            dayNight.displayID = display.id; changed = true
        }
        for index in playlists.indices {
            if let id = playlists[index].displayID, let display = displays.profile(for: id), id != display.id {
                playlists[index].displayID = display.id; changed = true
            }
        }
        if changed { save() }
    }

    private func evaluateDayNight(now: Date, library: WallpaperLibrary, engine: WallpaperEngine, displays: DisplayManager) {
        guard dayNight.isEnabled else { dayNightStatus = "Disabled"; return }
        guard dayNight.isValid, let id = dayNight.displayID else {
            dayNightStatus = "Choose two wallpapers, different start times and a display"; return
        }
        guard let display = displays.displays.first(where: { $0.id == id }) else {
            lastDayNightPhase = nil; dayNightStatus = "Waiting for the selected display"; return
        }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let phase = dayNight.phase(at: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        let playlistID = dayNight.playlistID(for: phase)
        let wallpaperID = dayNight.wallpaperID(for: phase)
        let key = "\(id)-\(phase.rawValue)-\(playlistID?.uuidString ?? wallpaperID?.uuidString ?? "none")"
        let phaseChanged = lastDayNightPhase != key
        if let playlistID {
            guard let playlist = playlists.first(where: { $0.id == playlistID }) else {
                dayNightStatus = "Selected playlist unavailable"; return
            }
            guard phaseChanged || now >= (nextDayNightRotation ?? .distantPast) else { return }
            let candidates = playlist.availableWallpapers(in: library.wallpapers)
            guard let wallpaper = nextWallpaper(in: playlist, available: candidates,
                                                excluding: engine.assignments[id]?.wallpaperID) else {
                dayNightStatus = "Download a wallpaper in the selected playlist first"; return
            }
            if engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays) {
                lastDayNightPhase = key
                nextDayNightRotation = now.addingTimeInterval(RotationInterval.seconds(playlist.intervalMinutes))
            }
        } else {
            guard let wallpaperID, let wallpaper = library.wallpaper(id: wallpaperID), wallpaper.playableURL != nil else {
                dayNightStatus = "Selected wallpaper unavailable — download it first"; return
            }
            if phaseChanged, engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays) {
                lastDayNightPhase = key
            }
        }
        switch phase {
        case .dawn: dayNightStatus = "Dawn wallpaper · local time"
        case .day: dayNightStatus = "Day wallpaper · local time"
        case .dusk: dayNightStatus = "Dusk wallpaper · local time"
        case .night: dayNightStatus = "Night wallpaper · local time"
        }
    }

    private func evaluateSchedules(at date: Date) {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = components.weekday,
              let hour = components.hour,
              let minute = components.minute else { return }
        let dayKey = DateFormatter.aetherDayKey.string(from: date)
        for index in schedules.indices {
            guard schedules[index].isEnabled,
                  schedules[index].weekdays.contains(weekday),
                  schedules[index].hour == hour,
                  schedules[index].minute == minute,
                  schedules[index].lastTriggeredDay != dayKey else { continue }
            activePlaylistID = schedules[index].playlistID
            lastDayNightPhase = nil
            nextRotationDate = date
            schedules[index].lastTriggeredDay = dayKey
            save()
        }
    }

    private func applyNext(
        in playlist: WallpaperPlaylist,
        library: WallpaperLibrary,
        engine: WallpaperEngine,
        displayManager: DisplayManager
    ) {
        let available = playlist.availableWallpapers(in: library.wallpapers)
        let target: DisplayProfile?
        if let id = playlist.displayID { target = displayManager.profile(for: id) }
        else { target = displayManager.displays.first }
        guard let display = target,
              let wallpaper = nextWallpaper(in: playlist, available: available,
                                             excluding: engine.assignments[display.id]?.wallpaperID) else {
            nextRotationDate = Date().addingTimeInterval(60)
            return
        }
        engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displayManager)
        nextRotationDate = Date().addingTimeInterval(RotationInterval.seconds(playlist.intervalMinutes))
        save()
    }

    private func nextWallpaper(in playlist: WallpaperPlaylist, available: [Wallpaper], excluding currentID: UUID?) -> Wallpaper? {
        guard !available.isEmpty else { return nil }
        if playlist.shuffles {
            // Skips the last ten picks (or half a small playlist) so the same ones don't repeat.
            return shuffleMemory[playlist.id, default: ShuffleMemory()].pick(from: available, current: currentID)
        }
        let index = playlistIndexes[playlist.id, default: 0] % available.count
        playlistIndexes[playlist.id] = index + 1
        return available[index]
    }

    /// Replaces playlists from a backup or iCloud. Displays this Mac doesn't have are cleared,
    /// so the playlist uses the main display instead of waiting forever.
    func replacePlaylists(_ incoming: [WallpaperPlaylist], knownDisplayIDs: Set<String>) {
        playlists = incoming.prefix(200).map { item in
            var item = item
            item.intervalMinutes = RotationInterval.clampedMinutes(item.intervalMinutes)
            if let id = item.displayID, !knownDisplayIDs.contains(id) { item.displayID = nil }
            return item
        }
        if let active = activePlaylistID, !playlists.contains(where: { $0.id == active }) {
            activePlaylistID = nil; nextRotationDate = nil
        }
        schedules.removeAll { schedule in !playlists.contains { $0.id == schedule.playlistID } }
        save()
    }

    /// Restores everything from a backup's automation file.
    func restore(from data: Data, knownDisplayIDs: Set<String>) -> Bool {
        guard let state = try? JSONDecoder().decode(AutomationState.self, from: data) else { return false }
        replacePlaylists(state.playlists, knownDisplayIDs: knownDisplayIDs)
        schedules = state.schedules.filter { schedule in playlists.contains { $0.id == schedule.playlistID } }
        var profile = state.dayNight ?? DayNightProfile()
        if let id = profile.displayID, !knownDisplayIDs.contains(id) { profile.displayID = nil; profile.isEnabled = false }
        dayNight = profile
        lastDayNightPhase = nil
        save()
        return true
    }

    /// The saved automation file, for backups.
    func exportedState() -> Data? {
        let state = AutomationState(dayNight: dayNight, playlists: playlists, schedules: schedules,
                                    activePlaylistID: activePlaylistID, nextRotationDate: nextRotationDate)
        return try? JSONEncoder().encode(state)
    }

    private func scheduleNextRotation(for playlist: WallpaperPlaylist) {
        guard activePlaylistID == playlist.id else { return }
        nextRotationDate = Date().addingTimeInterval(RotationInterval.seconds(playlist.intervalMinutes))
    }

    private func load() {
        guard let data = try? Data(contentsOf: stateURL),
              let state = try? JSONDecoder().decode(AutomationState.self, from: data) else { return }
        playlists = state.playlists.map { item in
            var item = item; item.intervalMinutes = RotationInterval.clampedMinutes(item.intervalMinutes); return item
        }
        schedules = state.schedules
        activePlaylistID = state.activePlaylistID
        dayNight = state.dayNight ?? DayNightProfile()
        nextRotationDate = state.nextRotationDate
        pausedDisplayIDs = Set(state.pausedDisplayIDs ?? [])
    }

    private func save() {
        let state = AutomationState(
            dayNight: dayNight,
            playlists: playlists,
            schedules: schedules,
            activePlaylistID: activePlaylistID,
            nextRotationDate: nextRotationDate,
            pausedDisplayIDs: pausedDisplayIDs.isEmpty ? nil : pausedDisplayIDs.sorted()
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }
}

private extension DateFormatter {
    static let aetherDayKey: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = .current
        formatter.locale = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}



enum WallpaperCycle {
    /// The item after `current`, wrapping around; the first item when `current` is absent.
    static func next(after current: UUID?, in ids: [UUID]) -> UUID? {
        guard !ids.isEmpty else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else { return ids.first }
        return ids[(index + 1) % ids.count]
    }
}
