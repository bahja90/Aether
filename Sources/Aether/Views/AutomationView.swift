import SwiftUI

struct AutomationView: View {
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var showingPlaylistEditor = false
    @State private var showingScheduleEditor = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Automation").font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("Rotate your wallpapers with playlists and schedules.")
                        .foregroundStyle(.secondary)
                }

                GroupBox {
                    if automation.playlists.isEmpty {
                        ContentUnavailableView(
                            "No Playlists",
                            systemImage: "rectangle.stack.badge.plus",
                            description: Text("Create a playlist from imported wallpapers.")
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
    }
}

private struct PlaylistRow: View {
    let playlist: WallpaperPlaylist
    @EnvironmentObject private var automation: AutomationManager

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: automation.activePlaylistID == playlist.id ? "play.circle.fill" : "rectangle.stack")
                .font(.title2).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.name).font(.headline)
                Text("\(playlist.wallpaperIDs.count) wallpapers · every \(playlist.intervalMinutes) min")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Shuffle", isOn: Binding(
                get: { playlist.shuffles },
                set: { value in var copy = playlist; copy.shuffles = value; automation.updatePlaylist(copy) }
            ))
            .toggleStyle(.checkbox)
            Stepper("\(playlist.intervalMinutes) min", value: Binding(
                get: { playlist.intervalMinutes },
                set: { value in var copy = playlist; copy.intervalMinutes = value; automation.updatePlaylist(copy) }
            ), in: 1...1440)
            .frame(width: 120)
            Button(automation.activePlaylistID == playlist.id ? "Stop" : "Start") {
                if automation.activePlaylistID == playlist.id {
                    automation.stop()
                } else {
                    automation.activate(playlist)
                }
            }
            .buttonStyle(.bordered)
            Menu {
                Button("Delete Playlist", role: .destructive) { automation.deletePlaylist(playlist) }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
        }
        .padding(.vertical, 12)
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
        }
        .padding(.vertical, 12)
    }
}

private struct PlaylistEditorView: View {
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selected = Set<UUID>()
    @State private var interval = 30
    @State private var shuffles = true

    private var imported: [Wallpaper] { library.wallpapers.filter { $0.playableURL != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New Playlist").font(.title2.bold())
            TextField("Playlist name", text: $name)
            HStack {
                Stepper("Change every \(interval) minutes", value: $interval, in: 1...1440)
                Spacer()
                Toggle("Shuffle", isOn: $shuffles)
            }
            List(selection: $selected) {
                ForEach(imported) { wallpaper in
                    Label(wallpaper.title, systemImage: wallpaper.kind == .animated ? "play.rectangle" : "photo")
                        .tag(wallpaper.id)
                }
            }
            .frame(minHeight: 240)
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Create") {
                    automation.createPlaylist(
                        name: name,
                        wallpaperIDs: Array(selected),
                        intervalMinutes: interval,
                        shuffles: shuffles
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selected.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 520, height: 480)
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
