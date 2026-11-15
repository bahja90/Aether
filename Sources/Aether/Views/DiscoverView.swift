import SwiftUI
import AppKit

private enum KindFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case animated = "Animated"
    case staticImage = "Static"
    var id: Self { self }
}

struct DiscoverView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @State private var kindFilter: KindFilter = .all
    @AppStorage("Aether.LibrarySort") private var librarySort = LibrarySort.newest.rawValue
    @State private var renaming: Wallpaper?
    @State private var deleting: Wallpaper?
    @State private var editedTitle = ""
    @FocusState private var searchFocused: Bool
    let section: SidebarSection
    private let columns = [GridItem(.adaptive(minimum: 250), spacing: 18)]

    private var wallpapers: [Wallpaper] {
        let filtered = library.filtered.filter { wallpaper in
            guard wallpaper.playableURL != nil || wallpaper.remoteAsset != nil else { return false }
            let sectionMatches: Bool
            switch section {
            case .discover, .newContent:
                sectionMatches = true
            case .category(let category):
                sectionMatches = category.includes(wallpaper.category)
            case .favorites:
                sectionMatches = wallpaper.isFavorite
            case .library:
                sectionMatches = wallpaper.sourceURL != nil
            case .studio:
                sectionMatches = false
            case .automation, .history:
                sectionMatches = false
            }
            let kindMatches: Bool
            switch kindFilter {
            case .all: kindMatches = true
            case .animated: kindMatches = wallpaper.kind == .animated
            case .staticImage: kindMatches = wallpaper.kind == .staticImage
            }
            return sectionMatches && kindMatches
        }
        if section == .newContent {
            let ids = Set(filtered.filter { $0.remoteAsset != nil }.map(\.id))
            return library.recentCatalog.filter { ids.contains($0.id) }
        }
        return section == .library ? (LibrarySort(rawValue: librarySort) ?? .newest).sorted(filtered) : filtered
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if section == .discover {
                    HStack {
                        Text(library.catalogStatus).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button { Task { await library.refreshCatalog() } } label: {
                            Label("Refresh Library", systemImage: "arrow.clockwise")
                        }
                        .disabled(library.isRefreshingCatalog)
                    }
                }
                if section == .discover, let featured = wallpapers.first {
                    FeaturedCard(wallpaper: featured)
                }
                if section == .newContent {
                    Text("Latest additions seen by this Mac, newest first. New badges disappear after you open a wallpaper.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                filterHeader
                if section == .library {
                    HStack {
                        Text("\(wallpapers.count) wallpapers").foregroundStyle(.secondary)
                        Spacer()
                        Picker("Sort by", selection: $librarySort) {
                            ForEach(LibrarySort.allCases) { order in Text(order.rawValue).tag(order.rawValue) }
                        }
                        .frame(maxWidth: 240)
                    }
                }

                if wallpapers.isEmpty {
                    VStack(spacing: 12) {
                        ContentUnavailableView(
                            section == .favorites ? "No Favorites Yet" : "No Wallpapers Found",
                            systemImage: section == .favorites ? "heart" : "photo.on.rectangle.angled",
                            description: Text(emptyMessage)
                        )
                        if !library.searchText.isEmpty || kindFilter != .all {
                            Button("Clear Search and Filters") { library.searchText = ""; kindFilter = .all }
                        }
                        Button("Import Wallpaper…") { library.presentImporter = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(wallpapers) { wallpaper in
                            WallpaperCard(wallpaper: wallpaper)
                                .onHover { hovering in
                                    if hovering { library.previewedWallpaper = wallpaper }
                                }
                                .accessibilityHint("Open wallpaper controls")
                                .contextMenu {
                                    Button("Show Details") { library.select(wallpaper) }
                                    Button(wallpaper.isFavorite ? "Remove Favorite" : "Add Favorite") { library.toggleFavorite(wallpaper) }
                                    if !wallpaper.requiresWatermark, let url = wallpaper.sourceURL {
                                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                        Button("Rename…") { editedTitle = wallpaper.title; renaming = wallpaper }
                                        Button("Move to Trash…", role: .destructive) { deleting = wallpaper }
                                    }
                                }
                        }
                    }
                }
            }
            .padding(30)
        }
        .navigationTitle(section.title)
        .background(Button("") { searchFocused = true }.keyboardShortcut("f").hidden().accessibilityHidden(true))
        .alert("Rename Wallpaper", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Wallpaper name", text: $editedTitle)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Rename") {
                if let wallpaper = renaming { library.rename(wallpaper, to: editedTitle) }
                renaming = nil
            }
        }
        .confirmationDialog("Move wallpaper to Trash?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) {
                guard let wallpaper = deleting else { return }
                do { try library.delete(wallpaper); engine.removeAssignments(for: wallpaper.id) }
                catch { library.operationError = error.localizedDescription }
                deleting = nil
            }
        } message: { Text("Only Aether’s imported copy is moved. Your original source file is preserved.") }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                headerText
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                searchField
                    .frame(width: 230)
            }
            VStack(alignment: .leading, spacing: 12) {
                headerText
                searchField
                    .frame(maxWidth: 320)
            }
        }
    }

    private var headerText: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(section.title)
                .font(.system(size: 32, weight: .bold, design: .rounded))
            Text("Find the right atmosphere for your desktop")
                .foregroundStyle(.secondary)
        }
    }

    private var searchField: some View {
        TextField("Search wallpapers", text: $library.searchText)
            .focused($searchFocused)
            .help("Search titles, tags, authors, collections and categories (⌘F)")
            .textFieldStyle(.roundedBorder)
    }

    private var filterHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                filterTitle
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                kindPicker
                    .frame(width: 230)
            }
            VStack(alignment: .leading, spacing: 12) {
                filterTitle
                kindPicker
                    .frame(maxWidth: 300)
            }
        }
    }

    private var filterTitle: some View {
        Text(section == .discover ? "Curated for you" : "\(section.title) wallpapers")
            .font(.title2.bold())
    }

    private var kindPicker: some View {
        Picker("Wallpaper type", selection: $kindFilter) {
            ForEach(KindFilter.allCases) { filter in Text(filter.rawValue).tag(filter) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var emptyMessage: String {
        if section == .library { return "Import an image or video, or drop files into this window." }
        if section == .favorites { return "Add favorites from a wallpaper’s details or its right-click menu." }
        return "Try another search, category or motion filter."
    }
}

private struct FeaturedCard: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            WallpaperMediaView(wallpaper: wallpaper)
            LinearGradient(colors: [.black.opacity(0.72), .clear], startPoint: .bottomLeading, endPoint: .topTrailing)
            VStack(alignment: .leading, spacing: 8) {
                Text("FEATURED COLLECTION").font(.caption.bold()).tracking(1.4)
                Text(wallpaper.collection).font(.system(size: 34, weight: .semibold, design: .rounded))
                Text("\(wallpaper.category.browsingTitle) · \(wallpaper.kind.rawValue) · \(wallpaper.resolution)")
                    .foregroundStyle(.white.opacity(0.82))
                Button("Show Details") { library.select(wallpaper) }
                    .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(.black)
                    .padding(.top, 8)
            }
            .padding(28)
        }
        .foregroundStyle(.white)
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.14)))
        .overlay(alignment: .topLeading) {
            WallpaperDownloadButton(wallpaper: wallpaper).padding(12)
        }
    }
}

