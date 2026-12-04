import SwiftUI

struct AutomationView: View {
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var showingPlaylistEditor = false
    @State private var showingScheduleEditor = false
    @State private var showingDayNightEditor = false
    @State private var openPlaylist: WallpaperPlaylist?

    private let playlistColumns = [GridItem(.adaptive(minimum: 300), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                PageHeader("Playlists", subtitle: "Let your wallpapers change on their own: in playlists, by time of day or on a schedule.")

                // Time of day and schedules share one 24-hour timeline, so it is clear what plays when.
                AutomationSection(title: "Your Day", icon: "sun.and.horizon") {
                    Button(automation.dayNight.isEnabled ? "Edit Time of Day…" : "Set Up Time of Day…") { showingDayNightEditor = true }
                        .buttonStyle(RibbonButtonStyle(compact: true))
                } content: {
                    VStack(alignment: .leading, spacing: 14) {
                        DayTimeline(profile: automation.dayNight, schedules: automation.schedules.filter(\.isEnabled),
                                    playlists: automation.playlists, editable: nil)
                        HStack(spacing: 10) {
                            Text(LocalizedStringKey(automation.dayNightStatus)).font(.callout).foregroundStyle(.secondary)
                            if automation.activePlaylistID == nil, automation.isAutomationPaused {
                                Button("Resume") { automation.resume() }
                                    .buttonStyle(RibbonButtonStyle(compact: true))
                            }
                        }
                        Text("Want a wallpaper for each Focus? Open System Settings → Focus, choose a Focus, then Add Filter → Aether Engine.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassPanel(radius: 16)
                }

                AutomationSection(title: "Your Playlists", icon: "rectangle.stack") {
                    Button { showingPlaylistEditor = true } label: { Label("New Playlist", systemImage: "plus") }
                        .buttonStyle(RibbonButtonStyle(compact: true))
                } content: {
                    if automation.playlists.isEmpty {
                        EmptyAutomationCard(icon: "rectangle.stack.badge.plus", title: "No playlists yet",
                                            message: "Make a playlist from downloaded wallpapers or your favourites, and it rotates them for you.")
                    } else {
                        LazyVGrid(columns: playlistColumns, alignment: .leading, spacing: 16) {
                            ForEach(automation.playlists) { playlist in
                                PlaylistCard(playlist: playlist) { openPlaylist = playlist }
                            }
                        }
                        Text("Tip: drag a wallpaper from Discover or Library onto a playlist to add it.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                AutomationSection(title: "Schedules", icon: "calendar.badge.clock") {
                    Button { showingScheduleEditor = true } label: { Label("New Schedule", systemImage: "plus") }
                        .disabled(automation.playlists.isEmpty)
                } content: {
                    if automation.schedules.isEmpty {
                        EmptyAutomationCard(icon: "calendar.badge.clock", title: "No schedules",
                                            message: automation.playlists.isEmpty
                                                ? "Make a playlist first, then start it automatically at a chosen time."
                                                : "Start a playlist automatically at a chosen time. Schedules also appear on the timeline above.")
                    } else {
                        VStack(spacing: 0) {
                            ForEach(automation.schedules) { schedule in
                                ScheduleRow(schedule: schedule)
                                if schedule.id != automation.schedules.last?.id { Divider() }
                            }
                        }
                        .padding(.horizontal, 16)
                        .glassPanel(radius: 16)
                    }
                }
            }
            .padding(30)
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .navigationTitle("Playlists")
        .sheet(isPresented: $showingPlaylistEditor) { PlaylistEditorView() }
        .sheet(isPresented: $showingScheduleEditor) { ScheduleEditorView() }
        .sheet(isPresented: $showingDayNightEditor) { DayNightEditor(profile: automation.dayNight) }
        .sheet(item: $openPlaylist) { playlist in PlaylistDetailView(playlistID: playlist.id) }
    }
}

/// A titled block on the Automation page with its main action on the right.
private struct AutomationSection<Action: View, Content: View>: View {
    let title: LocalizedStringKey
    let icon: String
    @ViewBuilder var action: () -> Action
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(title, systemImage: icon).font(AetherTheme.Font.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                action()
            }
            content()
        }
    }
}

private struct EmptyAutomationCard: View {
    let icon: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title).foregroundStyle(AetherTheme.ribbon)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(message).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(radius: 16)
    }
}

