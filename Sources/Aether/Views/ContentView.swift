import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var system: SystemStateMonitor
    @EnvironmentObject private var launchAtLogin: LaunchAtLoginManager
    @AppStorage("Aether.CompletedOnboarding") private var completedOnboarding = false
    @AppStorage(WhatsNew.lastSeenKey) private var lastSeenVersion = ""
    /// Aether always opens on Discover, on a fresh install and every launch after (owner's
    /// decision, 0.64.9); the page last open is no longer restored.
    @State private var section: SidebarSection = SidebarSection.sessionSection
    @State private var isDropTargeted = false
    @State private var importAfterOnboarding = false
    @Environment(\.openWindow) private var openWindow


    // `body` is built from smaller pieces so the compiler can type-check each one quickly,
    // even on slower Macs. Together they are the same chain of modifiers, in the same order.
    var body: some View {
        withSystemObservers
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

    private var withImporting: some View {
        decoratedLayout
        // Violet instead of the system blue for checkboxes, sliders and selection.
        .tint(AetherTheme.violet)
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
    }

    // Restoring wallpapers, playlists and the rest now starts with the app (AppServices), so it
    // also happens at login when no window opens.
    private var withStartup: some View {
        withImporting
    }

    private var withDisplayObservers: some View {
        withStartup
        .background(WindowAppearance(appearance: preferences.appearance))
        .background(HiddenWindowTitle())
        .background(MainWindowRegistration { openWindow(id: "aether-main") })
        .task {
            await LayoutCaptureRunner.run(library: library, preferences: preferences, engine: engine, displays: displays, system: system) { section = $0 }
        }
    }

    // Power, sleep and display changes are watched by AppServices so they work with the window closed.
    private var withSystemObservers: some View {
        withDisplayObservers
    }

    /// 0.56 additions kept out of `body` so the compiler can type-check it quickly.
    private var decoratedLayout: some View {
        windowLayout
            .overlay(alignment: .top) { TrialBannerView().animation(.spring(duration: 0.35), value: engine.trial) }
            .overlay(alignment: .bottom) { UndoToastView().animation(.spring(duration: 0.35), value: engine.undoNotice) }
            .sheet(isPresented: whatsNewBinding) { WhatsNewView { lastSeenVersion = WhatsNew.currentVersion } }
            .overlay {
                if let item = library.quickLook {
                    QuickLookView(wallpaper: item)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: library.quickLook?.id)
            .alert("Already in Your Library", isPresented: Binding(
                get: { library.notice != nil }, set: { if !$0 { library.notice = nil } }
            )) {
                Button("OK", role: .cancel) { library.notice = nil }
            } message: { Text(library.notice ?? "") }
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
            PreviewBackground(focus: library.previewFocus, usesWallpaperColors: preferences.useWallpaperColors)
                .onChange(of: section) { _, page in SidebarSection.sessionSection = page }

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
                        } else if section == .screenSaver {
                            ScreenSaverPage()
                        } else if section == .studio || section == .history {
                            // Same top as the other Library pages: the page title, then the chips.
                            VStack(alignment: .leading, spacing: 0) {
                                PageHeader(LocalizedStringKey(section.title), subtitle: section.subtitle)
                                    .padding(.horizontal, 28).padding(.top, 20)
                                SectionChips(section: section, sort: .constant(LibrarySort.newest.rawValue))
                                    .padding(.horizontal, 28).padding(.top, 14)
                                if section == .studio { WallpaperStudioView() } else { WallpaperHistoryView() }
                            }
                            .navigationTitle(section.localizedTitle)

                        } else {
                            DiscoverView(section: section)
                        }
                    }
                    .frame(minWidth: min(AppLayout.minimumBrowserWidth, geometry.size.width), maxWidth: .infinity, maxHeight: .infinity)

                    // Aurora: details are always a floating side panel. In a wide window it sits
                    // beside the gallery; in a narrow one it floats over the gallery's right edge.
                    if section.isGallery,
                       AppLayout.showsInlineDetails(detailWidth: geometry.size.width), let wallpaper = library.selection {
                        WallpaperDetailView(wallpaper: wallpaper)
                            .frame(width: 340)
                            .frame(maxHeight: .infinity)
                            .glassPanel()
                            .padding(10)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .trailing) {
                    if completedOnboarding, section.isGallery,
                       !AppLayout.showsInlineDetails(detailWidth: geometry.size.width), let wallpaper = library.selection {
                        WallpaperDetailView(wallpaper: wallpaper)
                            .frame(width: min(340, geometry.size.width - 40))
                            .frame(maxHeight: .infinity)
                            .glassPanel()
                            .shadow(color: .black.opacity(0.35), radius: 30, x: -8)
                            .padding(10)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .animation(.spring(duration: 0.35), value: library.selection?.id)
                .overlay(alignment: .bottom) {
                    if let notice = automation.pauseNotice {
                        PauseNoticeView(notice: notice)
                            .padding(16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.spring(duration: 0.35), value: automation.pauseNotice?.id)
                }
            }
            .background(.clear)
        }
        if library.isImporting || engine.playbackIssue != nil {
            // Status and pause live in the sidebar; this bar appears only for imports and problems.
            PlaybackStatusView(issuesOnly: true)
        }
        }
    }

    @ToolbarContentBuilder
    private var mainToolbar: some ToolbarContent {
            ToolbarItemGroup(placement: .primaryAction) {
                DownloadsToolbarButton()
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Settings (⌘,)")
            }
    }

}