struct WallpaperCard: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine

    private var compatibility: String {
        guard let display = displays.displays.first,
              let variant = wallpaper.bestVariant(for: display) else { return wallpaper.resolution }
        return "\(variant.label) · \(display.classification)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                WallpaperMediaView(
                    wallpaper: wallpaper,
                    isPlaybackEnabled: library.previewedWallpaper?.id == wallpaper.id
                )
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Label(wallpaper.kind.rawValue, systemImage: wallpaper.kind == .animated ? "play.fill" : "photo.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(10)
            }
            .overlay(alignment: .topLeading) {
                WallpaperDownloadButton(wallpaper: wallpaper).padding(10)
            }
            HStack {
                Text(wallpaper.title).font(.headline)
                    .lineLimit(1).truncationMode(.middle).help(wallpaper.title)
                if engine.assignments.values.contains(where: { $0.wallpaperID == wallpaper.id }) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        .accessibilityLabel("Assigned to a display")
                }
                if library.isNew(wallpaper) {
                    Text("New").font(.caption.bold()).foregroundStyle(Color.accentColor)
                        .accessibilityLabel("Not viewed yet")
                }
                if wallpaper.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
            }
            Text("By \(wallpaper.displayAuthor)").font(.caption).foregroundStyle(.secondary)
            WallpaperRatingSummary(wallpaper: wallpaper)
            HStack {
                Text(wallpaper.category.browsingTitle).foregroundStyle(.secondary)
                Spacer()
                Text(compatibility).foregroundStyle(.tertiary)
            }
            .font(.caption)
        }
        .contentShape(Rectangle())
        .onTapGesture { library.select(wallpaper) }
        .focusable()
        .onKeyPress(.return) { library.select(wallpaper); return .handled }
        .onKeyPress(.space) { library.select(wallpaper); return .handled }
        .accessibilityAction(named: "Show Details") { library.select(wallpaper) }
    }
}

