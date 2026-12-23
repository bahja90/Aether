import AppKit
import AVFoundation
import CoreImage

/// Plays the source frames at their recorded timing. No retiming or derived movies.
@MainActor
final class OriginalVideoPlayback {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var probeItem: AVPlayerItem?
    private var frameOutput: AVPlayerItemVideoOutput?
    private let imageContext = CIContext(options: [.cacheIntermediates: false])
    private var source: URL
    private var start: Double?
    private var end: Double?
    private var playing = true
    private(set) var playbackRate: Float = 1

    func setRate(_ value: Float) {
        playbackRate = Wallpaper.safePlaybackRate(value)
        player.defaultRate = playbackRate
        if playing { player.playImmediately(atRate: playbackRate) }
    }
    private let configureItem: ((AVPlayerItem) -> Void)?

    init(url: URL, loopStart: Double?, loopEnd: Double?, muted: Bool = true,
         configureItem: ((AVPlayerItem) -> Void)? = nil) {
        source = url
        start = loopStart
        end = loopEnd
        self.configureItem = configureItem
        player.isMuted = muted
        install()
    }

    func configure(url: URL, loopStart: Double?, loopEnd: Double?) {
        guard source != url || start != loopStart || end != loopEnd else { return }
        source = url
        start = loopStart
        end = loopEnd
        install()
    }

    func setPlaying(_ value: Bool) {
        guard playing != value else { return }
        playing = value
        if value { player.playImmediately(atRate: playbackRate) }
        else { player.pause() }
    }

    func setMuted(_ value: Bool) { player.isMuted = value }

    /// Request one decoded source frame without depending on compositor visibility.
    /// This is startup validation/poster extraction, never a retiming or interpolation path.
    func decodedSourceFrame() -> CGImage? {
        guard let item = player.currentItem else { return nil }
        if probeItem !== item {
            endFrameProbe()
            let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            item.add(output)
            probeItem = item
            frameOutput = output
        }
        guard let frameOutput,
              let buffer = frameOutput.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        return imageContext.createCGImage(image, from: image.extent)
    }

    func endFrameProbe() {
        if let item = probeItem, let output = frameOutput,
           item.outputs.contains(where: { $0 === output }) { item.remove(output) }
        probeItem = nil
        frameOutput = nil
    }

    func stop() {
        endFrameProbe()
        playing = false
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
    }

    private func install() {
        endFrameProbe()
        player.pause()
        looper?.disableLooping()
        player.removeAllItems()
        let item = UntrustedMedia.playerItem(source)
        configureItem?(item)
        if let start, let end, start.isFinite, end.isFinite, start >= 0, end > start {
            looper = AVPlayerLooper(player: player, templateItem: item,
                timeRange: CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 60000),
                    end: CMTime(seconds: end, preferredTimescale: 60000)))
        } else {
            looper = AVPlayerLooper(player: player, templateItem: item)
        }
        if playing { player.playImmediately(atRate: playbackRate) }
    }
}

/// A layer-hosting view: AppKit must not cache a blank backing store over AVPlayer's content.
@MainActor
final class VideoSurfaceView: NSView {
    let videoLayer = AVPlayerLayer()
    private var posterLayer: CALayer?
    private var readyObservation: NSKeyValueObservation?

    init(player: AVPlayer) {
        super.init(frame: .zero)
        // Assign the root first to select layer-hosting, rather than layer-backed, drawing.
        layer = videoLayer
        wantsLayer = true
        videoLayer.player = player
        videoLayer.videoGravity = .resize
        // HDR videos keep their brighter highlights on displays that support it (Apple XDR and
        // other EDR displays). Set through the selector so older systems simply skip it.
        let edr = NSSelectorFromString("setWantsExtendedDynamicRangeContent:")
        if videoLayer.responds(to: edr) { videoLayer.setValue(true, forKey: "wantsExtendedDynamicRangeContent") }
        videoLayer.backgroundColor = NSColor.clear.cgColor
        videoLayer.isOpaque = false
        readyObservation = videoLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, self.videoLayer.isReadyForDisplay else { return }
                self.posterLayer?.removeFromSuperlayer()
                self.posterLayer = nil
            }
        }
    }

    func showDecodedPoster(_ image: CGImage) {
        guard !videoLayer.isReadyForDisplay else { return }
        let poster = CALayer()
        poster.contents = image
        poster.contentsGravity = .resize
        poster.frame = videoLayer.bounds
        posterLayer?.removeFromSuperlayer()
        posterLayer = poster
        videoLayer.addSublayer(poster)
    }

    required init?(coder: NSCoder) { nil }
    override var isOpaque: Bool { false }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        // Submit explicit geometry even before Auto Layout or a visible window's first layout pass.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = CGRect(origin: .zero, size: newSize)
        posterLayer?.frame = videoLayer.bounds
        CATransaction.commit()
    }
}

