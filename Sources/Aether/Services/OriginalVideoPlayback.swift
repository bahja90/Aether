import AVFoundation

/// Plays the source frames at their recorded timing. No retiming or derived movies.
@MainActor
final class OriginalVideoPlayback {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var source: URL
    private var start: Double?
    private var end: Double?
    private var playing = true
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
        if value { player.playImmediately(atRate: 1) }
        else { player.pause() }
    }

    func setMuted(_ value: Bool) { player.isMuted = value }

    func stop() {
        playing = false
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
    }

    private func install() {
        player.pause()
        looper?.disableLooping()
        player.removeAllItems()
        let item = AVPlayerItem(url: source)
        configureItem?(item)
        if let start, let end, start.isFinite, end.isFinite, start >= 0, end > start {
            looper = AVPlayerLooper(player: player, templateItem: item,
                timeRange: CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 60000),
                    end: CMTime(seconds: end, preferredTimescale: 60000)))
        } else {
            looper = AVPlayerLooper(player: player, templateItem: item)
        }
        if playing { player.playImmediately(atRate: 1) }
    }
}
