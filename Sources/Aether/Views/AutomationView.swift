import SwiftUI

struct AutomationView: View {
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var showingPlaylistEditor = false
    @State private var showingScheduleEditor = false
    @State private var showingDayNightEditor = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Automation").font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("Rotate your wallpapers with playlists and schedules.")
                        .foregroundStyle(.secondary)
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(automation.dayNightStatus).foregroundStyle(.secondary)
                        Text("Different wallpapers for dawn, day, dusk and night, at the times you choose. Active playlists take priority; manual wallpaper changes remain until the next change.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Set Up Time of Day…") { showingDayNightEditor = true }
                        Text("Want a wallpaper for each Focus? Open System Settings → Focus, choose a Focus, then Add Filter → Aether Engine.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: { Label("Time of Day", systemImage: "sun.and.horizon") }

                GroupBox {
                    if automation.playlists.isEmpty {
                        ContentUnavailableView(
                            "No Playlists",
                            systemImage: "rectangle.stack.badge.plus",
                            description: Text("Create a playlist from downloaded wallpapers or your favorites.")
                        )
                        .frame(maxWidth: .infinity, minHeight: 150)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(automation.playlists) { playlist in
                                PlaylistRow(playlist: playlist)
                                if playlist.id != automation.playlists.last?.id { Divider() }
                            }
                        }
                    }
                } label: {
                    HStack {
                        Label("Playlists", systemImage: "rectangle.stack")
                        Spacer()
                        Button { showingPlaylistEditor = true } label: {
                            Label("New Playlist", systemImage: "plus")
                        }
                    }
                }

                GroupBox {
                    if automation.schedules.isEmpty {
                        ContentUnavailableView(
                            "No Schedules",
                            systemImage: "calendar.badge.clock",
                            description: Text("Start a playlist automatically at a chosen time.")
                        )
                        .frame(maxWidth: .infinity, minHeight: 130)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(automation.schedules) { schedule in
                                ScheduleRow(schedule: schedule)
                                if schedule.id != automation.schedules.last?.id { Divider() }
                            }
                        }
                    }
                } label: {
                    HStack {
                        Label("Schedules", systemImage: "calendar.badge.clock")
                        Spacer()
                        Button { showingScheduleEditor = true } label: {
                            Label("New Schedule", systemImage: "plus")
                        }
                        .disabled(automation.playlists.isEmpty)
                    }
                }
            }
            .padding(30)
        }
        .sheet(isPresented: $showingPlaylistEditor) { PlaylistEditorView() }
        .sheet(isPresented: $showingScheduleEditor) { ScheduleEditorView() }
        .sheet(isPresented: $showingDayNightEditor) { DayNightEditor(profile: automation.dayNight) }
    }
}

private struct DayNightEditor: View {
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var engine: WallpaperEngine
    @Environment(\.dismiss) private var dismiss
    @State var profile: DayNightProfile
    @State private var showsTwilight = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Time of Day").font(.title2.bold())
            Toggle("Enable scheduled changes", isOn: $profile.isEnabled)
            Picker("Display", selection: $profile.displayID) {
                Text("Choose a display").tag(Optional<String>.none)
                ForEach(displays.displays) { display in Text(display.name).tag(Optional(display.id)) }
            }
            playlistPicker("Day collection", selection: $profile.dayPlaylistID)
            if profile.dayPlaylistID == nil { wallpaperPicker("Day wallpaper", selection: $profile.dayWallpaperID) }
            DatePicker("Day starts", selection: timeBinding(day: true), displayedComponents: .hourAndMinute)
            playlistPicker("Night collection", selection: $profile.nightPlaylistID)
            if profile.nightPlaylistID == nil { wallpaperPicker("Night wallpaper", selection: $profile.nightWallpaperID) }
            DatePicker("Night starts", selection: timeBinding(day: false), displayedComponents: .hourAndMinute)
            DisclosureGroup("Dawn and dusk (optional)", isExpanded: $showsTwilight) {
                VStack(alignment: .leading, spacing: 12) {
                    wallpaperPicker("Dawn wallpaper", selection: $profile.dawnWallpaperID)
                    DatePicker("Dawn starts", selection: twilightBinding(dawn: true), displayedComponents: .hourAndMinute)
                        .disabled(profile.dawnWallpaperID == nil)
                    wallpaperPicker("Dusk wallpaper", selection: $profile.duskWallpaperID)
                    DatePicker("Dusk starts", selection: twilightBinding(dawn: false), displayedComponents: .hourAndMinute)
                        .disabled(profile.duskWallpaperID == nil)
                    Text("Dawn lasts until day starts, and dusk until night starts.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 6)
            }
            Text("Uses this Mac’s local clock, including timezone changes. Evaluated within 30 seconds while Aether is running; a sleeping Mac catches up after waking.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Save") {
                    if profile.dawnWallpaperID != nil, profile.dawnMinute == nil { profile.dawnMinute = 6 * 60 }
                    if profile.duskWallpaperID != nil, profile.duskMinute == nil { profile.duskMinute = 18 * 60 }
                    automation.setDayNight(profile)
                    automation.tick(library: library, engine: engine, displayManager: displays)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(profile.isEnabled && !profile.isValid)
            }
        }
        .padding(24).frame(width: 500)
        .onAppear { showsTwilight = profile.dawnWallpaperID != nil || profile.duskWallpaperID != nil }
    }