/// The day from midnight to midnight: coloured phases with their wallpapers, schedule markers
/// and the current time. When `editable` is set, the start of each phase can be dragged.
struct DayTimeline: View {
    let profile: DayNightProfile
    var schedules: [WallpaperSchedule] = []
    var playlists: [WallpaperPlaylist] = []
    /// Called with a phase and its new start minute while dragging; nil shows a read-only timeline.
    var editable: ((DayPhase, Int) -> Void)?
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var now = Date()

    private static func color(_ phase: DayPhase) -> Color {
        switch phase {
        case .dawn: AetherTheme.ember
        case .day: AetherTheme.sky
        case .dusk: AetherTheme.orchid
        case .night: AetherTheme.violet.opacity(0.75)
        }
    }

    private var nowMinute: Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let x: (Int) -> CGFloat = { CGFloat($0) / 1440 * width }
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(profile.segments.enumerated()), id: \.offset) { _, segment in
                            segmentView(segment, width: x(segment.length))
                                .offset(x: x(segment.start))
                        }
                    }
                    .frame(width: width, height: 44, alignment: .topLeading)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    // Schedules: a small marker where each one starts.
                    ForEach(schedules) { schedule in
                        let minute = schedule.hour * 60 + schedule.minute
                        let playlistName = playlists.first(where: { $0.id == schedule.playlistID })?.name ?? ""
                        Image(systemName: "calendar.badge.clock")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(3)
                            .background(.black.opacity(0.45), in: Circle())
                            .offset(x: x(minute) - 9, y: 50)
                            .help(Text("\(schedule.name): \(playlistName) at \(Self.time(minute))"))
                    }
                    // Now.
                    Rectangle().fill(.white).frame(width: 2, height: 52).offset(x: x(nowMinute) - 1, y: -4)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .accessibilityLabel(Text("Now"))
                    if let editable {
                        ForEach(profile.handles, id: \.phase) { handle in
                            Circle().fill(.white)
                                .frame(width: 18, height: 18)
                                .overlay(Circle().strokeBorder(Self.color(handle.phase), lineWidth: 3))
                                .shadow(radius: 2)
                                .offset(x: x(handle.minute) - 9, y: 13)
                                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("timeline")).onChanged { value in
                                    editable(handle.phase, DayNightProfile.snappedMinute(x: value.location.x, width: width))
                                })
                                .help(Text("Drag to change when this part of the day starts"))
                                .accessibilityLabel(Text("\(Text(LocalizedStringKey(handle.phase.rawValue))) starts at \(Self.time(handle.minute))"))
                        }
                    }
                }
                .coordinateSpace(name: "timeline")
            }
            .frame(height: schedules.isEmpty ? 44 : 66)
            HStack {
                ForEach([0, 6, 12, 18, 24], id: \.self) { hour in
                    Text(Self.time(hour * 60 % 1440)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    if hour < 24 { Spacer(minLength: 0) }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                now = Date()
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
            }
        }
    }

    private func segmentView(_ segment: DayNightProfile.Segment, width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(Self.color(segment.phase).opacity(profile.isEnabled ? 0.85 : 0.3))
            if width > 70, profile.playlistID(for: segment.phase) == nil,
               let id = profile.wallpaperID(for: segment.phase), let wallpaper = library.wallpaper(id: id) {
                WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false)
                    .frame(width: 52, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.5)))
                    .padding(.leading, 6)
                    .help(wallpaper.title)
            }
        }
        .frame(width: max(0, width), height: 44)
        .accessibilityElement()
        .accessibilityLabel(Text("\(Text(LocalizedStringKey(segment.phase.rawValue))) from \(Self.time(segment.start))"))
    }

    static func time(_ minute: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// One playlist: a strip of its wallpapers, how often it changes and when the next change is.
struct PlaylistCard: View {
    let playlist: WallpaperPlaylist
    var open: () -> Void = {}
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var dropTargeted = false
    @State private var confirmingDelete = false

    private var isActive: Bool { automation.activePlaylistID == playlist.id }
    private var isPaused: Bool { isActive && automation.isAutomationPaused }
    private var items: [Wallpaper] { playlist.availableWallpapers(in: library.wallpapers) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) {
                HStack(spacing: 6) {
                    ForEach(items.prefix(4)) { wallpaper in
                        WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false)
                            .aspectRatio(16 / 10, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    if items.count > 4 {
                        Text("+\(items.count - 4)")
                            .font(.callout.weight(.semibold))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    if items.isEmpty {
                        (playlist.usesFavorites == true ? Text("Heart some wallpapers to fill this playlist") : Text("No downloaded wallpapers yet"))
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .frame(height: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show the wallpapers in this playlist")

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if isPaused {
                            Image(systemName: "pause.circle.fill").foregroundStyle(AetherTheme.ember).imageScale(.small)
                        } else if isActive {
                            Circle().fill(AetherTheme.live).frame(width: 7, height: 7).shadow(color: AetherTheme.live, radius: 4)
                        }
                        Text(playlist.name).font(.headline).lineLimit(1).truncationMode(.middle).help(playlist.name)
                    }
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                    if isPaused {
                        Text("Paused because you chose a wallpaper").font(.caption).foregroundStyle(AetherTheme.ember)
                    } else if isActive, let next = automation.nextRotationDate {
                        Text("Next change \(next, style: .relative)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if isPaused {
                    Button("Resume") { automation.resume() }
                        .buttonStyle(RibbonButtonStyle(compact: true))
                } else {
                    Button(LocalizedStringKey(isActive ? "Stop" : "Start")) {
                        if isActive { automation.stop() } else { automation.activate(playlist) }
                    }
                    .buttonStyle(RibbonButtonStyle(compact: true))
                    .disabled(!isActive && items.isEmpty)
                }
                Menu {
                    Button("Show Wallpapers…", action: open)
                    if isPaused { Button("Stop Playlist") { automation.stop() } }
                    Button("Delete Playlist…", role: .destructive) { confirmingDelete = true }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("Playlist actions for \(playlist.name)")
            }
        }
        .padding(14)
        .glassPanel(radius: 16)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(AetherTheme.ribbon, lineWidth: dropTargeted ? 2 : (isActive ? 1.5 : 0)))
        // Drag a wallpaper card here to add it.
        .dropDestination(for: String.self) { payloads, _ in
            let ids = payloads.compactMap(WallpaperDrag.id(from:))
            guard playlist.usesFavorites != true, !ids.isEmpty else { return false }
            var updated = playlist
            updated.wallpaperIDs += ids.filter { !playlist.wallpaperIDs.contains($0) }
            automation.updatePlaylist(updated)
            return true
        } isTargeted: { dropTargeted = $0 && playlist.usesFavorites != true }
        .confirmationDialog("Delete “\(playlist.name)”?", isPresented: $confirmingDelete) {
            Button("Delete Playlist", role: .destructive) { automation.deletePlaylist(playlist) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The wallpapers stay in your library.") }
    }

    private var summary: String {
        let every = RotationInterval.description(playlist.intervalMinutes)
        let count = playlist.usesFavorites == true ? String(localized: "Favourites") : String(localized: "\(items.count) wallpapers")
        let order = playlist.shuffles ? String(localized: "shuffled") : String(localized: "in order")
        return String(localized: "\(count) · every \(every) · \(order)")
    }
}

/// Everything in one playlist: reorder by dragging, remove, add more, and change its settings.
private struct PlaylistDetailView: View {
    let playlistID: UUID
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var intervalIsValid = true
    @State private var adding = false

    private var playlist: WallpaperPlaylist? { automation.playlists.first { $0.id == playlistID } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let playlist {
                HStack {
                    TextField("Playlist name", text: Binding(
                        get: { playlist.name },
                        set: { value in
                            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            var copy = playlist; copy.name = String(value.prefix(80)); automation.updatePlaylist(copy)
                        }))
                        .font(.title2.bold())
                        .textFieldStyle(.plain)
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(RibbonButtonStyle(compact: true))
                }
                HStack(spacing: 18) {
                    PlaylistIntervalEditor(minutes: Binding(
                        get: { playlist.intervalMinutes },
                        set: { value in var copy = playlist; copy.intervalMinutes = value; automation.updatePlaylist(copy) }
                    ), isValid: $intervalIsValid)
                    Toggle("Shuffle", isOn: Binding(
                        get: { playlist.shuffles },
                        set: { value in var copy = playlist; copy.shuffles = value; automation.updatePlaylist(copy) }
                    ))
                    .toggleStyle(AuroraToggleStyle())
                    .fixedSize()
                }
                if playlist.usesFavorites == true {
                    Text("This playlist follows your favourites: heart a wallpaper to add it, remove the heart to take it out.")
                        .font(.callout).foregroundStyle(.secondary)
                    wallpaperList(playlist.availableWallpapers(in: library.wallpapers), editable: false)
                } else {
                    HStack {
                        Text("\(playlist.wallpaperIDs.count) wallpapers. Drag to change the order.")
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button { adding = true } label: { Label("Add Wallpapers…", systemImage: "plus") }
                    }
                    wallpaperList(playlist.wallpaperIDs.compactMap { library.wallpaper(id: $0) }, editable: true)
                }
            } else {
                Text("This playlist no longer exists.").foregroundStyle(.secondary)
                Button("Close") { dismiss() }
            }
        }
        .padding(24)
        .frame(width: 560, height: 600)
        .sheet(isPresented: $adding) { AddToPlaylistView(playlistID: playlistID) }
    }

    @ViewBuilder private func wallpaperList(_ wallpapers: [Wallpaper], editable: Bool) -> some View {
        List {
            ForEach(wallpapers) { wallpaper in
                HStack(spacing: 12) {
                    WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false)
                        .frame(width: 64, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(wallpaper.title).lineLimit(1).truncationMode(.middle)
                        if wallpaper.playableURL == nil {
                            Text("Not downloaded: skipped until you download it").font(.caption).foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                    if editable {
                        Button { remove(wallpaper.id) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .help("Remove from this playlist")
                            .accessibilityLabel("Remove \(wallpaper.title) from this playlist")
                    }
                }
                .padding(.vertical, 2)
            }
            .onMove(perform: editable ? move : nil)
        }
        .scrollContentBackground(.hidden)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func remove(_ id: UUID) {
        guard var copy = playlist else { return }
        copy.wallpaperIDs.removeAll { $0 == id }
        automation.updatePlaylist(copy)
    }

    private func move(from source: IndexSet, to destination: Int) {
        guard var copy = playlist else { return }
        // Wallpapers missing from the library are not listed; keep them at the end.
        let shown = copy.wallpaperIDs.filter { library.wallpaper(id: $0) != nil }
        let missing = copy.wallpaperIDs.filter { library.wallpaper(id: $0) == nil }
        var reordered = shown
        reordered.move(fromOffsets: source, toOffset: destination)
        copy.wallpaperIDs = reordered + missing
        automation.updatePlaylist(copy)
    }
}

/// Picks downloaded wallpapers to add to a playlist.
private struct AddToPlaylistView: View {
    let playlistID: UUID
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<UUID>()

    private var candidates: [Wallpaper] {
        let existing = Set(automation.playlists.first { $0.id == playlistID }?.wallpaperIDs ?? [])
        return library.wallpapers.filter { $0.playableURL != nil && !existing.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Wallpapers").font(.title2.bold())
            if candidates.isEmpty {
                Text("Every downloaded wallpaper is already in this playlist.").foregroundStyle(.secondary)
            }
            List(selection: $selected) {
                ForEach(candidates) { wallpaper in
                    Label(wallpaper.title, systemImage: wallpaper.kind == .animated ? "play.rectangle" : "photo").tag(wallpaper.id)
                }
            }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Add \(selected.count)") {
                    guard var copy = automation.playlists.first(where: { $0.id == playlistID }) else { return }
                    copy.wallpaperIDs += candidates.map(\.id).filter { selected.contains($0) }
                    automation.updatePlaylist(copy)
                    dismiss()
                }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .disabled(selected.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 460, height: 520)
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
            Toggle("Change the wallpaper with the time of day", isOn: $profile.isEnabled)
                .toggleStyle(AuroraToggleStyle())
            DayTimeline(profile: profile, editable: { phase, minute in profile.setStart(phase, minute: minute) })
            Text("Drag the dots to change when each part of the day starts, or set the times below.")
                .font(.caption).foregroundStyle(.secondary)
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
                .buttonStyle(RibbonButtonStyle(compact: true))
                .disabled(profile.isEnabled && !profile.isValid)
            }
        }
        .padding(24).frame(width: 560)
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

private struct ScheduleRow: View {
    let schedule: WallpaperSchedule
    @EnvironmentObject private var automation: AutomationManager

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(schedule.name).font(.headline)
                Text(DayTimeline.time(schedule.hour * 60 + schedule.minute))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Enabled", isOn: Binding(
                get: { schedule.isEnabled },
                set: { _ in automation.toggleSchedule(schedule) }
            ))
            .toggleStyle(AuroraToggleStyle())
            .labelsHidden()
            .fixedSize()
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
                .buttonStyle(RibbonButtonStyle(compact: true))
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
                .buttonStyle(RibbonButtonStyle(compact: true))
                .disabled(playlistID == nil)
            }
        }
        .padding(24)
        .frame(width: 420)
    }
}

