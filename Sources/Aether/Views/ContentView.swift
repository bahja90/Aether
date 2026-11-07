import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var system: SystemStateMonitor
    @AppStorage("Aether.CompletedOnboarding") private var completedOnboarding = false
    @State private var section: SidebarSection = .discover
    @State private var didRestore = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    private var palette: [Color] {
        guard preferences.useWallpaperColors else { return [Color(nsColor: .windowBackgroundColor)] }
        return library.previewedWallpaper?.colors ?? [Color.indigo, Color.purple, Color.orange]
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: palette.map { $0.opacity(0.28) } + [Color(nsColor: .windowBackgroundColor)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.55), value: library.previewedWallpaper?.id)

            NavigationSplitView {
                Sidebar(selection: $section)
            } detail: {
                GeometryReader { geometry in
                HSplitView {
                    Group {
                        if section == .automation {
                            AutomationView()
                        } else if section == .studio {
                            WallpaperStudioView()
                        } else {
                            DiscoverView(section: section)
                        }
                    }
                    .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)

                    if section != .studio, section != .automation,
                       geometry.size.width >= 940, let wallpaper = library.selection {
                        WallpaperDetailView(wallpaper: wallpaper)
                            .frame(minWidth: 320, idealWidth: 360, maxWidth: 440, maxHeight: .infinity)
                            .background(.regularMaterial)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .sheet(isPresented: Binding(
                    get: { completedOnboarding && section != .studio && section != .automation
                        && geometry.size.width < 940 && library.selection != nil },
                    set: { if !$0 { library.selection = nil } }
                )) {
                    if let wallpaper = library.selection {
                        WallpaperDetailView(wallpaper: wallpaper)
                            .frame(width: 420, height: 580)
                    }
                }
                }
            }
            .background(.clear)
        }
        .fileImporter(
            isPresented: $library.presentImporter,
            allowedContentTypes: [.image, .movie],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                Task { await library.importWallpaper(from: url) }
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
            engine.setSceneFrameLimit(preferences.sceneFPS)
            system.bindPlaybackPolicy(to: engine)
            guard engine.prepareSession(restoreSaved: preferences.restoreOnLaunch) else { return }
            if preferences.restoreOnLaunch {
                engine.restoreAssignments(library: library, displayManager: displays)
            }
            engine.updatePlaybackPolicy(system: system)
            automation.start(library: library, engine: engine, displayManager: displays)
            automation.tick(library: library, engine: engine, displayManager: displays)
        }
        .onChange(of: displays.displays) { _, _ in
            engine.reconcileDisplays(library: library, displayManager: displays)
        }
        .onChange(of: preferences.sceneFPS) { _, fps in engine.setSceneFrameLimit(fps) }
        .safeAreaInset(edge: .bottom, spacing: 0) { PlaybackStatusView() }
        .background(WindowAppearance(appearance: preferences.appearance))
        .background(MainWindowRegistration { openWindow(id: "aether-main") })
        .onChange(of: system.isLowPowerModeEnabled) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .onChange(of: system.isReduceMotionEnabled) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .onChange(of: system.isThermallyConstrained) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .onChange(of: system.isDisplaySleeping) { _, sleeping in
            if !sleeping {
                displays.refresh()
                engine.reconcileDisplays(library: library, displayManager: displays)
            }
            engine.updatePlaybackPolicy(system: system)
        }
        .onChange(of: system.isOnBattery) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .onChange(of: system.hasFullScreenForegroundApp) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .onChange(of: engine.pauseOnBattery) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .onChange(of: engine.pauseForFullScreenApps) { _, _ in engine.updatePlaybackPolicy(system: system) }
        .sheet(isPresented: Binding(
            get: { !completedOnboarding },
            set: { if !$0 { completedOnboarding = true } }
        )) {
            OnboardingView { completedOnboarding = true }
        }
    }
}

enum SidebarSection: Hashable, Identifiable {
    case discover
    case category(WallpaperCategory)
    case favorites
    case library
    case studio
    case automation

    var id: String { title }
    var title: String {
        switch self {
        case .discover: "Discover"
        case .category(let category): category.rawValue
        case .favorites: "Favorites"
        case .library: "My Library"
        case .studio: "Wallpaper Studio"
        case .automation: "Automation"
        }
    }
    var icon: String {
        switch self {
        case .discover: "sparkles"
        case .category(let category): category.symbol
        case .favorites: "heart"
        case .library: "square.stack"
        case .studio: "slider.horizontal.3"
        case .automation: "calendar.badge.clock"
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
                Label("Wallpaper Studio", systemImage: "slider.horizontal.3").tag(SidebarSection.studio)
                Label("Automation", systemImage: "calendar.badge.clock").tag(SidebarSection.automation)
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
