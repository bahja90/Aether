import Foundation
import SwiftUI

@MainActor
final class AutomationManager: ObservableObject {
    @Published private(set) var playlists: [WallpaperPlaylist] = []
    @Published private(set) var schedules: [WallpaperSchedule] = []
    @Published private(set) var activePlaylistID: UUID?
    @Published private(set) var nextRotationDate: Date?
    @Published private(set) var dayNight = DayNightProfile()
    @Published private(set) var dayNightStatus = "Disabled"
    private var lastDayNightPhase: String?
    private var scheduler: Timer?

    func start(library: WallpaperLibrary, engine: WallpaperEngine, displayManager: DisplayManager) {
        guard scheduler == nil else { return }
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

    init() {
        let support = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        let folder = support.appendingPathComponent("Aether", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        stateURL = folder.appendingPathComponent("Automation.json")
        load()
    }

    func createPlaylist(name: String, wallpaperIDs: [UUID], intervalMinutes: Int, shuffles: Bool) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !wallpaperIDs.isEmpty else { return }
        playlists.append(.init(
            name: clean,
            wallpaperIDs: wallpaperIDs,
            intervalMinutes: max(1, intervalMinutes),
            shuffles: shuffles
        ))
        save()
    }

    func updatePlaylist(_ playlist: WallpaperPlaylist) {
        guard let index = playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        playlists[index] = playlist
        scheduleNextRotation(for: playlist)
        save()
    }

    func deletePlaylist(_ playlist: WallpaperPlaylist) {
        playlists.removeAll { $0.id == playlist.id }
        schedules.removeAll { $0.playlistID == playlist.id }
        if activePlaylistID == playlist.id {
            activePlaylistID = nil
            nextRotationDate = nil
        }
        save()
    }

    func activate(_ playlist: WallpaperPlaylist) {
        lastDayNightPhase = nil
        activePlaylistID = playlist.id
        playlistIndexes[playlist.id] = 0
        nextRotationDate = Date()
        save()
    }

    func stop() {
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

    func tick(
        library: WallpaperLibrary,
        engine: WallpaperEngine,
        displayManager: DisplayManager,
        now: Date = Date()
    ) {
        evaluateSchedules(at: now)
        if activePlaylistID == nil {
            evaluateDayNight(now: now, library: library, engine: engine, displays: displayManager)
        } else if dayNight.isEnabled {
            lastDayNightPhase = nil
            dayNightStatus = "Paused while a playlist is active"
        }
        let rotationIsDue = nextRotationDate.map { now >= $0 } ?? true
        guard let activePlaylistID,
              let playlist = playlists.first(where: { $0.id == activePlaylistID }),
              rotationIsDue else { return }
        applyNext(in: playlist, library: library, engine: engine, displayManager: displayManager)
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
        let day = dayNight.isDay(at: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        guard let wallpaperID = day ? dayNight.dayWallpaperID : dayNight.nightWallpaperID,
              let wallpaper = library.wallpaper(id: wallpaperID), wallpaper.playableURL != nil else {
            dayNightStatus = "Selected wallpaper unavailable"; return
        }
        let key = "\(id)-\(day)-\(wallpaperID)"
        if lastDayNightPhase != key {
            engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays)
            if engine.assignments[id]?.wallpaperID == wallpaperID, engine.isRendering(on: id) {
                lastDayNightPhase = key
            }
        }
        dayNightStatus = day ? "Day profile · local time" : "Night profile · local time"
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
        let available = playlist.wallpaperIDs.compactMap { library.wallpaper(id: $0) }.filter { $0.playableURL != nil }
        guard !available.isEmpty, let display = displayManager.displays.first else {
            nextRotationDate = Date().addingTimeInterval(60)
            return
        }
        let wallpaper: Wallpaper
        if playlist.shuffles {
            wallpaper = available.randomElement() ?? available[0]
        } else {
            let index = playlistIndexes[playlist.id, default: 0] % available.count
            wallpaper = available[index]
            playlistIndexes[playlist.id] = index + 1
        }
        engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displayManager)
        nextRotationDate = Date().addingTimeInterval(TimeInterval(max(1, playlist.intervalMinutes) * 60))
        save()
    }

    private func scheduleNextRotation(for playlist: WallpaperPlaylist) {
        guard activePlaylistID == playlist.id else { return }
        nextRotationDate = Date().addingTimeInterval(TimeInterval(max(1, playlist.intervalMinutes) * 60))
    }

    private func load() {
        guard let data = try? Data(contentsOf: stateURL),
              let state = try? JSONDecoder().decode(AutomationState.self, from: data) else { return }
        playlists = state.playlists
        schedules = state.schedules
        activePlaylistID = state.activePlaylistID
        dayNight = state.dayNight ?? DayNightProfile()
        nextRotationDate = state.nextRotationDate
    }

    private func save() {
        let state = AutomationState(
            dayNight: dayNight,
            playlists: playlists,
            schedules: schedules,
            activePlaylistID: activePlaylistID,
            nextRotationDate: nextRotationDate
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
