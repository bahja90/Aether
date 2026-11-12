import AppKit
import AVFoundation

/// Shared by desktop playback and previews, so the two paths use identical retiming rules.
@MainActor
final class SmoothVideoPlayback {
    let player = AVQueuePlayer()
    var statusChanged: ((String) -> Void)?
    private(set) var status = "Standard playback"
    private var looper: AVPlayerLooper?
    private var source: URL
    private var start: Double?
    private var end: Double?
    private var requestedRate: Float
    private var displayFPS: Int
    private var playing = true
    private var prepared = false
    private var request: Task<Void, Never>?
    private var ticket: VideoInterpolationCache.Ticket?
    private var generation = 0
    private var configureItem: ((AVPlayerItem) -> Void)?
    private var itemObservation: NSKeyValueObservation?

    init(url: URL, rate: Float, loopStart: Double?, loopEnd: Double?, displayFPS: Int = 60,
         muted: Bool = true, configureItem: ((AVPlayerItem) -> Void)? = nil) {
        source = url; requestedRate = max(0.25, rate); start = loopStart; end = loopEnd
        self.displayFPS = displayFPS; self.configureItem = configureItem
        playing = rate > 0
        player.isMuted = muted
        install(url: url, smooth: false)
        schedulePreparation()
    }

    func configure(url: URL, loopStart: Double?, loopEnd: Double?) {
        guard source != url || start != loopStart || end != loopEnd else { return }
        cancelPreparation(releasePrepared: true)
        source = url; start = loopStart; end = loopEnd
        install(url: source, smooth: false, position: loopStart ?? 0)
        schedulePreparation()
    }

    func setPlaybackRate(_ rate: Float, playing shouldPlay: Bool? = nil) {
        guard rate.isFinite else { return }
        let nowPlaying = shouldPlay ?? (rate > 0)
        guard rate > 0 else { setPlaying(false); return }
        let bounded = min(max(rate, 0.25), 2)
        if bounded != requestedRate {
            // Prepared videos have speed baked in. Never apply the user's rate a second time.
            let position = sourcePosition
            cancelPreparation(releasePrepared: true)
            requestedRate = bounded
            playing = nowPlaying
            install(url: source, smooth: false, position: position)
            schedulePreparation()
        } else { setPlaying(nowPlaying) }
    }

    func setPlaying(_ value: Bool) {
        guard playing != value else { return }
        playing = value
        if value {
            player.playImmediately(atRate: prepared ? 1 : requestedRate)
            if !prepared { schedulePreparation() }
        } else {
            player.pause()
            // Stop expensive preparation while hidden, asleep, on battery policy, or thermally suspended.
            if !prepared { cancelPreparation(releasePrepared: false) }
        }
    }

    func setMuted(_ value: Bool) {
        guard value != player.isMuted else { return }
        player.isMuted = value
        if !value && prepared {
            cancelPreparation(releasePrepared: true)
            install(url: source, smooth: false)
        }
        schedulePreparation()
    }

    func setDisplayFPS(_ value: Int) {
        guard displayFPS != value, value > 0 else { return }
        displayFPS = value
        cancelPreparation(releasePrepared: true)
        install(url: source, smooth: false)
        schedulePreparation()
    }

    func stop() {
        playing = false
        cancelPreparation(releasePrepared: true)
        itemObservation = nil
        player.pause(); looper?.disableLooping(); player.removeAllItems(); looper = nil
    }

    private func report(_ message: String) {
        status = message
        statusChanged?(message)
    }

    private func cancelPreparation(releasePrepared: Bool) {
        generation += 1
        request?.cancel(); request = nil
        if releasePrepared || !prepared, let ticket {
            self.ticket = nil
            Task { await VideoInterpolationCache.shared.release(ticket) }
        }
    }

    private func schedulePreparation() {
        guard playing, !prepared, requestedRate < 1 else {
            if !prepared { report("Standard playback") }
            return
        }
        cancelPreparation(releasePrepared: false)
        guard player.isMuted else {
            report("Smooth slow motion is available with audio muted. Original audio playback is preserved.")
            return
        }
        let version = generation
        let url = source, rate = requestedRate, first = start, last = end, fps = displayFPS
        report("Preparing smooth slow motion… Standard playback continues while the copy is prepared.")
        request = Task { [weak self] in
            do {
                // Coalesce slider drags before starting a potentially expensive preparation.
                try await Task.sleep(nanoseconds: 650_000_000)
                try Task.checkCancellation()
                let acquired = try await VideoInterpolationCache.shared.acquire(source: url, speed: rate,
                    start: first, end: last, displayFPS: fps)
                guard let self, self.generation == version, !Task.isCancelled else {
                    await VideoInterpolationCache.shared.release(acquired)
                    return
                }
                self.ticket = acquired
                let smoothURL = try await withTaskCancellationHandler {
                    try await acquired.task.value
                } onCancel: {
                    Task { await VideoInterpolationCache.shared.release(acquired) }
                }
                try Task.checkCancellation()
                guard self.generation == version, self.playing else { return }
                self.install(url: smoothURL, smooth: true)
                self.report("Smooth slow motion ready — playing a cached, interpolated copy.")
            } catch is CancellationError {
                // A changed speed, hidden preview or suspension superseded this request.
            } catch {
                guard let self, self.generation == version else { return }
                if let ticket = self.ticket {
                    self.ticket = nil
                    await VideoInterpolationCache.shared.release(ticket)
                }
                self.report(error.localizedDescription)
            }
        }
    }

    private var sourcePosition: Double {
        let time = player.currentTime().seconds
        guard time.isFinite else { return start ?? 0 }
        return prepared ? (start ?? 0) + time * Double(requestedRate) : time
    }

    private func install(url: URL, smooth: Bool, position: Double? = nil) {
        let currentSourcePosition = position ?? sourcePosition
        prepared = smooth
        player.pause(); looper?.disableLooping(); player.removeAllItems()
        let item = AVPlayerItem(url: url)
        configureItem?(item)
        if !smooth, let start, let end, end > start {
            looper = AVPlayerLooper(player: player, templateItem: item,
                timeRange: CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 60000),
                    end: CMTime(seconds: end, preferredTimescale: 60000)))
        } else { looper = AVPlayerLooper(player: player, templateItem: item) }
        let seekTime = smooth ? max(0, (currentSourcePosition - (start ?? 0)) / Double(requestedRate))
            : max(start ?? 0, currentSourcePosition)
        let safeTime = !smooth && end.map({ seekTime >= $0 }) == true ? (start ?? 0) : seekTime
        if safeTime.isFinite, safeTime > 0 {
            player.seek(to: CMTime(seconds: safeTime, preferredTimescale: 60000), toleranceBefore: .zero, toleranceAfter: .zero)
        }
        itemObservation = player.currentItem?.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in
                guard let self, self.prepared, self.player.currentItem === item else { return }
                self.cancelPreparation(releasePrepared: true)
                self.install(url: self.source, smooth: false)
                self.report("The prepared copy could not be played. Standard playback continues.")
            }
        }
        if playing { player.playImmediately(atRate: smooth ? 1 : requestedRate) }
    }
}
