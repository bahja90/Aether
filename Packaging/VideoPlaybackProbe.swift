import AppKit
import AVFoundation

@main
struct VideoPlaybackProbe {
    @MainActor
    static func main() async throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        NSApp.finishLaunching()
        let source = URL(fileURLWithPath: CommandLine.arguments[1])
        let asset = AVURLAsset(url: source)
        print("OS", ProcessInfo.processInfo.operatingSystemVersionString)
        print("SOURCE", source.lastPathComponent, "playable", try await asset.load(.isPlayable), "duration", try await asset.load(.duration).seconds)
        for track in try await asset.loadTracks(withMediaType: .video) {
            print("TRACK", "enabled", try await track.load(.isEnabled), "size", try await track.load(.naturalSize), "fps", try await track.load(.nominalFrameRate))
        }
        do {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            let image = try await generator.image(at: .zero).image
            print("POSTER", image.width, image.height)
        } catch { print("POSTER_ERROR", error as NSError) }
        await original("original-balanced", source, limited: true)
        await original("original-unlimited", source, limited: false)
        await plain("plain-player", source)
        let converted = source.deletingLastPathComponent().appendingPathComponent("sakura-native-h264.mp4")
        if !CommandLine.arguments.contains("--no-export"), let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1920x1080) {
            exporter.outputURL = converted
            exporter.outputFileType = .mp4
            await exporter.export()
            print("EXPORT", exporter.status.rawValue, exporter.error as Any)
            if exporter.status == .completed {
                await original("converted-balanced", converted, limited: true)
                await plain("converted-plain", converted)
            }
        }
    }

    @MainActor
    static func snapshot(_ name: String, _ player: AVPlayer, _ layer: AVPlayerLayer, frame: Bool) {
        let item = player.currentItem
        print("STATE", name, "player", player.status.rawValue, "item", item?.status.rawValue as Any,
              "rate", player.rate, "time", player.currentTime().seconds,
              "control", player.timeControlStatus.rawValue, "waiting", player.reasonForWaitingToPlay?.rawValue as Any,
              "frame", frame, "layer", layer.isReadyForDisplay, "size", item?.presentationSize as Any,
              "bufferEmpty", item?.isPlaybackBufferEmpty as Any, "keepUp", item?.isPlaybackLikelyToKeepUp as Any,
              "error", (item?.error ?? player.error) as Any)
    }

    @MainActor
    static func window(_ player: AVPlayer) -> (NSWindow, VideoSurfaceView) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 360),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        let surface = VideoSurfaceView(player: player)
        window.contentView = surface
        surface.setFrameSize(NSSize(width: 640, height: 360))
        window.orderBack(nil)
        window.displayIfNeeded()
        CATransaction.flush()
        return (window, surface)
    }

    @MainActor
    static func original(_ name: String, _ url: URL, limited: Bool) async {
        let playback = OriginalVideoPlayback(url: url, loopStart: nil, loopEnd: nil, configureItem: { item in
            if limited {
                item.preferredMaximumResolution = CGSize(width: 2560, height: 1440)
                item.preferredPeakBitRate = 35_000_000
                item.preferredForwardBufferDuration = 4
            }
        })
        let (w, surface) = window(playback.player)
        defer { playback.stop(); w.orderOut(nil); w.close() }
        var frame = false
        for n in 0..<120 {
            if !frame, playback.decodedSourceFrame() != nil { frame = true; playback.endFrameProbe() }
            if [0, 10, 30, 60, 119].contains(n) { snapshot(name, playback.player, surface.videoLayer, frame: frame) }
            if frame && surface.videoLayer.isReadyForDisplay && playback.player.currentTime().seconds > 0.5 { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        snapshot(name + "-FINAL", playback.player, surface.videoLayer, frame: frame)
    }

    @MainActor
    static func plain(_ name: String, _ url: URL) async {
        let item = AVPlayerItem(url: url)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        item.add(output)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        let (w, surface) = window(player)
        defer { player.pause(); player.replaceCurrentItem(with: nil); w.orderOut(nil); w.close() }
        player.play()
        var frame = false
        for n in 0..<120 {
            if !frame, output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil) != nil { frame = true }
            if [0, 10, 30, 60, 119].contains(n) { snapshot(name, player, surface.videoLayer, frame: frame) }
            if frame && surface.videoLayer.isReadyForDisplay && player.currentTime().seconds > 0.5 { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        snapshot(name + "-FINAL", player, surface.videoLayer, frame: frame)
    }
}
