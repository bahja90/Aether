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
            if let source = AppResources.url(forResource: "silent-orbit-concept", withExtension: "png", subdirectory: "Wallpapers") {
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
            let routes: [SidebarSection] = [.discover, .studio, .automation, .history, .packs]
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
            let report = try JSONSerialization.data(withJSONObject: ["captures": records,
                "note": "Native render captures require human review. Not a certification of every monitor or scaling mode."], options: [.prettyPrinted])
            try report.write(to: folder.appendingPathComponent("complete.json"), options: .atomic)
        } catch {
            let data = (try? JSONSerialization.data(withJSONObject: ["error": error.localizedDescription])) ?? Data()
            try? data.write(to: folder.appendingPathComponent("failure.json"), options: .atomic)
        }
        NSApp.terminate(nil)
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