enum SidebarSection: Hashable, Identifiable {
    case discover
    /// Every wallpaper, loaded page by page as you scroll, with search and filters (0.65.5).
    /// Replaces the All Wallpapers grid that used to sit under Discover's rows.
    case browse
    case newContent
    case community
    case author(String)
    case category(WallpaperCategory)
    case favorites
    case downloaded
    case scenes
    case library
    case studio
    case automation
    case screenSaver
    case history

    enum NavGroup { case discover, community, library, automation, screenSaver }

    /// Where every launch starts.
    static let launchSection: SidebarSection = .discover
    /// The page open when the window last closed, for this run only: a reopened window comes back
    /// to it (#45), while a new launch still starts on Discover.
    @MainActor static var sessionSection: SidebarSection = launchSection
    /// The page last open, saved before 0.64.9. No longer written or read.
    static let lastKey = "Aether.LastSection"

    /// Stable key for remembering the last section between launches (authors are not remembered).
    var storageKey: String? {
        switch self {
        case .discover: "discover"
        case .browse: "browse"
        case .newContent: "new"
        case .community: "community"
        case .favorites: "favorites"
        case .downloaded: "downloaded"
        case .scenes: "scenes"
        case .library: "library"
        case .studio: "studio"
        case .automation: "automation"
        case .screenSaver: "screensaver"
        case .history: "history"
        case .category(let category): "category:" + category.rawValue
        case .author: nil
        }
    }

    init?(storageKey: String) {
        switch storageKey {
        case "discover": self = .discover
        case "browse": self = .browse
        case "new": self = .newContent
        case "community": self = .community
        case "favorites": self = .favorites
        case "downloaded": self = .downloaded
        case "scenes": self = .scenes
        case "library": self = .library
        case "studio": self = .studio
        case "automation": self = .automation
        case "screensaver": self = .screenSaver
        case "history": self = .history
        default:
            guard storageKey.hasPrefix("category:"),
                  let category = WallpaperCategory(rawValue: String(storageKey.dropFirst("category:".count))) else { return nil }
            self = .category(category)
        }
    }

    /// Which sidebar destination is lit for this section.
    var navGroup: NavGroup {
        switch self {
        case .discover, .browse, .newContent, .favorites, .downloaded, .scenes, .category: .discover
        case .community, .author: .community
        case .library, .history, .studio: .library
        case .automation: .automation
        case .screenSaver: .screenSaver
        }
    }