    private func playlistPicker(_ label: String, selection: Binding<UUID?>) -> some View {
        Picker(label, selection: selection) {
            Text("Single wallpaper").tag(Optional<UUID>.none)
            ForEach(automation.playlists) { playlist in Text(playlist.name).tag(Optional(playlist.id)) }
        }
    }

    private func wallpaperPicker(_ label: String, selection: Binding<UUID?>) -> some View {
        Picker(label, selection: selection) {
            Text("Choose a wallpaper").tag(Optional<UUID>.none)
            ForEach(library.wallpapers.filter { $0.playableURL != nil }) { wallpaper in
                Text(wallpaper.title).tag(Optional(wallpaper.id))
            }
        }
    }

    private func twilightBinding(dawn: Bool) -> Binding<Date> {
        Binding(get: {
            let minute = (dawn ? profile.dawnMinute : profile.duskMinute) ?? (dawn ? 6 * 60 : 18 * 60)
            return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            if dawn { profile.dawnMinute = minute } else { profile.duskMinute = minute }
        })
    }

    private func timeBinding(day: Bool) -> Binding<Date> {
        Binding(get: {
            let minute = day ? profile.dayMinute : profile.nightMinute
            return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            if day { profile.dayMinute = minute } else { profile.nightMinute = minute }
        })
    }
}

struct PlaylistIntervalEditor: View {
    @Binding var minutes: Int
    @Binding var isValid: Bool
    @State private var amount = ""
    @State private var unit = RotationIntervalUnit.minutes
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Change every").fixedSize()
                TextField("Number", text: $amount)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 64)
                    .accessibilityLabel("Wallpaper rotation interval")
                Picker("Interval unit", selection: $unit) {
                    ForEach(RotationIntervalUnit.allCases) { unit in Text(unit.rawValue).tag(unit) }
                }
                .labelsHidden()
                .frame(width: 100)
            }
            if !isValid {
                Text("Enter a whole number: 1 minute to 365 days. Previous interval kept.")
                    .font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .help("Whole numbers only. Up to 365 days; changing the unit uses the number shown.")
        .onAppear { synchronize(); loaded = true }
        .onChange(of: amount) { _, _ in applyDraft() }
        .onChange(of: unit) { _, _ in applyDraft() }
        .onChange(of: minutes) { _, value in
            if loaded && unit.minutes(from: amount) != value { synchronize() }
        }
    }

    private func synchronize() {
        unit = RotationIntervalUnit.preferred(for: minutes)
        amount = String(minutes / unit.minuteMultiplier)
        isValid = unit.minutes(from: amount) != nil
    }
    private func applyDraft() {
        guard loaded else { return }
        guard let value = unit.minutes(from: amount) else { isValid = false; return }
        isValid = true
        if minutes != value { minutes = value }
    }
}

