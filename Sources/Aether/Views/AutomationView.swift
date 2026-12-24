import SwiftUI
import UniformTypeIdentifiers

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
                PageHeader("Playlists", subtitle: "Let your wallpapers change on their own: in playlists, by time of day, on a schedule or with the apps you use.")

                // Time of day and schedules share one 24-hour timeline, so it is clear what plays when.
                AutomationSection(title: "Your Day", icon: "sun.and.horizon") {
                    Button(LocalizedStringKey(automation.dayNight.isEnabled ? "Edit Time of Day…" : "Set Up Time of Day…")) { showingDayNightEditor = true }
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
                                            message: "Make a playlist from downloaded wallpapers or your favorites, and it rotates them for you.")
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

                SavedSetupsSection(rules: AppServices.shared.desktopRules)
                AppRulesSection(rules: AppServices.shared.desktopRules)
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
struct AutomationSection<Action: View, Content: View>: View {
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

struct EmptyAutomationCard: View {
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
                        WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false, stillThumbnail: true)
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
                        // Two lines before anything is cut, so a paused card no longer shows "Q...list" (#45).
                        Text(playlist.name).font(.headline).lineLimit(2).truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true).help(playlist.name)
                    }
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                    if isPaused {
                        Text("Paused because you chose a wallpaper").font(.caption).foregroundStyle(AetherTheme.ember)
                    } else if isActive, let next = automation.nextRotationDate {
                        // A clock time never counts up the way a relative time did once it had passed (#45).
                        Text("Next change at \(next, style: .time)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                // Every action is a visible button; no "…" menu that people might not notice.
                HStack(spacing: 8) {
                    if isPaused {
                        Button("Resume") { automation.resume() }
                            .buttonStyle(RibbonButtonStyle(compact: true))
                        Button("Stop") { automation.stop() }
                            .buttonStyle(SoftButtonStyle())
                    } else {
                        Button(LocalizedStringKey(isActive ? "Stop" : "Start")) {
                            if isActive { automation.stop() } else { automation.activate(playlist) }
                        }
                        .buttonStyle(RibbonButtonStyle(compact: true))
                        .disabled(!isActive && items.isEmpty)
                    }
                    Button(action: open) { Label("Edit", systemImage: "square.grid.2x2") }
                        .buttonStyle(SoftButtonStyle())
                        .help("See, add, remove and reorder the wallpapers in this playlist")
                    Button { confirmingDelete = true } label: {
                        Image(systemName: "trash").frame(width: 14)
                    }
                    .buttonStyle(SoftButtonStyle(destructive: true))
                    .help("Delete Playlist…")
                    .accessibilityLabel("Delete playlist \(playlist.name)")
                }
                .fixedSize()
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
        let count = playlist.usesFavorites == true ? String(localized: "Favorites") : items.count == 1
            ? String(localized: "1 wallpaper") : String(localized: "\(items.count) wallpapers")
        let order = playlist.shuffles ? String(localized: "shuffled") : String(localized: "in order")
        return String(localized: "\(count) · every \(every) · \(order)")
    }
}