    var isGallery: Bool {
        switch self {
        case .discover, .browse, .newContent, .community, .author, .category, .favorites, .downloaded, .scenes, .library: true
        default: false
        }
    }

    var id: String { title }

    /// Title in the user's language for window and navigation chrome.
    var localizedTitle: String { String(localized: String.LocalizationValue(title)) }

    /// Short, section-specific line under the page title.
    var subtitle: LocalizedStringKey {
        switch self {
        case .discover: "Hand-picked wallpapers from Aether"
        case .browse: "Every wallpaper in Aether. Search, filter and sort; more appear as you scroll."
        case .newContent: "The latest wallpapers in Aether. New badges clear once you open a wallpaper."
        case .community: "Made by independent artists and credited to them. Newest first; sort by rating to see what is popular."
        case .author: "Every wallpaper by this artist in Aether"
        case .category: "Aether wallpapers in this category"
        case .favorites: "Wallpapers you have marked with a heart"
        case .downloaded: "Aether wallpapers saved on this Mac for offline use"
        case .scenes: "Scenes from artists and the ones you make in Studio, with their own effects and clock"
        case .library: "Your own images and videos, plus downloaded wallpapers"
        case .studio: "Turn your images and videos into scenes: effects, a clock design, loops, then export or submit"
        case .automation: "Rotate wallpapers with playlists and schedules"
        case .screenSaver: "A screen saver for each display, and when it starts."
        case .history: "Wallpapers you have applied recently"
        }
    }
    var title: String {
        switch self {
        case .discover: "Discover"
        case .browse: "All Wallpapers"
        case .newContent: "New Arrivals"
        case .community: "Community"
        case .author(let name): name
        case .category(let category): category.browsingTitle
        case .favorites: "Favorites"
        case .downloaded: "Downloaded"
        case .scenes: "Scenes"
        case .library: "Library"
        case .studio: "Studio"
        case .automation: "Playlists"
        case .screenSaver: "Screen Saver"
        case .history: "History"
        }
    }
    var icon: String {
        switch self {
        case .discover: "sparkles"
        case .browse: "square.grid.3x3"
        case .newContent: "sparkle"
        case .community: "person.2"
        case .author: "person.crop.square"
        case .category(let category): category.symbol
        case .favorites: "heart"
        case .downloaded: "arrow.down.circle"
        case .scenes: "sparkles.rectangle.stack"
        case .library: "square.stack"
        case .studio: "slider.horizontal.3"
        case .automation: "calendar.badge.clock"
        case .screenSaver: "moon.stars"
        case .history: "clock.arrow.circlepath"
        }
    }
}