struct PlaylistRow: View {
    let playlist: WallpaperPlaylist
    @EnvironmentObject private var automation: AutomationManager
    @State private var intervalIsValid = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
            Image(systemName: automation.activePlaylistID == playlist.id ? "play.circle.fill" : "rectangle.stack")
                .font(.title2).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.name).font(.headline).lineLimit(1).truncationMode(.middle)
                    .help(playlist.name)
                Text(playlist.usesFavorites == true ? "Favorites · every \(RotationInterval.description(playlist.intervalMinutes))" : "\(playlist.wallpaperIDs.count) wallpapers · every \(RotationInterval.description(playlist.intervalMinutes))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    shuffleToggle
                    intervalControl
                    Spacer(minLength: 0)
                    playbackActions
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        shuffleToggle
                        Spacer(minLength: 12)
                        playbackActions
                    }
                    intervalControl
                }
            }
        }
        .padding(.vertical, 12)
    }

    private var shuffleToggle: some View {
        Toggle("Shuffle", isOn: Binding(
            get: { playlist.shuffles },
            set: { value in var copy = playlist; copy.shuffles = value; automation.updatePlaylist(copy) }
        )).toggleStyle(.checkbox)
    }

    private var intervalControl: some View {
        PlaylistIntervalEditor(minutes: Binding(
            get: { playlist.intervalMinutes },
            set: { value in var copy = playlist; copy.intervalMinutes = value; automation.updatePlaylist(copy) }
        ), isValid: $intervalIsValid)
    }

    private var playbackActions: some View {
        HStack(spacing: 14) {
            Button(automation.activePlaylistID == playlist.id ? "Stop" : "Start") {
                if automation.activePlaylistID == playlist.id { automation.stop() }
                else { automation.activate(playlist) }
            }
            .buttonStyle(.bordered)
            Menu {
                Button("Delete Playlist", role: .destructive) { automation.deletePlaylist(playlist) }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .accessibilityLabel("Playlist actions for \(playlist.name)")
        }
    }
}

private struct ScheduleRow: View {
    let schedule: WallpaperSchedule
    @EnvironmentObject private var automation: AutomationManager

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(schedule.name).font(.headline)
                Text(String(format: "%02d:%02d", schedule.hour, schedule.minute))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Enabled", isOn: Binding(
                get: { schedule.isEnabled },
                set: { _ in automation.toggleSchedule(schedule) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            Button(role: .destructive) { automation.deleteSchedule(schedule) } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete schedule \(schedule.name)")
        }
        .padding(.vertical, 12)
    }
}

struct PlaylistEditorView: View {
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selected = Set<UUID>()
    @State private var interval = 30
    @State private var intervalIsValid = true
    @State private var shuffles = true
    @State private var usesFavorites = false
    @State private var displayID: String?
    @EnvironmentObject private var displays: DisplayManager

    private var imported: [Wallpaper] { library.wallpapers.filter { $0.playableURL != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New Playlist").font(.title2.bold())
            TextField("Playlist name", text: $name)
            HStack {
                PlaylistIntervalEditor(minutes: $interval, isValid: $intervalIsValid)
                Spacer()
                Toggle("Shuffle", isOn: $shuffles)
            }
            Picker("Display", selection: $displayID) {
                Text("Main display").tag(Optional<String>.none)
                ForEach(displays.displays) { display in Text(display.name).tag(Optional(display.id)) }
            }
            Toggle("Rotate my favorites automatically", isOn: $usesFavorites)
            Text("Only downloaded wallpapers rotate. Favorite additions and removals update a favorites playlist automatically.")
                .font(.caption).foregroundStyle(.secondary)
            List(selection: $selected) {
                ForEach(imported) { wallpaper in
                    Label(wallpaper.title, systemImage: wallpaper.kind == .animated ? "play.rectangle" : "photo")
                        .tag(wallpaper.id)
                }
            }
            .disabled(usesFavorites)
            .frame(minHeight: 160)
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Create") {
                    automation.createPlaylist(
                        name: name,
                        wallpaperIDs: Array(selected),
                        intervalMinutes: interval,
                        shuffles: shuffles, usesFavorites: usesFavorites, displayID: displayID
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!intervalIsValid || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (!usesFavorites && selected.isEmpty))
            }
        }
        .padding(24)
        .frame(width: 520, height: 580)
    }
}

private struct ScheduleEditorView: View {
    @EnvironmentObject private var automation: AutomationManager
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var playlistID: UUID?
    @State private var time = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New Schedule").font(.title2.bold())
            TextField("Schedule name", text: $name)
            Picker("Playlist", selection: $playlistID) {
                Text("Choose a playlist").tag(Optional<UUID>.none)
                ForEach(automation.playlists) { playlist in
                    Text(playlist.name).tag(Optional(playlist.id))
                }
            }
            DatePicker("Start time", selection: $time, displayedComponents: .hourAndMinute)
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Create") {
                    guard let playlistID else { return }
                    automation.addSchedule(name: name, playlistID: playlistID, date: time)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(playlistID == nil)
            }
        }
        .padding(24)
        .frame(width: 420)
    }
}

