import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    let section: SidebarSection
    private let columns = [GridItem(.adaptive(minimum: 250), spacing: 18)]

    private var wallpapers: [Wallpaper] {
        switch section {
        case .animated:
            library.filtered.filter { $0.kind == .animated }
        case .staticWallpapers:
            library.filtered.filter { $0.kind == .staticImage }
        case .favorites:
            library.filtered.filter(\.isFavorite)
        case .library:
            library.filtered.filter { $0.sourceURL != nil }
        case .discover:
            library.filtered
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(section.title).font(.system(size: 32, weight: .bold, design: .rounded))
                        Text("Exceptional scenes for your desktop")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    TextField("Search", text: $library.searchText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                }

                FeaturedCard(wallpaper: wallpapers.first ?? Wallpaper.samples[0])

                HStack {
                    Text("Curated for you").font(.title2.bold())
                    Spacer()
                    Button("View all") { }
                }

                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(wallpapers) { wallpaper in
                        WallpaperCard(wallpaper: wallpaper)
                            .onTapGesture { library.selection = wallpaper }
                    }
                }
            }
            .padding(30)
        }
    }
}

private struct FeaturedCard: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: wallpaper.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [.white.opacity(0.25), .clear], center: .topTrailing, startRadius: 20, endRadius: 400)
            VStack(alignment: .leading, spacing: 8) {
                Text("FEATURED COLLECTION").font(.caption.bold()).tracking(1.4)
                Text(wallpaper.collection).font(.system(size: 34, weight: .semibold, design: .rounded))
                Text("Immersive color. Effortless motion.").foregroundStyle(.white.opacity(0.8))
                Button("Explore") { library.selection = wallpaper }
                    .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(.black)
                    .padding(.top, 8)
            }
            .padding(28)
        }
        .foregroundStyle(.white)
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.15)))
    }
}

struct WallpaperCard: View {
    let wallpaper: Wallpaper

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                WallpaperMediaView(wallpaper: wallpaper, playbackRate: 1)
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                Label(wallpaper.kind.rawValue, systemImage: wallpaper.kind == .animated ? "play.fill" : "photo.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(10)
            }
            Text(wallpaper.title).font(.headline)
            HStack {
                Text(wallpaper.collection).foregroundStyle(.secondary)
                Spacer()
                Text(wallpaper.resolution).foregroundStyle(.tertiary)
            }.font(.caption)
        }
        .contentShape(Rectangle())
    }
}