/// Everything in one playlist: reorder by dragging, remove, add more, and change its settings.
struct PlaylistDetailView: View {
    let playlistID: UUID
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var intervalIsValid = true
    @State private var adding = false
    @State private var dragging: UUID?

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
                AetherSegmented("Wallpapers", selection: Binding(
                    get: { playlist.usesFavorites == true },
                    set: { follow in switchSource(of: playlist, toFavourites: follow) }
                ), options: [false, true]) {
                    $0 ? "Follow my favorites" : "Choose wallpapers"
                }
                .fixedSize()
                HStack(alignment: .firstTextBaseline) {
                    if playlist.usesFavorites == true {
                        Text("Hearts decide what plays: adding a wallpaper here gives it a heart, and × takes the heart away. To pick wallpapers and their order yourself, choose “Choose wallpapers”.")
                    } else if playlist.wallpaperIDs.count == 1 {
                        Text("1 wallpaper")
                    } else if playlist.shuffles {
                        Text("\(playlist.wallpaperIDs.count) wallpapers, played in random order.")
                    } else {
                        Text("\(playlist.wallpaperIDs.count) wallpapers, played in this order. Drag a picture to move it.")
                    }
                    Spacer(minLength: 12)
                    Button { adding = true } label: { Label("Add Wallpapers…", systemImage: "plus") }
                        .buttonStyle(RibbonButtonStyle(compact: true))
                }
                .font(.callout).foregroundStyle(.secondary)
                if playlist.usesFavorites == true {
                    playlistGrid(playlist.availableWallpapers(in: library.wallpapers), playlist: playlist,
                                 reorderable: false, remove: unheart)
                } else {
                    playlistGrid(playlist.wallpaperIDs.compactMap { library.wallpaper(id: $0) }, playlist: playlist,
                                 reorderable: true, remove: remove)
                }
            } else {
                Text("This playlist no longer exists.").foregroundStyle(.secondary)
                Button("Close") { dismiss() }
            }
        }
        .padding(24)
        .panelFrame(width: 780, height: 640)
        .sheet(isPresented: $adding) { AddToPlaylistView(playlistID: playlistID) }
    }

    private func playlistGrid(_ wallpapers: [Wallpaper], playlist: WallpaperPlaylist,
                              reorderable: Bool, remove: @escaping (UUID) -> Void) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 16) {
                ForEach(Array(wallpapers.enumerated()), id: \.element.id) { index, wallpaper in
                    PlaylistTile(wallpaper: wallpaper,
                                 position: reorderable && !playlist.shuffles ? index + 1 : nil,
                                 isDragging: dragging == wallpaper.id,
                                 remove: { remove(wallpaper.id) },
                                 removeHelp: playlist.usesFavorites == true ? "Take the heart away" : "Remove from this playlist")
                        .onDrag {
                            guard reorderable else { return NSItemProvider() }
                            dragging = wallpaper.id
                            return NSItemProvider(object: wallpaper.id.uuidString as NSString)
                        }
                        .onDrop(of: [.text], delegate: ReorderDropDelegate(
                            target: wallpaper.id, enabled: reorderable, dragging: $dragging, move: reorder))
                        // #45: a way to reorder without dragging (also for VoiceOver and keyboards).
                        .contextMenu {
                            if reorderable && !playlist.shuffles {
                                Button("Move Earlier") { reorder(wallpaper.id, to: wallpapers[index - 1].id) }
                                    .disabled(index == 0)
                                Button("Move Later") { reorder(wallpaper.id, to: wallpapers[index + 1].id) }
                                    .disabled(index + 1 >= wallpapers.count)
                            }
                        }
                }
                Button { adding = true } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "plus").font(.title2.weight(.semibold))
                        Text("Add Wallpapers").font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(AetherTheme.violet)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(AetherTheme.violet.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(AetherTheme.violet.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help("Add more downloaded wallpapers to this playlist")
            }
            .padding(4)
        }
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if wallpapers.isEmpty && playlist.usesFavorites == true {
                Text("Heart some wallpapers to fill this playlist").foregroundStyle(.secondary)
            }
        }
    }

    /// Moves the dragged wallpaper to where the target is. Wallpapers missing from the
    /// library stay in the saved list, at the end.
    private func reorder(_ moving: UUID, to target: UUID) {
        guard var copy = playlist, moving != target,
              let from = copy.wallpaperIDs.firstIndex(of: moving),
              let to = copy.wallpaperIDs.firstIndex(of: target) else { return }
        withAnimation(.snappy(duration: 0.2)) {
            copy.wallpaperIDs.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
            automation.updatePlaylist(copy)
        }
    }

    private func remove(_ id: UUID) {
        guard var copy = playlist else { return }
        copy.wallpaperIDs.removeAll { $0 == id }
        automation.updatePlaylist(copy)
    }

    /// In a favourites playlist, × takes the heart away, which takes the wallpaper out.
    private func unheart(_ id: UUID) {
        guard let wallpaper = library.wallpaper(id: id), wallpaper.isFavorite else { return }
        library.toggleFavorite(wallpaper)
    }

    /// Switches between following favourites and a hand-picked list. Going to a hand-picked
    /// list starts from the wallpapers the playlist shows now, so nothing seems to disappear.
    private func switchSource(of playlist: WallpaperPlaylist, toFavourites follow: Bool) {
        guard (playlist.usesFavorites == true) != follow else { return }
        var copy = playlist
        if !follow {
            let current = playlist.availableWallpapers(in: library.wallpapers).map(\.id)
            copy.wallpaperIDs = current + copy.wallpaperIDs.filter { !current.contains($0) }
        }
        copy.usesFavorites = follow
        automation.updatePlaylist(copy)
    }

}

/// One wallpaper in an open playlist: its picture, name, place in the order and a remove button.
private struct PlaylistTile: View {
    let wallpaper: Wallpaper
    let position: Int?
    let isDragging: Bool
    let remove: (() -> Void)?
    var removeHelp: LocalizedStringKey = "Remove from this playlist"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WallpaperThumbnailTile(wallpaper: wallpaper)
                .overlay(alignment: .topLeading) {
                    if let position {
                        Text("\(position)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(Circle().fill(AetherTheme.night.opacity(0.7)))
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let remove {
                        Button(action: remove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(AetherTheme.night.opacity(0.85)))
                                .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .padding(6)
                        .help(removeHelp)
                        .accessibilityLabel("Remove \(wallpaper.title) from this playlist")
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if wallpaper.playableURL == nil {
                        Text("Not downloaded")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Capsule().fill(AetherTheme.night.opacity(0.75)))
                            .padding(6)
                            .help("Skipped until you download it")
                    }
                }
            Text(wallpaper.title).font(.caption).lineLimit(1).truncationMode(.middle)
        }
        .opacity(isDragging ? 0.4 : 1)
        .help(wallpaper.title)
    }
}

