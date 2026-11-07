import SwiftUI

private enum KindFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case animated = "Animated"
    case staticImage = "Static"
    var id: Self { self }
}

struct DiscoverView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var kindFilter: KindFilter = .all
    @AppStorage("Aether.LibrarySort") private var librarySort = LibrarySort.newest.rawValue
    let section: SidebarSection
    private let columns = [GridItem(.adaptive(minimum: 250), spacing: 18)]

    private var wallpapers: [Wallpaper] {
        let filtered = library.filtered.filter { wallpaper in
            let sectionMatches: Bool
            switch section {
            case .discover:
                sectionMatches = true
            case .category(let category):
                sectionMatches = wallpaper.category == category
            case .favorites:
                sectionMatches = wallpaper.isFavorite
            case .library:
                sectionMatches = wallpaper.sourceURL != nil
            case .studio:
                sectionMatches = false
            case .automation:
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
        return section == .library ? (LibrarySort(rawValue: librarySort) ?? .newest).sorted(filtered) : filtered
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if section == .discover, let featured = wallpapers.first ?? Wallpaper.samples.first {
                    FeaturedCard(wallpaper: featured)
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
                    ContentUnavailableView(
                        "No Wallpapers",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text(emptyMessage)
                    )
                    .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(wallpapers) { wallpaper in
                            Button { library.select(wallpaper) } label: {
                                WallpaperCard(wallpaper: wallpaper)
                            }
                                .buttonStyle(.plain)
                                .onHover { hovering in
                                    if hovering { library.previewedWallpaper = wallpaper }
                                }
                                .accessibilityHint("Open wallpaper controls")
                        }
                    }
                }
            }
            .padding(30)
        }
        .navigationTitle(section.title)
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
            Text("Exceptional scenes, optimized for every connected display")
                .foregroundStyle(.secondary)
        }
    }

    private var searchField: some View {
        TextField("Search wallpapers", text: $library.searchText)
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
        section == .library ? "Import an image or video to begin your library." : "Try another category or filter."
    }
}

private struct FeaturedCard: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            WallpaperMediaView(wallpaper: wallpaper, playbackRate: wallpaper.playbackRate)
            LinearGradient(colors: [.black.opacity(0.72), .clear], startPoint: .bottomLeading, endPoint: .topTrailing)
            VStack(alignment: .leading, spacing: 8) {
                Text("FEATURED COLLECTION").font(.caption.bold()).tracking(1.4)
                Text(wallpaper.collection).font(.system(size: 34, weight: .semibold, design: .rounded))
                Text("\(wallpaper.category.rawValue) · \(wallpaper.kind.rawValue) · \(wallpaper.resolution)")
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
    }
}

struct WallpaperCard: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var library: WallpaperLibrary

    private var compatibility: String {
        guard let display = displays.displays.first,
              let variant = wallpaper.bestVariant(for: display) else { return wallpaper.resolution }
        return "\(variant.label) · \(display.classification)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                WallpaperMediaView(
                    wallpaper: wallpaper, playbackRate: wallpaper.playbackRate,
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
            HStack {
                Text(wallpaper.title).font(.headline)
                if wallpaper.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
            }
            HStack {
                Text(wallpaper.category.rawValue).foregroundStyle(.secondary)
                Spacer()
                Text(compatibility).foregroundStyle(.tertiary)
            }
            .font(.caption)
        }
        .contentShape(Rectangle())
    }
}
