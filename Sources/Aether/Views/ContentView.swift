import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @State private var section: SidebarSection = .discover

    var body: some View {
        NavigationSplitView {
            Sidebar(selection: $section)
        } detail: {
            DiscoverView(section: section)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .fileImporter(
            isPresented: $library.presentImporter,
            allowedContentTypes: [.image, .movie],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                library.importWallpaper(from: url)
            }
        }
        .sheet(item: $library.selection) { wallpaper in
            WallpaperDetailView(wallpaper: wallpaper)
        }
        .alert("Import Failed", isPresented: Binding(
            get: { library.importError != nil },
            set: { if !$0 { library.importError = nil } }
        )) {
            Button("OK", role: .cancel) { library.importError = nil }
        } message: {
            Text(library.importError ?? "The wallpaper could not be imported.")
        }
    }
}

enum SidebarSection: String, CaseIterable, Identifiable {
    case discover, animated, staticWallpapers, favorites, library
    var id: Self { self }
    var title: String {
        switch self {
        case .staticWallpapers: "Static"
        default: rawValue.capitalized
        }
    }
    var icon: String {
        switch self {
        case .discover: "sparkles"
        case .animated: "play.rectangle.fill"
        case .staticWallpapers: "photo.fill"
        case .favorites: "heart.fill"
        case .library: "square.stack.fill"
        }
    }
}

private struct Sidebar: View {
    @Binding var selection: SidebarSection
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        List(selection: $selection) {
            Section("Explore") {
                ForEach([SidebarSection.discover, .animated, .staticWallpapers]) { item in
                    Label(item.title, systemImage: item.icon).tag(item)
                }
            }
            Section("Yours") {
                ForEach([SidebarSection.favorites, .library]) { item in
                    Label(item.title, systemImage: item.icon).tag(item)
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        .safeAreaInset(edge: .bottom) {
            Button { library.presentImporter = true } label: {
                Label("Import Wallpaper", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(18)
        }
    }
}