/// Reorders playlist tiles while one is dragged over another.
private struct ReorderDropDelegate: DropDelegate {
    let target: UUID
    let enabled: Bool
    @Binding var dragging: UUID?
    let move: (UUID, UUID) -> Void

    func validateDrop(info: DropInfo) -> Bool { enabled && dragging != nil }

    func dropEntered(info: DropInfo) {
        guard enabled, let dragging, dragging != target else { return }
        move(dragging, target)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

/// Picks downloaded wallpapers to add to a playlist.
struct AddToPlaylistView: View {
    let playlistID: UUID
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<UUID>()

    private var playlist: WallpaperPlaylist? { automation.playlists.first { $0.id == playlistID } }
    private var followsFavourites: Bool { playlist?.usesFavorites == true }

    private var candidates: [Wallpaper] {
        if followsFavourites {
            return library.wallpapers.filter { $0.playableURL != nil && !$0.isFavorite }
        }
        let existing = Set(playlist?.wallpaperIDs ?? [])
        return library.wallpapers.filter { $0.playableURL != nil && !existing.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add Wallpapers").font(.title2.bold())
            if followsFavourites {
                Text("This playlist follows your favorites, so the wallpapers you add get a heart.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if candidates.isEmpty {
                Text("Every downloaded wallpaper is already in this playlist. Download more from Discover to add them here.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WallpaperPickerGrid(wallpapers: candidates, selection: $selected)
            }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }.buttonStyle(SoftButtonStyle())
                Spacer()
                Button("Add \(selected.count)") {
                    guard var copy = playlist else { return }
                    if followsFavourites {
                        // A favourites playlist is its hearts: adding gives these wallpapers a heart.
                        library.setFavorites(library.favoriteIDs.union(selected))
                    } else {
                        copy.wallpaperIDs += candidates.map(\.id).filter { selected.contains($0) }
                        automation.updatePlaylist(copy)
                    }
                    dismiss()
                }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .disabled(selected.isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .panelFrame(width: 760, height: 600)
    }
}

struct DayNightEditor: View {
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
            VStack(alignment: .leading, spacing: 18) {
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
            }
            .scrollsInShortPanel(reserving: 150)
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
                Text(AppLayout.menuTitle(wallpaper.title)).tag(Optional(wallpaper.id))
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
                    ForEach(RotationIntervalUnit.allCases) { unit in Text(LocalizedStringKey(unit.rawValue)).tag(unit) }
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
        VStack(alignment: .leading, spacing: 16) {
            Text("New Playlist").font(.title2.bold())
            TextField("Playlist name", text: $name)
                .textFieldStyle(.plain)
                .font(.title3)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            HStack(spacing: 18) {
                AetherSegmented("Wallpapers", selection: $usesFavorites, options: [false, true]) {
                    $0 ? "Follow my favorites" : "Choose wallpapers"
                }
                .fixedSize()
                Spacer(minLength: 8)
                Picker("Display", selection: $displayID) {
                    Text("Main display").tag(Optional<String>.none)
                    ForEach(displays.displays) { display in Text(display.name).tag(Optional(display.id)) }
                }
                .fixedSize()
            }
            HStack(spacing: 18) {
                PlaylistIntervalEditor(minutes: $interval, isValid: $intervalIsValid)
                Toggle("Shuffle", isOn: $shuffles).toggleStyle(AuroraToggleStyle()).fixedSize()
                Spacer()
            }
            if usesFavorites {
                VStack(spacing: 10) {
                    Image(systemName: "heart.fill").font(.largeTitle).foregroundStyle(AetherTheme.ribbon)
                    Text("Every wallpaper you heart joins this playlist, and removing the heart takes it out. Only downloaded wallpapers play.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else if imported.isEmpty {
                Text("Download some wallpapers in Discover first; only downloaded wallpapers can play in a playlist.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                WallpaperPickerGrid(wallpapers: imported, selection: $selected)
            }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }.buttonStyle(SoftButtonStyle())
                Spacer()
                if !usesFavorites {
                    Text("\(selected.count) selected").font(.callout).foregroundStyle(.secondary)
                }
                Button("Create Playlist") {
                    automation.createPlaylist(
                        name: name,
                        // Keep the order the wallpapers are shown in, not the order they were ticked.
                        wallpaperIDs: imported.map(\.id).filter { selected.contains($0) },
                        intervalMinutes: interval,
                        shuffles: shuffles, usesFavorites: usesFavorites, displayID: displayID
                    )
                    dismiss()
                }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .disabled(!intervalIsValid || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (!usesFavorites && selected.isEmpty))
            }
        }
        .padding(24)
        .panelFrame(width: 780, height: 680)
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