/// Aurora sidebar: four destinations, your displays with live mini previews, and the
/// live status with pause at the bottom. New Arrivals, Favorites and categories are chips
/// in the gallery; History and Studio are chips in Library.
private struct Sidebar: View {
    @Binding var selection: SidebarSection
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var system: SystemStateMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // In a short window the pages and displays scroll; the status card stays in place.
            ScrollView {
                navigation.padding(.horizontal, 10).padding(.vertical, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer.padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 10)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 270)
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 9) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 26, height: 26)
                    .accessibilityHidden(true)
                Text("Aether").font(.headline)
            }
            .padding(.horizontal, 8).padding(.bottom, 8)

            SidebarNavButton(title: "Discover", icon: "sparkles", isOn: selection.navGroup == .discover) { selection = .discover }
            SidebarNavButton(title: "Community", icon: "person.2", isOn: selection.navGroup == .community) { selection = .community }
            SidebarNavButton(title: "Library", icon: "square.stack", isOn: selection.navGroup == .library) { selection = .library }
            SidebarNavButton(title: "Playlists", icon: "play.rectangle.on.rectangle", isOn: selection.navGroup == .automation) { selection = .automation }
            SidebarNavButton(title: "Screen Saver", icon: "moon.stars", isOn: selection.navGroup == .screenSaver) { selection = .screenSaver }

            Text("Your displays")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 4)
            VStack(spacing: 2) {
                ForEach(displays.displays) { display in
                    SidebarDisplayRow(display: display) { wallpaper in
                        if !selection.isGallery { selection = .discover }
                        library.select(wallpaper)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 3) {
            SidebarSupportButton()
            Button { library.presentImporter = true } label: {
                Label("Import Wallpaper", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(library.isImporting)
            .accessibilityHint("Choose a local image or video")
            LiveStatusCard()
        }
    }
}

struct SidebarNavButton: View {
    let title: LocalizedStringKey
    let icon: String
    let isOn: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.body.weight(.medium))
                // Long translations shrink a little instead of being cut off (#42: Arabic "Backup & Sync").
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).frame(height: 34)
                .foregroundStyle(isOn ? AetherTheme.onRibbon : (hovering ? Color.primary : Color.secondary))
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isOn ? AnyShapeStyle(AetherTheme.ribbon) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.07 : 0)))
                        .shadow(color: AetherTheme.violet.opacity(isOn ? 0.35 : 0), radius: 10, y: 4)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// A display with a mini preview of what it shows. Clicking it opens that wallpaper.
private struct SidebarDisplayRow: View {
    let display: DisplayProfile
    let open: (Wallpaper) -> Void
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @State private var hovering = false
    @State private var dropTargeted = false

    private var wallpaper: Wallpaper? {
        engine.assignments[display.id].flatMap { library.wallpaper(id: $0.wallpaperID) }
    }

    var body: some View {
        Button { if let wallpaper { open(wallpaper) } } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.08))
                    if let wallpaper {
                        WallpaperMediaView(wallpaper: wallpaper, isPlaybackEnabled: false)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    } else {
                        Image(systemName: display.isPortrait ? "rectangle.portrait" : "display").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 42, height: display.isPortrait ? 34 : 27)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.2)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(display.name).font(.callout).lineLimit(1)
                    Text(wallpaper?.title ?? String(localized: "No wallpaper"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(hovering ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(wallpaper.map { "\(display.name): \($0.title)" } ?? display.name)
        // Drag a wallpaper card here to show it on this display.
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap(WallpaperDrag.id(from:)),
                  let item = library.wallpaper(id: id) else { return false }
            if item.playableURL != nil {
                engine.apply(item, to: display, scalingMode: engine.assignments[display.id]?.scalingMode ?? .fill,
                             displayManager: displays, byUser: true)
            } else {
                Task {
                    if let downloaded = await library.downloadWallpaper(item) {
                        engine.apply(downloaded, to: display, scalingMode: .fill, displayManager: displays, byUser: true)
                    }
                }
            }
            return true
        } isTargeted: { dropTargeted = $0 }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 10).strokeBorder(AetherTheme.ribbon, lineWidth: 2)
            }
        }
    }
}

/// Dragging a card carries "aether-wallpaper:<id>", never a file.
enum WallpaperDrag {
    static let prefix = "aether-wallpaper:"
    static func payload(for id: UUID) -> String { prefix + id.uuidString }
    static func id(from payload: String) -> UUID? {
        guard payload.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(payload.dropFirst(prefix.count)))
    }
}

