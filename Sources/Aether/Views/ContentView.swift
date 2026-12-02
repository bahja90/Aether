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
    @AppStorage(WhatsNew.lastSeenKey) private var lastSeenVersion = ""
    @State private var section: SidebarSection = .discover
    @State private var didRestore = false
    @State private var isDropTargeted = false
    @State private var importAfterOnboarding = false
    @Environment(\.openWindow) private var openWindow

    private var palette: [Color] {
        guard preferences.useWallpaperColors else { return [] }
        return library.previewedWallpaper?.colors ?? [Color.indigo, Color.purple, Color.orange]
    }

    var body: some View {
        decoratedLayout
        .toolbar { mainToolbar }
        .toolbarBackground(.visible, for: .windowToolbar)
        .fileImporter(
            isPresented: $library.presentImporter,
            allowedContentTypes: [.image, .movie, .data],
            allowsMultipleSelection: true
        ) { result in
            if case let .success(urls) = result {
                Task { for url in urls { await library.importWallpaper(from: url) } }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard completedOnboarding, !library.isImporting, !urls.isEmpty, urls.allSatisfy(\.isFileURL) else { return false }
            Task { for url in urls { await library.importWallpaper(from: url) } }
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12).stroke(Color.accentColor, lineWidth: 3)
                    .padding(6).allowsHitTesting(false)
            }
        }
        .alert("Aether Engine Needs Attention", isPresented: Binding(
            get: { library.importError != nil || library.operationError != nil },
            set: { if !$0 { library.importError = nil; library.operationError = nil } }
        )) {
            Button("OK", role: .cancel) { library.importError = nil; library.operationError = nil }
        } message: {
            Text(library.importError ?? library.operationError ?? "The operation could not be completed.")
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
        .task {
            await library.refreshCatalog()
            await CommunityStore.shared.recordActiveDay()
        }
        .onChange(of: displays.displays) { _, _ in
            engine.reconcileDisplays(library: library, displayManager: displays)
        }
        .onChange(of: preferences.sceneFPS) { _, fps in engine.setSceneFrameLimit(fps) }
        .background(WindowAppearance(appearance: preferences.appearance))
        .background(MainWindowRegistration { openWindow(id: "aether-main") })
        .task {
            await LayoutCaptureRunner.run(library: library, preferences: preferences, engine: engine, displays: displays, system: system) { section = $0 }
        }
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
        ), onDismiss: {
            if importAfterOnboarding {
                importAfterOnboarding = false
                library.presentImporter = true
            }
        }) {
            OnboardingView(complete: { lastSeenVersion = WhatsNew.currentVersion; completedOnboarding = true }, beginImport: {
                importAfterOnboarding = true
                lastSeenVersion = WhatsNew.currentVersion
                completedOnboarding = true
            })
        }
    }
    /// 0.56 additions kept out of `body` so the compiler can type-check it quickly.
    private var decoratedLayout: some View {
        windowLayout
            .overlay(alignment: .top) { TrialBannerView().animation(.spring(duration: 0.35), value: engine.trial) }
            .overlay(alignment: .bottom) { UndoToastView().animation(.spring(duration: 0.35), value: engine.undoNotice) }
            .onChange(of: library.newlyArrived.map(\.id)) { _, _ in
                NotificationService.shared.announceArrivals(library.newlyArrived)
            }
            .task {
                // Keep Discover current while Aether runs for days; the manifest is small.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(6 * 3600))
                    if !Task.isCancelled { await library.refreshCatalog() }
                }
            }
            .sheet(isPresented: whatsNewBinding) { WhatsNewView { lastSeenVersion = WhatsNew.currentVersion } }
    }

    private var whatsNewBinding: Binding<Bool> {
        Binding(
            get: { WhatsNew.shouldShow(lastSeen: lastSeenVersion, current: WhatsNew.currentVersion,
                                       completedOnboarding: completedOnboarding) && !LayoutCaptureRunner.isActive },
            set: { if !$0 { lastSeenVersion = WhatsNew.currentVersion } }
        )
    }

    private var windowLayout: some View {
        VStack(spacing: 0) {
        ZStack {
            AetherBackground(palette: palette, animationKey: library.previewedWallpaper?.id)

            NavigationSplitView {
                Sidebar(selection: $section)
                    .onChange(of: library.navigationRequest) { _, request in
                        if let request { section = request; library.navigationRequest = nil }
                    }
            } detail: {
                GeometryReader { geometry in
                HStack(spacing: 0) {
                    Group {
                        if section == .automation {
                            AutomationView()
                        } else if section == .studio {
                            WallpaperStudioView()
                        } else if section == .history {
                            WallpaperHistoryView()

                        } else {
                            DiscoverView(section: section)
                        }
                    }
                    .frame(minWidth: min(AppLayout.minimumBrowserWidth, geometry.size.width), maxWidth: .infinity, maxHeight: .infinity)

                    if section.isGallery,
                       AppLayout.showsInlineDetails(detailWidth: geometry.size.width), let wallpaper = library.selection {
                        Divider()
                        WallpaperDetailView(wallpaper: wallpaper)
                            .frame(width: 360)
                            .frame(maxHeight: .infinity)
                            .background(.regularMaterial)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .sheet(isPresented: Binding(
                    get: { completedOnboarding && section.isGallery
                        && !AppLayout.showsInlineDetails(detailWidth: geometry.size.width) && library.selection != nil },
                    set: { if !$0 { library.selection = nil } }
                )) {
                    if let wallpaper = library.selection {
                        WallpaperDetailView(wallpaper: wallpaper)
                            .frame(width: 420, height: AppLayout.detailsSheetHeight(availableHeight: geometry.size.height))
                    }
                }
                }
            }
            .background(.clear)
        }
        PlaybackStatusView()
        }
    }

    @ToolbarContentBuilder
    private var mainToolbar: some ToolbarContent {
            ToolbarItemGroup(placement: .primaryAction) {
                DownloadsToolbarButton()
                Button { Task { await library.refreshCatalog() } } label: {
                    Label("Refresh Library", systemImage: "arrow.clockwise")
                }
                .disabled(library.isRefreshingCatalog)
                .help("Refresh the published wallpaper catalog")
            }
    }

}

enum SidebarSection: Hashable, Identifiable {
    case discover
    case newContent
    case community
    case author(String)
    case category(WallpaperCategory)
    case favorites
    case library
    case studio
    case automation
    case history

    var isGallery: Bool {
        switch self {
        case .discover, .newContent, .community, .author, .category, .favorites, .library: true
        default: false
        }
    }

    var id: String { title }

    /// Title in the user's language for window and navigation chrome.
    var localizedTitle: String { String(localized: String.LocalizationValue(title)) }

    /// Short, section-specific line under the page title.
    var subtitle: LocalizedStringKey {
        switch self {
        case .discover: "Hand-picked wallpapers from the Aether catalog"
        case .newContent: "The latest additions to the catalog. New badges clear once you open a wallpaper."
        case .community: "Made by independent artists and credited to them. Newest first; sort by rating to see what is popular."
        case .author: "Every wallpaper by this artist in the Aether catalog"
        case .category: "Wallpapers from the Aether catalog in this category"
        case .favorites: "Wallpapers you have marked with a heart"
        case .library: "Your own images and videos, plus downloaded wallpapers"
        case .studio: "Prepare imported media for your displays"
        case .automation: "Rotate wallpapers with playlists and schedules"
        case .history: "Wallpapers you have applied recently"
        }
    }
    var title: String {
        switch self {
        case .discover: "Discover"
        case .newContent: "New Arrivals"
        case .community: "Community"
        case .author(let name): name
        case .category(let category): category.browsingTitle
        case .favorites: "Favorites"
        case .library: "My Library"
        case .studio: "Wallpaper Studio"
        case .automation: "Automation"
        case .history: "History"
        }
    }
    var icon: String {
        switch self {
        case .discover: "sparkles"
        case .newContent: "sparkle"
        case .community: "person.2"
        case .author: "person.crop.square"
        case .category(let category): category.symbol
        case .favorites: "heart"
        case .library: "square.stack"
        case .studio: "slider.horizontal.3"
        case .automation: "calendar.badge.clock"
        case .history: "clock.arrow.circlepath"
        }
    }
}

private struct Sidebar: View {
    @Binding var selection: SidebarSection
    @EnvironmentObject private var library: WallpaperLibrary

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                Section("Explore") {
                    Label("Discover", systemImage: "sparkles").tag(SidebarSection.discover)
                    Label("New Arrivals", systemImage: "sparkle").tag(SidebarSection.newContent)
                    Label("Community", systemImage: "person.2").tag(SidebarSection.community)
                }
                Section("Yours") {
                    Label("Favorites", systemImage: "heart").tag(SidebarSection.favorites)
                    Label("My Library", systemImage: "square.stack").tag(SidebarSection.library)
                    Label("History", systemImage: "clock.arrow.circlepath").tag(SidebarSection.history)
                    Label("Wallpaper Studio", systemImage: "slider.horizontal.3").tag(SidebarSection.studio)
                    Label("Automation", systemImage: "calendar.badge.clock").tag(SidebarSection.automation)
                }
                Section("Categories") {
                    ForEach(WallpaperCategory.browsingCategories) { category in
                        Label(category.localizedBrowsingTitle, systemImage: category.symbol)
                            .tag(SidebarSection.category(category))
                    }
                }
            }
            .listStyle(.sidebar)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            Button { library.presentImporter = true } label: {
                Label("Import Wallpaper", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(16)
            .background(.regularMaterial)
            .disabled(library.isImporting)
            .accessibilityHint("Choose a local image or video")
        }
        .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 270)
    }
}



