import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @State private var section: SidebarSection = .discover
    @State private var didRestore = false

    private var palette: [Color] {
        library.previewedWallpaper?.colors ?? [Color.indigo, Color.purple, Color.orange]
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: palette.map { $0.opacity(0.28) } + [Color(nsColor: .windowBackgroundColor)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.55), value: library.previewedWallpaper?.id)

            NavigationSplitView {
                Sidebar(selection: $section)
            } detail: {
                DiscoverView(section: section)
            }
            .background(.clear)
        }
        .fileImporter(
            isPresented: $library.presentImporter,
            allowedContentTypes: [.image, .movie],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                library.importWallpaper(from: url)
            }
        }
        .inspector(isPresented: Binding(
            get: { library.selection != nil },
            set: { if !$0 { library.selection = nil } }
        )) {
            if let wallpaper = library.selection {
                WallpaperDetailView(wallpaper: wallpaper)
                    .inspectorColumnWidth(min: 320, ideal: 360, max: 440)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { library.presentImporter = true } label: {
                    Label("Import Wallpaper", systemImage: "square.and.arrow.down")
                }
                .help("Import an image or video (⌘O)")
            }
        }
        .alert("Import Failed", isPresented: Binding(
            get: { library.importError != nil },
            set: { if !$0 { library.importError = nil } }
        )) {
            Button("OK", role: .cancel) { library.importError = nil }
        } message: {
            Text(library.importError ?? "The wallpaper could not be imported.")
        }
        .task {
            guard !didRestore else { return }
            didRestore = true
            engine.restoreAssignments(library: library, displayManager: displays)
        }
        .onChange(of: displays.displays) { _, _ in
            engine.reconcileDisplays(library: library, displayManager: displays)
        }
    }
}

enum SidebarSection: Hashable, Identifiable {
    case discover
    case category(WallpaperCategory)
    case favorites
    case library

    var id: String { title }
    var title: String {
        switch self {
        case .discover: "Discover"
        case .category(let category): category.rawValue
        case .favorites: "Favorites"
        case .library: "My Library"
        }
    }
    var icon: String {
        switch self {
        case .discover: "sparkles"
        case .category(let category): category.symbol
        case .favorites: "heart"
        case .library: "square.stack"
        }
    }
}

private struct Sidebar: View {
    @Binding var selection: SidebarSection
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        List(selection: $selection) {
            Section("Explore") {
                Label("Discover", systemImage: "sparkles").tag(SidebarSection.discover)
                ForEach(WallpaperCategory.allCases.filter { $0 != .other }) { category in
                    Label(category.rawValue, systemImage: category.symbol)
                        .tag(SidebarSection.category(category))
                }
            }
            Section("Yours") {
                Label("Favorites", systemImage: "heart").tag(SidebarSection.favorites)
                Label("My Library", systemImage: "square.stack").tag(SidebarSection.library)
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 270)
        .safeAreaInset(edge: .bottom) {
            Button { library.presentImporter = true } label: {
                Label("Import Wallpaper", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(16)
            .accessibilityHint("Choose a local image or video")
        }
    }
}
