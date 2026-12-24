import AppKit
import AVFoundation
import SwiftUI

#if APPSTORE
/// The App Store build contains no capture or test mode: nothing here reacts to environment
/// variables, so reviewers and customers always run the same app. CI captures use the SwiftPM build.
@MainActor
enum LayoutCaptureRunner {
    nonisolated static var isActive: Bool { false }
    nonisolated static var storageDirectory: URL? { nil }
    static func run(library: WallpaperLibrary, preferences: AppPreferences,
                    engine: WallpaperEngine, displays: DisplayManager, system: SystemStateMonitor,
                    show: (SidebarSection) -> Void) async {}
}
#else
/// Explicit CI-only opt-in. Never uses a real library and never runs during normal launches.
@MainActor
enum LayoutCaptureRunner {
    /// True while CI captures layouts or store screenshots; one-time sheets stay hidden.
    nonisolated static var isActive: Bool { ProcessInfo.processInfo.environment["AETHER_LAYOUT_CAPTURE_DIRECTORY"] != nil }

    nonisolated static var storageDirectory: URL? {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AETHER_LAYOUT_CAPTURE_DIRECTORY"] != nil,
              let path = environment["AETHER_TEST_LIBRARY_PATH"] else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
    private static var started = false

    static func run(library: WallpaperLibrary, preferences: AppPreferences,
                    engine: WallpaperEngine, displays: DisplayManager, system: SystemStateMonitor,
                    show: (SidebarSection) -> Void) async {
        guard !started, let fixtureDirectory = storageDirectory,
              let path = ProcessInfo.processInfo.environment["AETHER_LAYOUT_CAPTURE_DIRECTORY"] else { return }
        started = true
        let originalAppearance = preferences.appearance
        defer { preferences.appearance = originalAppearance }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try await Task.sleep(for: .milliseconds(700))
            guard let window = MainWindowCoordinator.shared.registeredWindow else { throw CaptureFailure.windowMissing }
            if ProcessInfo.processInfo.environment["AETHER_STORE_SCREENSHOTS"] == "YES" {
                try await captureStoreScreenshots(window: window, folder: folder, library: library,
                    preferences: preferences, engine: engine, displays: displays, system: system, show: show)
                NSApp.terminate(nil)
                return
            }
            if let first = library.wallpapers.first, let item = await library.downloadWallpaper(first), let source = item.sourceURL {
                _ = await library.importWallpaper(from: source)
            }
            let video = fixtureDirectory.appendingPathComponent("Layout-Video.mp4")
            try await makeVideo(at: video)
            if let item = await library.importWallpaper(from: video) {
                library.rename(item, to: "Very long imported video filename — layout inspection across compact windows and scaled displays")
            }
            // Importing the same picture twice shows a notice; it must not cover the captures.
            library.notice = nil; library.importError = nil; library.operationError = nil
            try await Task.sleep(for: .milliseconds(500))
            library.selection = nil
            let sizes: [CGSize] = [.init(width: 820, height: 560), .init(width: 1024, height: 640),
                                   .init(width: 1440, height: 900), .init(width: 1920, height: 1080)]
            let routes: [SidebarSection] = [.discover, .newContent, .studio, .automation, .history]
            var records: [[String: String]] = []
            for appearance in [AppAppearance.light, .dark] {
                preferences.appearance = appearance
                for size in sizes {
                    window.setContentSize(size)
                    for route in routes {
                        show(route)
                        try await Task.sleep(for: .milliseconds(600))
                        guard let content = window.contentView else { throw CaptureFailure.windowMissing }
                        for bottom in [false, true] {
                            scroll(content, toBottom: bottom)
                            try await Task.sleep(for: .milliseconds(150))
                            content.layoutSubtreeIfNeeded()
                            let name = "\(appearance.rawValue)-\(Int(size.width))x\(Int(size.height))-\(route.id.replacingOccurrences(of: " ", with: "-"))-\(bottom ? "bottom" : "top").png"
                            guard let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { throw CaptureFailure.bitmap }
                            content.cacheDisplay(in: content.bounds, to: bitmap)
                            guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CaptureFailure.bitmap }
                            try png.write(to: folder.appendingPathComponent(name), options: .atomic)
                            records.append(["file": name, "requestedPoints": "\(size.width)x\(size.height)",
                                "actualContentPoints": "\(content.bounds.width)x\(content.bounds.height)"])
                        }
                    }
                }
            }
            // Capture window chrome too: content-only snapshots omit the native toolbar.
            // These targeted views cover the gallery and both inspector presentations.
            for appearance in [AppAppearance.light, .dark] {
                preferences.appearance = appearance
                for width in [820, 1440] {
                    library.selection = nil
                    window.setContentSize(CGSize(width: width, height: 900))
                    show(.library)
                    try await Task.sleep(for: .milliseconds(700))
                    try saveWindowFrame(window, to: folder.appendingPathComponent("\(appearance.rawValue)-\(width)-library-toolbar.png"))
                    show(.newContent)
                    if let item = library.wallpapers.first { library.select(item) }
                    try await Task.sleep(for: .milliseconds(800))
                    try saveWindowFrame(window.sheets.first ?? window,
                        to: folder.appendingPathComponent("\(appearance.rawValue)-\(width)-details.png"))
                    library.selection = nil
                    try await Task.sleep(for: .milliseconds(200))
                }
            }
            // Capture the real playlist editor and each unit, using isolated automation state.
            let fixtureAutomation = AutomationManager(storageDirectory: fixtureDirectory.appendingPathComponent("Automation"))
            fixtureAutomation.createPlaylist(name: "Two-hour playlist — narrow controls", wallpaperIDs: [UUID()], intervalMinutes: 120, shuffles: true)
            if let playlist = fixtureAutomation.playlists.first {
                let rowHost = NSHostingView(rootView: PlaylistCard(playlist: playlist)
                    .environmentObject(fixtureAutomation).environmentObject(library).environmentObject(preferences)
                    .padding(20).frame(width: 400))
                let rowWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 220),
                    styleMask: [.titled, .closable], backing: .buffered, defer: false)
                rowWindow.title = "Playlist card"
                rowWindow.contentView = rowHost
                rowWindow.makeKeyAndOrderFront(nil)
                try await Task.sleep(for: .milliseconds(700))
                try saveWindowFrame(rowWindow, to: folder.appendingPathComponent("playlist-narrow-controls.png"))
                rowWindow.orderOut(nil)
            }
            let playlistView = PlaylistEditorView()
                .environmentObject(fixtureAutomation).environmentObject(library).environmentObject(displays)
            let playlistHost = NSHostingView(rootView: playlistView)
            let playlistWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 580),
                styleMask: [.titled, .closable], backing: .buffered, defer: false)
            playlistWindow.title = "New Playlist"
            playlistWindow.contentView = playlistHost
            playlistWindow.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(700))
            try saveWindowFrame(playlistWindow, to: folder.appendingPathComponent("playlist-number-and-unit.png"))
            playlistWindow.orderOut(nil)
            let unitHost = NSHostingView(rootView: VStack(alignment: .leading, spacing: 20) {
                Text("Wallpaper rotation intervals").font(.headline)
                PlaylistIntervalEditor(minutes: .constant(30), isValid: .constant(true))
                PlaylistIntervalEditor(minutes: .constant(120), isValid: .constant(true))
                PlaylistIntervalEditor(minutes: .constant(2880), isValid: .constant(true))
            }.padding(24).frame(width: 440))
            let unitWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 230),
                styleMask: [.titled, .closable], backing: .buffered, defer: false)
            unitWindow.title = "Rotation units"
            unitWindow.contentView = unitHost
            unitWindow.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(700))
            try saveWindowFrame(unitWindow, to: folder.appendingPathComponent("rotation-unit-controls.png"))
            unitWindow.orderOut(nil)
            let macBooks = try await captureMacBookScreens(window: window, folder: folder, library: library,
                preferences: preferences, show: show)
            let panels = try await capturePanels(folder: folder, automation: fixtureAutomation, library: library,
                preferences: preferences, engine: engine, displays: displays, system: system)
            let report = try JSONSerialization.data(withJSONObject: ["captures": records, "macBooks": macBooks, "panels": panels,
                "note": "Native render captures require human review. Not a certification of every monitor or scaling mode."], options: [.prettyPrinted])
            try report.write(to: folder.appendingPathComponent("complete.json"), options: .atomic)
        } catch {
            let data = (try? JSONSerialization.data(withJSONObject: ["error": error.localizedDescription])) ?? Data()
            try? data.write(to: folder.appendingPathComponent("failure.json"), options: .atomic)
        }
        NSApp.terminate(nil)
    }


    /// MacBook screens in points, from "Larger Text" to "More Space" (System Settings → Displays):
    /// 13-inch and 15-inch Air, Neo, and 14-inch and 16-inch Pro. The two smallest are for a
    /// 13-inch Air with "Show all resolutions" on.
    static let macBookScreens: [CGSize] = [
        .init(width: 960, height: 600), .init(width: 1024, height: 640), .init(width: 1024, height: 666),
        .init(width: 1147, height: 745), .init(width: 1168, height: 755), .init(width: 1204, height: 753),
        .init(width: 1280, height: 832), .init(width: 1470, height: 956), .init(width: 1512, height: 982),
        .init(width: 1710, height: 1112), .init(width: 1728, height: 1117), .init(width: 1800, height: 1169),
        .init(width: 2056, height: 1329)
    ]
    /// What is left between the menu bar (33 with a notch) and a Dock of the usual size (87),
    /// as measured on a 13-inch MacBook Air.
    static func visibleHeight(of screen: CGSize) -> CGFloat { screen.height - 33 - 87 }
    static let mainTitleBar: CGFloat = 52
    static let smallTitleBar: CGFloat = 28

    /// The main window filling each MacBook screen above the Dock: every page, and the details.
    private static func captureMacBookScreens(window: NSWindow, folder: URL, library: WallpaperLibrary,
        preferences: AppPreferences, show: (SidebarSection) -> Void) async throws -> [[String: String]] {
        var records: [[String: String]] = []
        preferences.appearance = .dark
        library.selection = nil
        let routes: [SidebarSection] = [.discover, .browse, .community, .library, .studio, .history, .automation, .screenSaver]
        for screen in macBookScreens {
            // macOS keeps the window inside the connected screen, so the tallest sizes have their
            // real width but this Mac's height.
            window.setFrame(NSRect(x: window.frame.minX, y: window.frame.minY, width: screen.width,
                                   height: visibleHeight(of: screen)), display: true)
            func capture(_ page: String) throws {
                let name = "macbook-\(Int(screen.width))x\(Int(screen.height))-\(page).png"
                try saveWindowFrame(window, to: folder.appendingPathComponent(name))
                let actual = window.frame.size
                records.append(["file": name, "screen": "\(Int(screen.width))x\(Int(screen.height))",
                    "windowWidth": "\(actual.width)", "windowHeight": "\(actual.height)",
                    "screenWidth": "\(screen.width)", "visibleHeight": "\(visibleHeight(of: screen))"])
            }
            for route in routes {
                show(route)
                try await Task.sleep(for: .milliseconds(1300))
                try capture(route.id.replacingOccurrences(of: " ", with: "-"))
            }
            show(.browse)
            try await Task.sleep(for: .milliseconds(700))
            if let item = library.wallpapers.first(where: { $0.sourceURL != nil }) { library.select(item) }
            try await Task.sleep(for: .milliseconds(1500))
            try capture("details")
            library.selection = nil
        }
        return records
    }

    /// Every sheet and fixed-size window, with the height its title bar takes on the screen.
    static func panels(automation: AutomationManager, library: WallpaperLibrary, preferences: AppPreferences,
        engine: WallpaperEngine, displays: DisplayManager, system: SystemStateMonitor) -> [(name: String, titleBar: CGFloat, view: AnyView)] {
        var twilight = DayNightProfile()
        twilight.dawnWallpaperID = library.wallpapers.first?.id
        let playlist = automation.playlists.first?.id ?? UUID()
        let wallpaper = library.wallpapers.first ?? Wallpaper.samples[0]
        var panels: [(String, CGFloat, AnyView)] = [
            ("settings", smallTitleBar, AnyView(SettingsView())),
            ("report-problem", smallTitleBar, AnyView(ReportProblemView())),
            ("measure-performance", smallTitleBar, AnyView(PerformanceCheckView())),
            ("welcome", mainTitleBar, AnyView(OnboardingView(complete: {}, beginImport: {}))),
            ("whats-new", mainTitleBar, AnyView(WhatsNewView {})),
            ("storage", smallTitleBar, AnyView(StorageManagerView())),
            ("new-playlist", mainTitleBar, AnyView(PlaylistEditorView())),
            ("playlist", mainTitleBar, AnyView(PlaylistDetailView(playlistID: playlist))),
            ("add-to-playlist", mainTitleBar, AnyView(AddToPlaylistView(playlistID: playlist))),
            ("time-of-day", mainTitleBar, AnyView(DayNightEditor(profile: twilight))),
            ("paint-effect", mainTitleBar, AnyView(EffectMaskPainter(wallpaper: wallpaper, layer: SceneLayer(kind: .fog)) { _ in })),
            ("app-rule", mainTitleBar, AnyView(AppRuleEditor(rules: DesktopRules(defaults: UserDefaults(suiteName: "LayoutCapture.rules") ?? .standard),
                rule: AppRule(bundleID: "com.apple.calculator", appName: "Calculator", action: .wallpaper))))
        ]
        if let display = displays.displays.first {
            panels.append(("screen-saver-picker", mainTitleBar, AnyView(ScreenSaverPicker(display: display) {})))
        }
        let launchAtLogin = LaunchAtLoginManager()
        return panels.map { name, titleBar, view in
            (name, titleBar, AnyView(view.environmentObject(automation).environmentObject(library)
                .environmentObject(preferences).environmentObject(engine).environmentObject(displays)
                .environmentObject(system).environmentObject(launchAtLogin)))
        }
    }

    private static func capturePanels(folder: URL, automation: AutomationManager, library: WallpaperLibrary,
        preferences: AppPreferences, engine: WallpaperEngine, displays: DisplayManager,
        system: SystemStateMonitor) async throws -> [[String: String]] {
        var records: [[String: String]] = []
        for screen in [macBookScreens[0], macBookScreens[1], CGSize(width: 1470, height: 956)] {
            let visible = visibleHeight(of: screen)
            for panel in panels(automation: automation, library: library, preferences: preferences,
                                engine: engine, displays: displays, system: system) {
                let host = NSHostingView(rootView: panel.view.environment(\.visibleScreenHeight, visible))
                let panelWindow = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                                           styleMask: [.titled, .closable], backing: .buffered, defer: false)
                panelWindow.isReleasedWhenClosed = false
                panelWindow.contentView = host
                panelWindow.makeKeyAndOrderFront(nil)
                try await Task.sleep(for: .milliseconds(700))
                let name = "panel-\(Int(screen.width))x\(Int(screen.height))-\(panel.name).png"
                try saveWindowFrame(panelWindow, to: folder.appendingPathComponent(name))
                records.append(["file": name, "height": "\(host.fittingSize.height + panel.titleBar)", "visibleHeight": "\(visible)"])
                panelWindow.orderOut(nil)
            }
        }
        return records
    }

    /// Capture real SwiftUI views, with public sample artwork and no synthetic purchase state.
    private static func captureStoreScreenshots(window: NSWindow, folder: URL,
        library: WallpaperLibrary, preferences: AppPreferences, engine: WallpaperEngine,
        displays: DisplayManager, system: SystemStateMonitor, show: (SidebarSection) -> Void) async throws {
        preferences.appearance = .dark
        preferences.useWallpaperColors = true
        preferences.animatePreviews = false
        NSApp.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(CGSize(width: 1360, height: 765))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // Screenshots may only show art Aether holds the rights to (guideline 2.3.9), so the
        // labelled fan art is left out of the pictures; the app itself keeps it.
        for _ in 0..<20 where library.isRefreshingCatalog { try await Task.sleep(for: .milliseconds(500)) }
        var (manifest, _) = try await RemoteWallpaperCatalog.fetch()
        manifest.wallpapers.removeAll { $0.fanArt != nil || $0.category == .game }
        try library.acceptCatalog(JSONEncoder().encode(manifest))
        library.selection = nil
        library.previewedWallpaper = library.wallpapers.first
        let art = library.wallpapers
        // Without "Paused for battery power" on a MacBook, and with the flat preview: the 3D one is
        // drawn by Metal, which a view snapshot records as black. Both go back afterwards.
        let batteryPause = engine.pauseOnBattery, living = engine.livingScene, idleScreen = engine.idleScreen
        engine.pauseOnBattery = false
        engine.updatePlaybackPolicy(system: system)
        var flat = living
        flat.depthEnabled = false
        engine.setLivingScene(flat, library: library, displayManager: displays)
        defer {
            engine.pauseOnBattery = batteryPause
            engine.setLivingScene(living, library: library, displayManager: displays)
            engine.idleScreen = idleScreen
        }

        func shot(_ file: String, _ section: SidebarSection, _ title: String, _ subtitle: String, wait: Double = 6) async throws {
            show(section)
            try await Task.sleep(for: .seconds(wait))
            try saveStoreShot(window.contentView, to: folder.appendingPathComponent(file), title: title, subtitle: subtitle)
        }
        try await shot("01-discover.jpg", .discover, "Living wallpapers for your Mac",
                       "Still and animated art, picked by hand.", wait: 10)
        try await shot("02-all-wallpapers.jpg", .browse, "Find the one that fits",
                       "Search and filter by type, color, mood and size.")

        guard let first = art.first(where: { $0.kind == .staticImage }),
              let item = await library.downloadWallpaper(first) else { throw CaptureFailure.bitmap }
        library.select(item)
        try await shot("03-details.jpg", .browse, "Every display, its own wallpaper",
                       "Choose a display, adjust the crop, and add effects or a clock.")
        library.selection = nil
        try await shot("04-studio.jpg", .studio, "Make it yours",
                       "Bring your own pictures and videos into Studio.")
        let automation = AppServices.shared.automation
        // Playlists only show downloaded wallpapers.
        let stills = art.filter { $0.kind == .staticImage }
        let morning = stills.prefix(3), evening = stills.suffix(3)
        for wallpaper in morning + evening where library.wallpaper(id: wallpaper.id)?.playableURL == nil {
            guard await library.downloadWallpaper(wallpaper) != nil else { throw CaptureFailure.bitmap }
        }
        automation.createPlaylist(name: "Calm mornings", wallpaperIDs: morning.map(\.id), intervalMinutes: 30, shuffles: true)
        automation.createPlaylist(name: "After dark", wallpaperIDs: evening.map(\.id), intervalMinutes: 120, shuffles: false)
        try await shot("05-playlists.jpg", .automation, "Wallpapers that change with your day",
                       "Rotate by timer, time of day or Focus.")
        // Chosen but not switched on: it must not start on the Mac that takes the pictures.
        for display in displays.displays { engine.idleScreen.setScreenSaver(first.id, for: display.id) }
        try await shot("06-screen-saver.jpg", .screenSaver, "Beautiful when you step away",
                       "Pick a screen saver for each display.")

        let settings = SettingsView()
            .environmentObject(preferences).environmentObject(engine).environmentObject(displays)
            .environmentObject(library).environmentObject(system)
            .environmentObject(LaunchAtLoginManager()).environmentObject(automation)
        let host = NSHostingView(rootView: settings)
        host.frame = NSRect(x: 0, y: 0, width: 820, height: 600)
        let settingsWindow = NSWindow(contentRect: host.frame, styleMask: [.titled, .closable],
                                      backing: .buffered, defer: false)
        settingsWindow.title = "Aether Engine Settings"
        settingsWindow.contentView = host
        settingsWindow.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .seconds(5))
        hideBlurredLayers(in: host.layer)
        try saveStoreShot(host, to: folder.appendingPathComponent("07-purchase-review.jpg"),
            title: "Support This Art", subtitle: "Aether Engine → Settings → General → Support This Art", toBottom: true)
        settingsWindow.orderOut(nil)
        let report: [String: Any] = [
            "files": ["01-discover.jpg", "02-all-wallpapers.jpg", "03-details.jpg", "04-studio.jpg",
                      "05-playlists.jpg", "06-screen-saver.jpg", "07-purchase-review.jpg"],
            "dimensions": "2880x1800",
            "source": "Actual native SwiftUI views from this commit; original R2 artwork only.",
            "purchaseState": PurchaseStore.shared.product == nil ? "Product unavailable on runner; no simulated price or entitlement." : "Real StoreKit product loaded.",
            "note": "Human visual review required before upload. No UI, prices or purchase states are composited."
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted])
            .write(to: folder.appendingPathComponent("store-complete.json"), options: .atomic)
    }

    /// A view snapshot draws blurred shapes with hard edges; the soft glow behind Settings is left out instead.
    private static func hideBlurredLayers(in layer: CALayer?) {
        guard let layer else { return }
        if !(layer.filters ?? []).isEmpty { layer.isHidden = true }
        layer.sublayers?.forEach { hideBlurredLayers(in: $0) }
    }

    private static func saveStoreShot(_ view: NSView?, to url: URL, title: String, subtitle: String, toBottom: Bool = false) throws {
        guard let view else { throw CaptureFailure.windowMissing }
        scroll(view, toBottom: toBottom)
        view.layoutSubtreeIfNeeded()
        guard let capture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CaptureFailure.bitmap }
        view.cacheDisplay(in: view.bounds, to: capture)
        // 2880 × 1800 pixels, drawn in 1440 × 900 points, without transparency (App Store Connect).
        guard let cgImage = capture.cgImage,
              let canvas = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2880, pixelsHigh: 1800,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw CaptureFailure.bitmap }
        canvas.size = NSSize(width: 1440, height: 900)
        guard let context = NSGraphicsContext(bitmapImageRep: canvas) else { throw CaptureFailure.bitmap }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSGradient(colors: [NSColor(calibratedRed: 0.10, green: 0.07, blue: 0.20, alpha: 1),
                            NSColor(calibratedRed: 0.24, green: 0.12, blue: 0.36, alpha: 1)])?
            .draw(in: NSRect(x: 0, y: 0, width: 1440, height: 900), angle: 60)
        func centered(_ text: String, y: CGFloat, font: NSFont, color: NSColor) {
            let line = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
            line.draw(at: NSPoint(x: (1440 - line.size().width) / 2, y: y))
        }
        centered(title, y: 824, font: .systemFont(ofSize: 38, weight: .semibold), color: .white)
        centered(subtitle, y: 790, font: .systemFont(ofSize: 18), color: NSColor(white: 1, alpha: 0.78))
        let image = NSImage(cgImage: cgImage, size: view.bounds.size)
        let scale = min(1340 / view.bounds.width, 740 / view.bounds.height)
        let size = CGSize(width: view.bounds.width * scale, height: view.bounds.height * scale)
        let frame = NSRect(x: (1440 - size.width) / 2, y: 30, width: size.width, height: size.height)
        let outline = NSBezierPath(roundedRect: frame, xRadius: 12, yRadius: 12)
        NSColor(calibratedRed: 0.09, green: 0.08, blue: 0.13, alpha: 1).setFill()
        outline.fill()
        outline.addClip()
        image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let jpeg = canvas.representation(using: .jpeg, properties: [.compressionFactor: 0.95]) else { throw CaptureFailure.bitmap }
        try jpeg.write(to: url, options: .atomic)
    }

    private static func saveWindowFrame(_ window: NSWindow, to url: URL) throws {
        guard let view = window.contentView?.superview,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CaptureFailure.bitmap }
        view.layoutSubtreeIfNeeded()
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CaptureFailure.bitmap }
        try png.write(to: url, options: .atomic)
    }

    private static func scroll(_ view: NSView, toBottom: Bool) {
        if let scroll = view as? NSScrollView, let document = scroll.documentView {
            let y = toBottom ? max(0, document.bounds.height - scroll.contentView.bounds.height) : 0
            scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        for child in view.subviews { self.scroll(child, toBottom: toBottom) }
    }

    private static func makeVideo(at url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 360
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
            sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB])
        writer.add(input)
        guard writer.startWriting() else { throw CaptureFailure.video }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<60 {
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw CaptureFailure.video }
                try await Task.sleep(for: .milliseconds(5))
            }
            var buffer: CVPixelBuffer?
            guard CVPixelBufferCreate(kCFAllocatorDefault, 640, 360, kCVPixelFormatType_32ARGB,
                [kCVPixelBufferCGImageCompatibilityKey as String: true, kCVPixelBufferCGBitmapContextCompatibilityKey as String: true] as CFDictionary,
                &buffer) == kCVReturnSuccess, let buffer else { throw CaptureFailure.video }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let address = CVPixelBufferGetBaseAddress(buffer) {
                memset(address, Int32(40 + frame), CVPixelBufferGetDataSize(buffer))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)) else { throw CaptureFailure.video }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw CaptureFailure.video }
    }
}

private enum CaptureFailure: Error { case windowMissing, bitmap, video }



#endif
