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
    @EnvironmentObject private var automation: AutomationManager
    @State private var kindFilter: KindFilter = .all
    @State private var colorFilter: ColorFamily?
    @State private var moodFilter: WallpaperMood?
    @State private var resolutionFilter: ResolutionFilter?
    @State private var artistFilter: String?
    @FocusState private var focusedID: UUID?
    @AppStorage("Aether.RecentSearches") private var recentSearches = ""
    @State private var confirmingBulkDelete = false
    @AppStorage("Aether.LibrarySort") private var librarySort = LibrarySort.newest.rawValue
    @State private var renaming: Wallpaper?
    @State private var deleting: Wallpaper?
    @State private var editedTitle = ""
    @FocusState private var searchFocused: Bool
    let section: SidebarSection
    @ObservedObject private var community = CommunityStore.shared
    @State private var listMemo = GalleryListMemo()
    /// How many cards of the grid exist right now. The grid starts with one page and adds the next
    /// as the end comes near, so a catalog of any size opens as fast as a small one (0.65.5).
    @State private var visibleCount = GalleryPaging.pageSize

    /// The gallery's wallpapers. The body asks for them about a dozen times (grid, rows, counts,
    /// selection); since 0.65 they are filtered and sorted once per change, not once per use (#49).
    private var wallpapers: [Wallpaper] {
        let key = [String(library.revision), library.searchText, String(describing: section), filterSignature,
                   librarySort, String(community.revision), String(library.firstSeenCatalogDates.count)]
            .joined(separator: "\u{1F}")
        if let cached = listMemo.list(for: key) { return cached }
        let list = filteredWallpapers
        listMemo.store(list, for: key)
        return list
    }

    private var filteredWallpapers: [Wallpaper] {
        let filtered = library.filtered.filter { wallpaper in
            guard wallpaper.playableURL != nil || wallpaper.remoteAsset != nil else { return false }
            let sectionMatches: Bool
            switch section {
            case .discover, .browse, .newContent:
                sectionMatches = true
            case .community:
                sectionMatches = wallpaper.isCommunity
            case .author(let name):
                sectionMatches = wallpaper.remoteAsset != nil && wallpaper.displayAuthor == name
            case .category(let category):
                sectionMatches = category.includes(wallpaper.category)
            case .favorites:
                sectionMatches = wallpaper.isFavorite
            case .downloaded:
                sectionMatches = wallpaper.remoteAsset != nil && wallpaper.playableURL != nil
            case .scenes:
                sectionMatches = wallpaper.isScene
            case .library:
                sectionMatches = wallpaper.sourceURL != nil
            case .studio:
                sectionMatches = false
            case .automation, .screenSaver, .history:
                sectionMatches = false
            }
            let kindMatches: Bool
            switch kindFilter {
            case .all: kindMatches = true
            case .animated: kindMatches = wallpaper.kind == .animated
            case .staticImage: kindMatches = wallpaper.kind == .staticImage
            }
            let colorMatches = colorFilter.map { ColorFamily.families(of: wallpaper.palette).contains($0) } ?? true
            let moodMatches = moodFilter.map { WallpaperMood.moods(of: wallpaper).contains($0) } ?? true
            let sizeMatches = resolutionFilter?.matches(wallpaper) ?? true
            let artistMatches = artistFilter.map { wallpaper.displayAuthor == $0 } ?? true
            return sectionMatches && kindMatches && colorMatches && moodMatches && sizeMatches && artistMatches
        }
        let order = LibrarySort(rawValue: librarySort) ?? .newest
        let ratings = community.summaries.mapValues(\.average)
        let counts = community.summaries.mapValues(\.count)
        if section == .newContent {
            let ids = Set(filtered.filter { $0.remoteAsset != nil }.map(\.id))
            let recent = library.recentCatalog.filter { ids.contains($0.id) }
            return order == .newest ? recent : order.sorted(recent, ratings: ratings, ratingCounts: counts, keepCounts: community.keepCounts)
        }
        return section == .library || order != .newest ? order.sorted(filtered, ratings: ratings, ratingCounts: counts, keepCounts: community.keepCounts) : filtered
    }

    var body: some View {
        withDialogs(withSelection(GeometryReader { geometry in gallery(size: geometry.size) }))
            .toolbar {
                ToolbarItem(placement: .automatic) { searchField.frame(width: 180) }
                // Discover has no grid to select from since 0.65.5.
                ToolbarItem(placement: .automatic) { if section != .discover { selectButton } }
            }
            .task { await community.refresh() }
            // Discover has no grid since 0.65.5: typing a search there opens All Wallpapers with it.
            .onChange(of: library.searchText) { _, text in
                visibleCount = GalleryPaging.pageSize
                if section == .discover, !text.isEmpty { library.navigationRequest = .browse }
            }
            .onChange(of: librarySort) { _, _ in visibleCount = GalleryPaging.pageSize }
            .onChange(of: section) { _, page in
                visibleCount = GalleryPaging.pageSize
                // Discover is a front page: coming back to it clears the search and filters that
                // narrowed All Wallpapers, so its featured rows always show.
                if page == .discover {
                    library.searchText = ""; kindFilter = .all; clearFilters()
                }
            }
            .onAppear {
                ScrollActivity.startMonitoring()
                // Only publish when something changes: every publish redraws the gallery.
                ScrollActivity.onStart = { [library] in if library.previewedWallpaper != nil { library.previewedWallpaper = nil } }
            }
            .navigationTitle(section.localizedTitle)
            .background(Button("") { searchFocused = true }.keyboardShortcut("f").hidden().accessibilityHidden(true))
    }

    private func gallery(size: CGSize) -> some View {
        let padding = AppLayout.galleryPadding(width: size.width)
        let contentWidth = max(0, size.width - 2 * padding)
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: AppLayout.gallerySpacing),
                            count: AppLayout.galleryColumnCount(contentWidth: contentWidth))
        return ScrollViewReader { proxy in ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: AetherTheme.Spacing.l) {
                galleryHeader
                if wallpapers.isEmpty {
                    emptyState
                } else if section == .discover {
                    browseAllCard
                    if let problem = library.catalogProblem {
                        Text(problem).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    wallpaperGrid(columns: columns)
                }
            }
            .frame(width: contentWidth, alignment: .leading)
            .padding(padding)
            // Clicking empty space in the gallery closes the details panel; cards on top
            // take their own clicks, so clicking another card switches the panel instead.
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { if library.selection != nil { library.selection = nil } }
            }
        }
        // Turning a filter on or off changes the grid. Keep the filter bar at the top so the view
        // doesn't land somewhere unrelated, and start again from the first page.
        .onChange(of: filterSignature) { _, _ in
            visibleCount = GalleryPaging.pageSize
            withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(Self.filterAnchor, anchor: .top) }
        }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) {
            if library.multiSelection != nil { selectionBar.padding(16) }
        }
    }

    @ViewBuilder private var galleryHeader: some View {
        PageHeader(LocalizedStringKey(section.title), subtitle: section.subtitle)
        if section == .discover {
            let featured = Self.featuredSet(from: wallpapers)
            if !featured.isEmpty { FeaturedCarousel(wallpapers: featured) }
        }
        SectionChips(section: section, sort: $librarySort)
        if !recentSearchList.isEmpty, library.searchText.isEmpty, searchFocused {
            recentSearchRow
        }
        if section == .discover {
            collectionRows
        }
        if section == .community { CommunityBanner() }
        if case .author(let name) = section { AuthorBanner(name: name, wallpapers: wallpapers) }
        if section != .discover { filterHeader.id(Self.filterAnchor) }
    }

    private static let filterAnchor = "gallery-filters"
    /// Changes whenever a motion, colour, mood, size or artist filter changes.
    private var filterSignature: String {
        [String(describing: kindFilter), String(describing: colorFilter), String(describing: moodFilter),
         String(describing: resolutionFilter), artistFilter ?? ""].joined(separator: "|")
    }

    private var emptyState: some View {
        let title: LocalizedStringKey
        if section == .favorites { title = "No Favorites Yet" }
        else if section == .community && !isFiltering { title = "No Community Wallpapers Yet" }
        else { title = "No Wallpapers Found" }
        let symbol = section == .favorites ? "heart" : section == .community ? "person.2" : "photo.on.rectangle.angled"
        return VStack(spacing: 12) {
            ContentUnavailableView(title, systemImage: symbol, description: Text(LocalizedStringKey(emptyMessage)))
            if isFiltering {
                Button("Clear Search and Filters") { library.searchText = ""; kindFilter = .all; clearFilters() }
            }
            if section == .community {
                Link("Submit Your Art", destination: AetherLinks.submitArt)
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Import Wallpaper…") { library.presentImporter = true }
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 280)
    }

    private func wallpaperGrid(columns: [GridItem]) -> some View {
        let visible = wallpapers.prefix(visibleCount)
        // The grid is lazy, so a card appears only when it scrolls near the window. When the card a
        // few rows before the end appears, the next page is added.
        let trigger = GalleryPaging.triggerIndex(visible: visible.count, total: wallpapers.count, columns: columns.count)
            .map { visible[visible.startIndex + $0].id }
        return LazyVGrid(columns: columns, spacing: 20) {
            ForEach(visible) { wallpaper in
                galleryCard(wallpaper)
                    .onAppear { if wallpaper.id == trigger { loadNextPage() } }
            }
        }
        // Arrow keys move between cards; Return opens details, Space opens Quick Look.
        .onMoveCommand { direction in
            moveFocus(direction, columns: columns.count)
        }
    }

    private func loadNextPage() {
        visibleCount = GalleryPaging.nextCount(after: visibleCount, total: wallpapers.count)
    }

    /// The entry to All Wallpapers at the end of Discover, in place of the grid of every wallpaper.
    private var browseAllCard: some View {
        Button { library.navigationRequest = .browse } label: {
            HStack(spacing: 16) {
                Image(systemName: "square.grid.3x3.fill").font(.title).foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Browse All Wallpapers").font(.headline)
                    Text("Search, filter and sort every wallpaper in Aether")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right").foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens every wallpaper with search and filters")
    }

    private func galleryCard(_ wallpaper: Wallpaper) -> some View {
        WallpaperCard(wallpaper: wallpaper, focus: library.previewFocus)
            .focused($focusedID, equals: wallpaper.id)
            .onHover { hovering in
                // No video previews start while the gallery is scrolling.
                if hovering, !ScrollActivity.isScrolling, library.previewedWallpaper?.id != wallpaper.id { library.previewedWallpaper = wallpaper }
            }
            .accessibilityHint("Opens the wallpaper’s details")
            .contextMenu { cardMenu(for: wallpaper) }
    }

    @ViewBuilder private func cardMenu(for wallpaper: Wallpaper) -> some View {
        Button("Show Details") { library.select(wallpaper) }
        Button("Quick Look") { library.quickLook = wallpaper }
        Button(LocalizedStringKey(wallpaper.isFavorite ? "Remove Favorite" : "Add Favorite")) { library.toggleFavorite(wallpaper) }
        Button("Select Several…") { library.multiSelection = []; library.toggleSelection(wallpaper.id, extendingRange: false) }
        if !wallpaper.requiresWatermark, let url = wallpaper.sourceURL {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Rename…") { editedTitle = wallpaper.title; renaming = wallpaper }
        }
        if wallpaper.remoteAsset == nil, wallpaper.sourceURL != nil {
            Button("Move to Trash…", role: .destructive) { deleting = wallpaper }
        }
    }

    private var selectButton: some View {
        let selecting = library.multiSelection != nil
        return Button {
            library.multiSelection = selecting ? nil : []
        } label: {
            Label(LocalizedStringKey(selecting ? "Done" : "Select"),
                  systemImage: selecting ? "checkmark.circle.fill" : "checkmark.circle")
        }
        .help("Select several wallpapers to favorite, add to a playlist or remove them together")
    }

    /// Keeps the selection order in step with the gallery and adds ⌘A while selecting.
    private func withSelection<Content: View>(_ content: Content) -> some View {
        content
            .onDisappear { library.multiSelection = nil }
            .onChange(of: wallpapers.map(\.id), initial: true) { _, ids in library.selectionOrder = ids }
            .background(
                Button("") { library.multiSelection = Set(wallpapers.map(\.id)) }
                    .keyboardShortcut("a")
                    .disabled(library.multiSelection == nil)
                    .hidden().accessibilityHidden(true)
            )
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private func withDialogs<Content: View>(_ content: Content) -> some View {
        content
            .confirmationDialog("Move the selected imports to Trash?", isPresented: $confirmingBulkDelete, titleVisibility: .visible) {
                Button("Move to Trash", role: .destructive) { deleteSelected() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Only Aether’s imported copies are moved; downloaded Aether wallpapers are removed and can be downloaded again. Your original files are kept.") }
            .alert("Rename Wallpaper", isPresented: renameBinding) {
                TextField("Wallpaper name", text: $editedTitle)
                Button("Cancel", role: .cancel) { renaming = nil }
                Button("Rename") {
                    if let wallpaper = renaming { library.rename(wallpaper, to: editedTitle) }
                    renaming = nil
                }
            }
            .confirmationDialog("Move wallpaper to Trash?", isPresented: deleteBinding, titleVisibility: .visible) {
                Button("Move to Trash", role: .destructive) { trashPendingWallpaper() }
            } message: { Text("Only Aether’s imported copy is moved. Your original source file is preserved.") }
    }

    private func trashPendingWallpaper() {
        guard let wallpaper = deleting else { return }
        do { try library.delete(wallpaper); engine.removeAssignments(for: wallpaper.id) }
        catch { library.operationError = error.localizedDescription }
        deleting = nil
    }

    /// The hero shows publisher artwork; a personal import may have no preview frame.
    static func featured(from wallpapers: [Wallpaper]) -> Wallpaper? {
        wallpapers.first { $0.remoteAsset != nil && $0.kind == .staticImage }
            ?? wallpapers.first { $0.remoteAsset != nil }
            ?? wallpapers.first
    }

    /// Up to five catalog wallpapers for the carousel: the first still, then a mix.
    static func featuredSet(from wallpapers: [Wallpaper]) -> [Wallpaper] {
        let catalog = wallpapers.filter { $0.remoteAsset != nil }
        var picks: [Wallpaper] = []
        if let first = featured(from: wallpapers) { picks.append(first) }
        for item in catalog where picks.count < 5 && !picks.contains(where: { $0.id == item.id }) {
            if picks.count % 2 == 1 ? item.kind == .animated : item.kind == .staticImage { picks.append(item) }
        }
        for item in catalog where picks.count < 5 && !picks.contains(where: { $0.id == item.id }) { picks.append(item) }
        return picks
    }

    private var isFiltering: Bool { !library.searchText.isEmpty || kindFilter != .all || hasExtraFilters }
    private var hasExtraFilters: Bool { colorFilter != nil || moodFilter != nil || resolutionFilter != nil || artistFilter != nil }
    /// Mood, size and artist filters that are on; the colour filter shows its own swatch.
    private var activeFilterCount: Int { [moodFilter != nil, resolutionFilter != nil, artistFilter != nil].filter { $0 }.count }

    private func clearFilters() {
        colorFilter = nil; moodFilter = nil; resolutionFilter = nil; artistFilter = nil
    }

    private var searchField: some View {
        TextField("Search wallpapers", text: $library.searchText)
            .focused($searchFocused)
            .help("Search titles, tags, artists, colors, collections and categories (⌘F)")
            .textFieldStyle(.roundedBorder)
            .focusEffectDisabled()
            .onSubmit { rememberSearch(library.searchText) }
    }

    private var recentSearchList: [String] {
        recentSearches.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    private func rememberSearch(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let list = [clean] + recentSearchList.filter { $0.caseInsensitiveCompare(clean) != .orderedSame }
        recentSearches = list.prefix(6).joined(separator: "\n")
    }

    private var recentSearchRow: some View {
        HStack(spacing: 7) {
            Text("Recent").font(.caption).foregroundStyle(.secondary)
            ForEach(recentSearchList, id: \.self) { term in
                AuroraChip(title: term, isOn: false) { library.searchText = term }
            }
            Button("Clear") { recentSearches = "" }
                .buttonStyle(.borderless).font(.caption)
        }
    }

    /// Curated rows on Discover: scenes, top rated, animated and recent additions.
    @ViewBuilder private var collectionRows: some View {
        let ratings = community.summaries.mapValues(\.average)
        let scenes = wallpapers.filter(\.isScene)
        let topRated = Array(LibrarySort.rating.sorted(wallpapers.filter { ratings[$0.id] != nil }, ratings: ratings).prefix(10))
        let animated = Array(wallpapers.filter { $0.kind == .animated && $0.remoteAsset != nil }.prefix(10))
        let recent = Array(library.recentCatalog.filter { item in wallpapers.contains { $0.id == item.id } }.prefix(10))
        let thisWeek = CuratedCollections.newThisWeek(recent, firstSeen: library.firstSeenCatalogDates)
        let season = CuratedCollections.season(on: Date(), region: Locale.current.region?.identifier)
        let seasonal = Array(wallpapers.filter { $0.remoteAsset != nil && CuratedCollections.matches($0, season: season) }.prefix(10))
        if !scenes.isEmpty {
            CollectionRow(title: "Scenes", subtitle: "From artists and from your Studio", wallpapers: Array(scenes.prefix(10))) {
                library.navigationRequest = .scenes
            }
        }
        if topRated.count >= 3 {
            CollectionRow(title: "Top Rated", subtitle: "Loved by the Aether community", wallpapers: topRated, seeAll: nil)
        }
        if animated.count >= 3 {
            CollectionRow(title: "In Motion", subtitle: "Animated wallpapers", wallpapers: animated) {
                kindFilter = .animated; library.navigationRequest = .browse
            }
        }
        if seasonal.count >= 3 {
            CollectionRow(title: LocalizedStringKey(season.title), subtitle: LocalizedStringKey(season.subtitle), wallpapers: seasonal, seeAll: nil)
        }
        if thisWeek.count >= 3 {
            CollectionRow(title: "New This Week", subtitle: "Added in the last seven days", wallpapers: thisWeek) {
                library.navigationRequest = .newContent
            }
        } else if recent.count >= 3 {
            CollectionRow(title: "Just Added", subtitle: "New wallpapers", wallpapers: recent) {
                library.navigationRequest = .newContent
            }
        }
    }

    private func moveFocus(_ direction: MoveCommandDirection, columns: Int) {
        let list = wallpapers
        guard !list.isEmpty else { return }
        let index = focusedID.flatMap { id in list.firstIndex { $0.id == id } } ?? -1
        var next = index
        switch direction {
        case .left: next = index - 1
        case .right: next = index + 1
        case .up: next = index - max(columns, 1)
        case .down: next = index < 0 ? 0 : index + max(columns, 1)
        @unknown default: return
        }
        guard list.indices.contains(next) else { return }
        if next >= visibleCount - max(columns, 1) { loadNextPage() }
        focusedID = list[next].id
        library.previewedWallpaper = list[next]
    }

    // MARK: Several at once

    private var selected: [Wallpaper] {
        let ids = library.multiSelection ?? []
        return wallpapers.filter { ids.contains($0.id) }
    }

    private var selectionBar: some View {
        HStack(spacing: 10) {
            Text(selected.isEmpty ? String(localized: "Click wallpapers to select them. Shift-click selects a range.") : String(localized: "\(selected.count) selected"))
                .font(.callout.weight(.medium))
            Spacer(minLength: 8)
            Button("Select All") { library.multiSelection = Set(wallpapers.map(\.id)) }
                .disabled(wallpapers.isEmpty)
            Button {
                let makeFavorite = selected.contains { !$0.isFavorite }
                for item in selected where item.isFavorite != makeFavorite { library.toggleFavorite(item) }
            } label: { Label("Favorite", systemImage: "heart") }
                .disabled(selected.isEmpty)
            Menu {
                ForEach(automation.playlists) { playlist in
                    Button(playlist.name) {
                        var updated = playlist
                        updated.wallpaperIDs += selected.map(\.id).filter { !playlist.wallpaperIDs.contains($0) }
                        automation.updatePlaylist(updated)
                    }
                }
                if automation.playlists.isEmpty { Text("Create a playlist on the Playlists page first") }
            } label: { Label("Add to Playlist", systemImage: "text.badge.plus") }
                .fixedSize()
                .disabled(selected.isEmpty)
            Button(role: .destructive) { confirmingBulkDelete = true } label: { Label("Remove", systemImage: "trash") }
                .disabled(!selected.contains { $0.sourceURL != nil })
            Button("Done") { library.multiSelection = nil }
                .buttonStyle(RibbonButtonStyle(compact: true))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassPanel()
        .frame(maxWidth: 760)
    }

    private func deleteSelected() {
        for item in selected where item.sourceURL != nil {
            do { try library.delete(item); engine.removeAssignments(for: item.id) }
            catch { library.operationError = error.localizedDescription }
        }
        library.multiSelection = []
    }

    private var filterHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: AetherTheme.Spacing.l) {
                filterTitle
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                kindPicker
                    .frame(width: 270)
            }
            VStack(alignment: .leading, spacing: AetherTheme.Spacing.m) {
                filterTitle
                kindPicker
                    .frame(maxWidth: 300)
            }
        }
    }

    private var filterTitle: some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherTheme.Spacing.s) {
            if section == .browse {
                Text("All Wallpapers")
                    .font(AetherTheme.Font.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Text("Wallpapers")
                    .font(AetherTheme.Font.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
            }
            Text("\(wallpapers.count)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("\(wallpapers.count) wallpapers"))
            if section == .browse, let problem = library.catalogProblem {
                Text(problem).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var kindPicker: some View {
        HStack(spacing: 10) {
            AetherSegmented("Wallpaper type", selection: $kindFilter, options: KindFilter.allCases) {
                LocalizedStringKey($0.rawValue)
            }
            .fixedSize()
            colorMenu
            filtersMenu
        }
    }

    private var colorMenu: some View {
        Menu {
            Button("Any Color") { colorFilter = nil }
            Divider()
            ForEach(ColorFamily.allCases) { family in
                Button { colorFilter = family } label: {
                    Label { Text(family.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(family.swatch) }
                }
            }
        } label: {
            Image(systemName: "circle.fill")
                .foregroundStyle(colorFilter?.swatch ?? Color.secondary.opacity(0.6))
                .overlay(Circle().strokeBorder(.white.opacity(0.4)))
                .accessibilityLabel(Text("Color filter"))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(colorFilter.map { Text("Color: \($0.title)") } ?? Text("Filter by color"))
        .accessibilityLabel(Text("Color filter"))
        .accessibilityValue(colorFilter.map { Text($0.title) } ?? Text("Any Color"))
    }

    /// Artists with at least one Aether wallpaper, by name.
    private var artists: [String] {
        Set(library.wallpapers.filter { $0.remoteAsset != nil }.map(\.displayAuthor).filter { !$0.isEmpty })
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Mood, size and artist, in one menu next to the colour filter.
    private var filtersMenu: some View {
        Menu {
            Section("Mood") {
                ForEach(WallpaperMood.allCases) { mood in
                    Toggle(isOn: Binding(get: { moodFilter == mood }, set: { moodFilter = $0 ? mood : nil })) {
                        Label(mood.title, systemImage: mood.symbol)
                    }
                }
            }
            Section("Size and Shape") {
                ForEach(ResolutionFilter.allCases) { size in
                    Toggle(size.title, isOn: Binding(get: { resolutionFilter == size }, set: { resolutionFilter = $0 ? size : nil }))
                }
            }
            if !artists.isEmpty {
                Section("Artist") {
                    ForEach(artists, id: \.self) { artist in
                        Toggle(artist, isOn: Binding(get: { artistFilter == artist }, set: { artistFilter = $0 ? artist : nil }))
                    }
                }
            }
            if hasExtraFilters {
                Divider()
                Button("Clear Filters") { clearFilters() }
            }
        } label: {
            // The count shows at a glance that a filter is on, and how many.
            if activeFilterCount > 0 {
                Label(String(localized: "Filters (\(activeFilterCount))"), systemImage: "line.3.horizontal.decrease.circle.fill")
            } else {
                Label("Filters", systemImage: "line.3.horizontal.decrease.circle")
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Filter by mood, size and artist")
    }

    private var emptyMessage: String {
        if section == .library { return "Import an image or video, or drop files into this window." }
        if section == .favorites { return "Add favorites from a wallpaper’s details or its right-click menu." }
        if section == .community && !isFiltering {
            return "Wallpapers from artists appear here once they have been reviewed. Share your own with Submit Your Art."
        }
        return "Try another search or category, or change the color and Filters menus above."
    }
}

/// Invitation for artists at the top of the Community section.
private struct CommunityBanner: View {
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "paintbrush.pointed.fill").font(.title).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text("Are you an artist?").font(.headline)
                Text("Share your 4K stills or animated wallpapers. Every submission is reviewed and credited to you.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            // Artists who already sent work can follow it on their artist page (0.64.10).
            Link("See Your Art", destination: AetherLinks.artistPage)
                .aetherLink()
                .help("Your submissions and how many people download, keep and rate them")
            Link(destination: AetherLinks.submitArt) { Label("Submit Your Art", systemImage: "arrow.up.right") }
                .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct AuthorBanner: View {
    let name: String
    let wallpapers: [Wallpaper]
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.crop.circle.fill").font(.system(size: 34)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline)
                Text("\(wallpapers.count) wallpapers").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if let site = wallpapers.compactMap(\.authorURL).first {
                Link(destination: site) { Label("Artist’s Website", systemImage: "safari") }
                    .help(site.host ?? site.absoluteString)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct FeaturedCard: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    /// 0.64.4: like the other cards, the video plays only while the pointer is over it; playing
    /// a 4K video all the time at the top of Discover kept a decoder and the processor busy.
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: hovering)
            LinearGradient(colors: [.black.opacity(0.78), .black.opacity(0.15), .clear],
                           startPoint: .bottom, endPoint: .top)
            VStack(alignment: .leading, spacing: AetherTheme.Spacing.s) {
                Text("Featured").font(.callout.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                Text(wallpaper.title).font(AetherTheme.Font.heroTitle)
                    .lineLimit(2)
                Text("\(wallpaper.category.localizedBrowsingTitle) · \(wallpaper.displayAuthor) · \(wallpaper.resolution)")
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                Button { library.select(wallpaper) } label: { Text("View Wallpaper") }
                .buttonStyle(RibbonButtonStyle())
                .padding(.top, AetherTheme.Spacing.s)
            }
            .padding(AetherTheme.Spacing.xl)
        }
        .foregroundStyle(.white)
        .frame(height: 280)
        .clipShape(RoundedRectangle(cornerRadius: AetherTheme.Radius.hero, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: AetherTheme.Radius.hero, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .overlay(alignment: .topLeading) {
            WallpaperDownloadButton(wallpaper: wallpaper).padding(AetherTheme.Spacing.m)
        }
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Featured: \(wallpaper.title)"))
    }
}

/// What a card's buttons do. Kept out of the card's inputs, so they don't count as changes.
struct WallpaperCardActions {
    let select: () -> Void
    let quickLook: () -> Void
    let toggleFavorite: () -> Void
    let toggleSelection: () -> Void
}

/// A gallery card. It reads the library, engine and displays and hands plain values to
/// `WallpaperCardContent`, which SwiftUI skips redrawing when those values are unchanged
/// (0.64.9). Before, every change in the library (hovering a card, the start of each scroll, a
/// download step) redrew all cards at once, which showed as small hitches while scrolling.
struct WallpaperCard: View {
    let wallpaper: Wallpaper
    /// The hover preview, observed here rather than through the library (0.65, #49).
    @ObservedObject var focus: PreviewFocus
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager

    var body: some View {
        let id = wallpaper.id
        WallpaperCardContent(
            wallpaper: wallpaper,
            isSelected: library.selection?.id == id,
            isPreviewed: focus.wallpaper?.id == id,
            isAssigned: engine.assignments.values.contains { $0.wallpaperID == id },
            shownOn: displays.displays.filter { engine.assignments[$0.id]?.wallpaperID == id }.map(\.name),
            isNew: library.isNew(wallpaper),
            pickState: library.multiSelection.map { $0.contains(id) },
            actions: WallpaperCardActions(
                select: { [library, wallpaper] in library.select(wallpaper) },
                quickLook: { [library, wallpaper] in library.quickLook = wallpaper },
                toggleFavorite: { [library, wallpaper] in library.toggleFavorite(wallpaper) },
                toggleSelection: { [library] in
                    library.toggleSelection(id, extendingRange: NSEvent.modifierFlags.contains(.shift))
                }
            )
        )
        .equatable()
    }
}

struct WallpaperCardContent: View, Equatable {
    /// One spoken sentence instead of many separate fragments for VoiceOver.
    private var accessibilitySummary: String {
        var parts = [wallpaper.title, wallpaper.kind == .animated ? String(localized: "Animated") : String(localized: "Static"),
                     wallpaper.category.localizedBrowsingTitle, wallpaper.resolution]
        if isAssigned { parts.append(String(localized: "Showing on a display")) }
        if wallpaper.isFavorite { parts.append(String(localized: "Favorite")) }
        if isNew { parts.append(String(localized: "New")) }
        return parts.joined(separator: ", ")
    }

    let wallpaper: Wallpaper
    let isSelected: Bool
    /// The pointer rests on this card, so its video preview may play.
    let isPreviewed: Bool
    let isAssigned: Bool
    /// Names of the displays showing this wallpaper ("Built-in", "Studio Display").
    let shownOn: [String]
    let isNew: Bool
    /// nil when not selecting several; otherwise whether this card is picked.
    let pickState: Bool?
    let actions: WallpaperCardActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    static func == (a: Self, b: Self) -> Bool {
        a.wallpaper == b.wallpaper && a.isSelected == b.isSelected && a.isPreviewed == b.isPreviewed
            && a.isAssigned == b.isAssigned && a.shownOn == b.shownOn && a.isNew == b.isNew && a.pickState == b.pickState
    }

    private var glow: Color { wallpaper.colors.last ?? AetherTheme.violet }

    /// Adds or removes this card from the selection; with Shift, selects the whole range since the last click.
    private func toggleSelection() { actions.toggleSelection() }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .topTrailing) {
                WallpaperMediaView(
                    wallpaper: wallpaper,
                    isPlaybackEnabled: isPreviewed
                )
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: AetherTheme.Radius.card, style: .continuous))
                    .overlay {
                        // Selection is a thin light edge (no blue ring); hover brightens the edge.
                        RoundedRectangle(cornerRadius: AetherTheme.Radius.card, style: .continuous)
                            .strokeBorder(isSelected ? Color.white.opacity(0.85) : Color.primary.opacity(hovering ? 0.2 : 0.08),
                                          lineWidth: isSelected ? 1.5 : 1)
                    }
                    // Aurora: the card glows in its own colours on hover.
                    // Only the hovered card draws a shadow; idle cards stay flat so scrolling is cheap.
                    .shadow(color: hovering && !reduceMotion ? glow.opacity(0.55) : .clear,
                            radius: hovering && !reduceMotion ? 18 : 0, y: hovering && !reduceMotion ? 8 : 0)
                    .overlay(alignment: .bottomLeading) {
                        if !shownOn.isEmpty {
                            HStack(spacing: 6) {
                                Circle().fill(AetherTheme.live).frame(width: 6, height: 6)
                                    .shadow(color: AetherTheme.live, radius: 4)
                                Text("On \(shownOn.joined(separator: ", "))").lineLimit(1)
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(AetherTheme.night.opacity(0.62), in: Capsule())
                            .environment(\.colorScheme, .dark)
                            .foregroundStyle(.white)
                            .padding(9)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if hovering || wallpaper.isFavorite {
                            Button { actions.toggleFavorite() } label: {
                                Image(systemName: wallpaper.isFavorite ? "heart.fill" : "heart")
                                    .foregroundStyle(wallpaper.isFavorite ? AetherTheme.orchid : .white)
                            }
                            .buttonStyle(GlassIconButtonStyle(size: 28))
                            .environment(\.colorScheme, .dark)
                            .padding(9)
                            .help(wallpaper.isFavorite ? "Remove Favorite" : "Add Favorite")
                            .accessibilityLabel(Text(LocalizedStringKey(wallpaper.isFavorite ? "Remove Favorite" : "Add Favorite")))
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        }
                    }
                if let picked = pickState {
                    // While selecting, the corner holds the selection circle instead of the kind badge,
                    // so they never overlap. The circle is a real button with a generous target.
                    Button { toggleSelection() } label: {
                        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(picked ? AetherTheme.orchid : .white)
                            .shadow(radius: 3)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(2)
                    .accessibilityLabel(Text(LocalizedStringKey(picked ? "Deselect" : "Select")))
                } else {
                    AetherBadge(text: wallpaper.kind == .animated ? "Animated" : "Static",
                                systemImage: wallpaper.kind == .animated ? "play.fill" : "photo.fill")
                        .padding(10)
                        .accessibilityHidden(true)
                }
            }
            .scaleEffect(AetherTheme.cardHoverScale(reduceMotion: reduceMotion, hovering: hovering))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: hovering)
            .overlay(alignment: .topLeading) {
                WallpaperDownloadButton(wallpaper: wallpaper).padding(10)
            }
            HStack {
                Text(wallpaper.title).font(.headline)
                    .lineLimit(1).truncationMode(.middle).help(wallpaper.title)
                if isNew {
                    Text("New").font(.caption.bold()).foregroundStyle(AetherTheme.orchid)
                        .accessibilityLabel("Not viewed yet")
                }
            }
            HStack(spacing: 8) {
                Group {
                    if let author = wallpaper.creditedAuthor { Text("By \(author)") } else { Text("Your import") }
                }
                .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                WallpaperRatingSummary(wallpaper: wallpaper, compact: true)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .font(.caption).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text(wallpaper.category.localizedBrowsingTitle)
                    Spacer(minLength: 4)
                    Text(wallpaper.resolution)
                }
                Text("\(wallpaper.category.localizedBrowsingTitle) · \(wallpaper.resolution)")
                    .lineLimit(1).truncationMode(.tail)
            }
            .font(.caption2).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // While the gallery scrolls, cards sliding under the pointer don't light up.
        .onHover { isInside in
            if isInside, ScrollActivity.isScrolling { return }
            hovering = isInside
        }
        .onTapGesture {
            if pickState != nil {
                toggleSelection()
            } else {
                actions.select()
            }
        }
        // Drag onto a display in the sidebar to show it there.
        .draggable(WallpaperDrag.payload(for: wallpaper.id))
        .focusable()
        // Keyboard focus still works; the blue system ring is hidden (owner request).
        .focusEffectDisabled()
        .onKeyPress(.return) { actions.select(); return .handled }
        .onKeyPress(.space) { actions.quickLook(); return .handled }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibilitySummary))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        // Pressing the card with VoiceOver (or any accessibility client) does what a click does.
        // Without this, the combined card took the first inner button's action and applied the
        // wallpaper to the desktop instead of showing its details.
        .accessibilityAction { if pickState != nil { toggleSelection() } else { actions.select() } }
        .accessibilityAction(named: "Show Details") { actions.select() }
        .accessibilityAction(named: wallpaper.isFavorite ? "Remove Favorite" : "Add Favorite") { actions.toggleFavorite() }
    }
}



/// Filter chips under the page title. In the Discover group they switch between all
/// wallpapers, New, Favorites and each category; in Library between your files, History
/// and Studio. They replace the long sidebar list of the classic design.
struct SectionChips: View {
    let section: SidebarSection
    @Binding var sort: String
    @EnvironmentObject private var library: WallpaperLibrary

    private var items: [(String, SidebarSection)] {
        switch section.navGroup {
        case .discover:
            return [(String(localized: "Featured"), .discover), (String(localized: "All"), .browse),
                    (String(localized: "New"), .newContent),
                    (String(localized: "Scenes"), .scenes),
                    (String(localized: "Favorites"), .favorites), (String(localized: "Downloaded"), .downloaded)]
                + WallpaperCategory.browsingCategories.map { ($0.localizedBrowsingTitle, .category($0)) }
        case .library:
            return [(String(localized: "Imports & Downloads"), .library), (String(localized: "History"), .history),
                    (String(localized: "Studio"), .studio)]
        case .community, .automation, .screenSaver:
            return []
        }
    }

    /// Sorting makes sense wherever there is a grid of wallpapers; History keeps its own order.
    private var showsSort: Bool { section.navGroup != .automation && section != .screenSaver && section != .history && section != .studio }
    private var current: LibrarySort { LibrarySort(rawValue: sort) ?? .newest }

    var body: some View {
        if !items.isEmpty || showsSort {
            HStack(spacing: 8) {
                if !items.isEmpty {
                    ChipScrollRow {
                        ForEach(items, id: \.1) { title, target in
                            AuroraChip(title: title, isOn: target == section) { library.navigationRequest = target }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Filters")
                    if items.count > 5 {
                        Menu {
                            ForEach(items, id: \.1) { title, target in
                                Button {
                                    library.navigationRequest = target
                                } label: {
                                    if target == section { Label(title, systemImage: "checkmark") } else { Text(title) }
                                }
                            }
                        } label: {
                            Label("All Categories", systemImage: "square.grid.2x2")
                        }
                        .menuStyle(.button)
                        .buttonStyle(.bordered)
                        .fixedSize()
                        .help("See every category")
                    }
                } else {
                    Spacer(minLength: 0)
                }
                if showsSort {
                    Menu {
                        // An inline picker shows a check mark next to the current order.
                        Picker("Sort", selection: Binding(get: { current }, set: { sort = $0.rawValue })) {
                            ForEach(LibrarySort.allCases) { order in Text(order.title).tag(order) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } label: {
                        Label(String(localized: "Sort: \(current.title)"), systemImage: "arrow.up.arrow.down")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.bordered)
                    .fixedSize()
                    .help("Change the order of the wallpapers")
                }
            }
        }
    }
}


/// The Discover hero: up to five wallpapers that change every eight seconds (paused while
/// the pointer is over it or with Reduce Motion), with dots to pick one.
private struct FeaturedCarousel: View {
    let wallpapers: [Wallpaper]
    @State private var index = 0
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let safe = wallpapers.isEmpty ? 0 : index % wallpapers.count
        ZStack(alignment: .bottomTrailing) {
            if wallpapers.indices.contains(safe) {
                FeaturedCard(wallpaper: wallpapers[safe])
                    .id(wallpapers[safe].id)
                    .transition(.opacity)
            }
            if wallpapers.count > 1 {
                HStack(spacing: 7) {
                    ForEach(wallpapers.indices, id: \.self) { item in
                        Button { withAnimation(.easeInOut(duration: 0.4)) { index = item } } label: {
                            Capsule().fill(.white.opacity(item == safe ? 0.95 : 0.4))
                                .frame(width: item == safe ? 18 : 7, height: 7)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Featured wallpaper \(item + 1)"))
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, .dark)
                .padding(AetherTheme.Spacing.l)
            }
        }
        .onHover { hovering = $0 }
        .task(id: wallpapers.map(\.id)) {
            while !Task.isCancelled, wallpapers.count > 1 {
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled, !hovering, !reduceMotion else { continue }
                withAnimation(.easeInOut(duration: 0.6)) { index = (index + 1) % wallpapers.count }
            }
        }
    }
}

/// A titled horizontal row of cards on Discover.
private struct CollectionRow: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let wallpapers: [Wallpaper]
    var seeAll: (() -> Void)?
    @EnvironmentObject private var library: WallpaperLibrary

    init(title: LocalizedStringKey, subtitle: LocalizedStringKey, wallpapers: [Wallpaper], seeAll: (() -> Void)? = nil) {
        self.title = title; self.subtitle = subtitle; self.wallpapers = wallpapers; self.seeAll = seeAll
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(AetherTheme.Font.sectionTitle)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let seeAll { Button("See All", action: seeAll).buttonStyle(.borderless) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(wallpapers) { wallpaper in
                        WallpaperCard(wallpaper: wallpaper, focus: library.previewFocus)
                            .frame(width: 230)
                            .onHover { if $0 { library.previewedWallpaper = wallpaper } }
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
            }
        }
    }
}

/// Remembers the gallery's last filtered and sorted list with the inputs it was made from. A plain
/// reference kept in `@State`, so storing a list never causes a redraw by itself.
@MainActor
final class GalleryListMemo {
    private var key: String?
    private var list: [Wallpaper] = []

    func list(for key: String) -> [Wallpaper]? { key == self.key ? list : nil }

    func store(_ list: [Wallpaper], for key: String) {
        self.key = key
        self.list = list
    }
}

/// Page-by-page loading for the wallpaper grid (0.65.5). Kept apart from the view so it can be tested.
enum GalleryPaging {
    /// About six rows in a wide window: enough to fill the screen, small enough to open at once.
    static let pageSize = 60

    static func nextCount(after current: Int, total: Int) -> Int {
        min(max(current, 0) + pageSize, max(total, 0))
    }

    /// Index (within the visible cards) of the card whose appearance loads the next page: two rows
    /// before the end, so the next page is ready before the end is reached. Nil when all are shown.
    static func triggerIndex(visible: Int, total: Int, columns: Int) -> Int? {
        guard visible > 0, visible < total else { return nil }
        return max(0, visible - 2 * max(columns, 1))
    }
}