/// Live status with pause, replacing the old footer row.
private struct LiveStatusCard: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var system: SystemStateMonitor
    @EnvironmentObject private var displays: DisplayManager

    private var paused: Bool { engine.isManuallyPaused || engine.suspensionReason != nil }

    private var text: String {
        if engine.playbackIssue != nil { return String(localized: "Needs attention") }
        if let until = engine.pauseUntil, engine.isManuallyPaused {
            return String(localized: "Paused until \(until.formatted(date: Calendar.current.isDateInToday(until) ? .omitted : .abbreviated, time: .shortened))")
        }
        if engine.isManuallyPaused { return String(localized: "Paused") }
        if let reason = engine.suspensionReason { return String(localized: "Paused for \(reason)") }
        // Only the displays connected now; a disconnected display keeps its assignment (0.65.3).
        let count = engine.connectedAssignments(on: displays.displays).count
        if count == 0 { return String(localized: "No wallpaper running") }
        return count == 1 ? String(localized: "Running on 1 display") : String(localized: "Running on \(count) displays")
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(engine.playbackIssue != nil ? Color.orange : (paused || engine.assignments.isEmpty ? Color.secondary : AetherTheme.live))
                .frame(width: 8, height: 8)
                .shadow(color: paused ? .clear : AetherTheme.live, radius: 5)
            Text(text).font(.caption).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if !engine.assignments.isEmpty {
                Button {
                    engine.isManuallyPaused.toggle()
                    engine.updatePlaybackPolicy(system: system)
                } label: {
                    Image(systemName: engine.isManuallyPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(GlassIconButtonStyle(size: 28))
                .help(engine.isManuallyPaused ? "Resume animation (⌥⌘P)" : "Pause animation (⌥⌘P). Right-click to pause for a while.")
                .accessibilityLabel(Text(LocalizedStringKey(engine.isManuallyPaused ? "Resume animation" : "Pause animation")))
                .contextMenu {
                    ForEach(PauseDuration.allCases) { duration in
                        Button(duration.title) { engine.pause(for: duration, system: system) }
                    }
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
    }
}

/// Support This Art (or a quiet thank-you) at the bottom of the sidebar. Restore lives in Settings.
private struct SidebarSupportButton: View {
    @ObservedObject private var store = PurchaseStore.shared

    var body: some View {
        if store.isWatermarkRemoved {
            Label("Thank you for your support", systemImage: "heart.fill")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.vertical, 4)
        } else {
            Button {
                Task {
                    if store.product == nil { await store.loadProduct() }
                    if store.product != nil { await store.purchase() }
                }
            } label: {
                Group {
                    if store.isBusy { Text("Processing…") }
                    else if let product = store.product { Text("Support This Art · \(product.displayPrice)") }
                    else { Text("Support This Art") }
                }
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(RibbonButtonStyle(compact: true))
            .disabled(store.isBusy)
            .help("One-time purchase to remove the watermark from Aether wallpapers. Restore Purchases is in Settings.")
            .padding(.bottom, 4)
        }
    }
}


/// "Your choice wins": tells the person that a playlist or Time of Day paused because they
/// picked a wallpaper themselves, with a one-click way back.
struct PauseNoticeView: View {
    let notice: AutomationManager.PauseNotice
    @EnvironmentObject private var automation: AutomationManager

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pause.circle.fill").foregroundStyle(AetherTheme.ember).imageScale(.large)
            Text(notice.message).font(.callout).lineLimit(2)
            Spacer(minLength: 8)
            Button("Resume") { automation.resume(displayIDs: notice.displayIDs) }
                .buttonStyle(RibbonButtonStyle(compact: true))
            Button { automation.pauseNotice = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Dismiss")
                .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: 560)
        .glassPanel(radius: 14)
        .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
        .task(id: notice.id) {
            try? await Task.sleep(for: .seconds(12))
            if automation.pauseNotice?.id == notice.id { automation.pauseNotice = nil }
        }
    }
}


/// The window's background in the colors of the wallpaper under the pointer. Observes only the
/// hover preview, so hovering redraws the background and not the whole window (0.65, #49).
private struct PreviewBackground: View {
    @ObservedObject var focus: PreviewFocus
    let usesWallpaperColors: Bool

    var body: some View {
        AetherBackground(palette: usesWallpaperColors
                            ? (focus.wallpaper?.colors ?? [Color.indigo, Color.purple, Color.orange]) : [],
                         animationKey: focus.wallpaper?.id)
    }
}
