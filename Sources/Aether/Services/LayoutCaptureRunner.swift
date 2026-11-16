import AppKit
import AVFoundation
import SwiftUI

/// Explicit CI-only opt-in. Never uses a real library and never runs during normal launches.
@MainActor
enum LayoutCaptureRunner {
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
                let rowHost = NSHostingView(rootView: PlaylistRow(playlist: playlist)
                    .environmentObject(fixtureAutomation).padding(20).frame(width: 400))
                let rowWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 220),
                    styleMask: [.titled, .closable], backing: .buffered, defer: false)
                rowWindow.title = "Compact playlist controls"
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
            let report = try JSONSerialization.data(withJSONObject: ["captures": records,
                "note": "Native render captures require human review. Not a certification of every monitor or scaling mode."], options: [.prettyPrinted])
            try report.write(to: folder.appendingPathComponent("complete.json"), options: .atomic)
        } catch {
            let data = (try? JSONSerialization.data(withJSONObject: ["error": error.localizedDescription])) ?? Data()
            try? data.write(to: folder.appendingPathComponent("failure.json"), options: .atomic)
        }
        NSApp.terminate(nil)
    }


    /// Capture real SwiftUI views, with public sample artwork and no synthetic purchase state.
    private static func captureStoreScreenshots(window: NSWindow, folder: URL,
        library: WallpaperLibrary, preferences: AppPreferences, engine: WallpaperEngine,
        displays: DisplayManager, system: SystemStateMonitor, show: (SidebarSection) -> Void) async throws {
        preferences.appearance = .light
        preferences.useWallpaperColors = false
        preferences.animatePreviews = false
        NSApp.appearance = NSAppearance(named: .aqua)
        window.setContentSize(CGSize(width: 1280, height: 640))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        await library.refreshCatalog()
        let samples = Array(library.wallpapers.filter { $0.kind == .staticImage }.prefix(6))
        var downloaded: [Wallpaper] = []
        for sample in samples {
            if let item = await library.downloadWallpaper(sample) {
                downloaded.append(item)
                library.toggleFavorite(item)
            }
        }
        guard let first = downloaded.first, let source = first.sourceURL else { throw CaptureFailure.bitmap }
        library.selection = nil
        library.previewedWallpaper = library.wallpaper(id: first.id)
        func shot(_ name: String, _ title: String, _ subtitle: String) throws {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            try saveStoreShot(window.contentView?.superview, to: folder.appendingPathComponent(name),
                title: title, subtitle: subtitle)
        }
        show(.discover)
        try await Task.sleep(for: .seconds(3))
        try shot("01-discover.png", "Your desktop. Your atmosphere.", "A native wallpaper engine for Apple Silicon.")
        show(.newContent)
        try await Task.sleep(for: .seconds(3))
        try shot("02-new-arrivals.png", "Find your next atmosphere.", "Browse new artwork, with author credits and community ratings.")
        show(.library)
        try await Task.sleep(for: .seconds(2))
        try shot("03-library.png", "Keep your collection close.", "Downloaded wallpapers, ready for your desktop.")
        show(.favorites)
        try await Task.sleep(for: .seconds(2))
        try shot("04-favorites.png", "A collection that feels like you.", "Keep the artwork you love in one place.")
        show(.discover)
        library.select(library.wallpaper(id: first.id) ?? first)
        try await Task.sleep(for: .seconds(2))
        try shot("05-display-controls.png", "Make every display your own.", "Choose a display, adjust the crop and apply your wallpaper.")
        library.selection = nil
        guard let imported = await library.importWallpaper(from: source) else { throw CaptureFailure.bitmap }
        library.rename(imported, to: first.title)
        show(.studio)
        try await Task.sleep(for: .seconds(2))
        try shot("06-studio.png", "Make it fit your world.", "Inspect and prepare your own imported media.")
        show(.category(first.category))
        try await Task.sleep(for: .seconds(2))
        try shot("07-categories.png", "Explore by mood and category.", "Find the right artwork for the way you work.")
        preferences.appearance = .dark
        NSApp.appearance = NSAppearance(named: .darkAqua)
        show(.discover)
        try await Task.sleep(for: .seconds(2))
        try shot("08-dark-appearance.png", "Beautiful, day or night.", "Choose Light, Dark or your system appearance.")
        preferences.appearance = .light
        NSApp.appearance = NSAppearance(named: .aqua)
        show(.automation)
        try await Task.sleep(for: .seconds(2))
        try shot("09-automation.png", "Let your desktop follow your day.", "Create playlists and configure day and night artwork.")

        let settings = SettingsView()
            .environmentObject(preferences).environmentObject(engine).environmentObject(displays)
            .environmentObject(library).environmentObject(system)
            .environmentObject(LaunchAtLoginManager()).environmentObject(UpdateService())
        let host = NSHostingView(rootView: settings)
        host.frame = NSRect(x: 0, y: 0, width: 680, height: 520)
        let settingsWindow = NSWindow(contentRect: host.frame, styleMask: [.titled, .closable],
                                      backing: .buffered, defer: false)
        settingsWindow.title = "Aether Engine Settings"
        settingsWindow.contentView = host
        settingsWindow.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .seconds(5))
        try saveStoreShot(host, to: folder.appendingPathComponent("10-support.png"),
            title: "Remove Watermark", subtitle: "Aether Engine → Settings → General → Purchase")
        settingsWindow.orderOut(nil)
        let report: [String: Any] = [
            "files": ["01-discover.png", "02-new-arrivals.png", "03-library.png", "04-favorites.png", "05-display-controls.png", "06-studio.png", "07-categories.png", "08-dark-appearance.png", "09-automation.png", "10-support.png"],
            "dimensions": "1280x800",
            "source": "Actual native SwiftUI views from this commit; original R2 artwork only.",
            "purchaseState": PurchaseStore.shared.product == nil ? "Product unavailable on runner; no simulated price or entitlement." : "Real StoreKit product loaded.",
            "note": "Human visual review required before upload. No UI, prices or purchase states are composited."
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted])
            .write(to: folder.appendingPathComponent("store-complete.json"), options: .atomic)
    }

    private static func saveStoreShot(_ view: NSView?, to url: URL, title: String, subtitle: String) throws {
        guard let view else { throw CaptureFailure.windowMissing }
        scroll(view, toBottom: false)
        view.layoutSubtreeIfNeeded()
        guard let capture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CaptureFailure.bitmap }
        view.cacheDisplay(in: view.bounds, to: capture)
        guard let cgImage = capture.cgImage,
              let canvas = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 800,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: canvas) else { throw CaptureFailure.bitmap }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor(calibratedRed: 0.95, green: 0.96, blue: 0.94, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 1280, height: 800).fill()
        let titleStyle: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 34, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.07, green: 0.17, blue: 0.16, alpha: 1)
        ]
        (title as NSString).draw(at: NSPoint(x: 32, y: 738), withAttributes: titleStyle)
        (subtitle as NSString).draw(at: NSPoint(x: 34, y: 704), withAttributes: [
            .font: NSFont.systemFont(ofSize: 16),
            .foregroundColor: NSColor.secondaryLabelColor
        ])
        let image = NSImage(cgImage: cgImage, size: view.bounds.size)
        let scale = min(1216 / view.bounds.width, 664 / view.bounds.height)
        let size = CGSize(width: view.bounds.width * scale, height: view.bounds.height * scale)
        image.draw(in: NSRect(x: (1280 - size.width) / 2, y: 24, width: size.width, height: size.height),
                   from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = canvas.representation(using: .png, properties: [:]) else { throw CaptureFailure.bitmap }
        try png.write(to: url, options: .atomic)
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



