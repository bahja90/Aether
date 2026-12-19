import AppKit
import Foundation
import QuartzCore

/// One second of the performance check.
struct PerformanceSample: Equatable, Sendable {
    var windowOpen: Bool
    var memoryBytes: UInt64
    var cpuPercent: Double
}

/// Frame timing while the main window is on screen: how many frames arrived, and how many the
/// display had to skip because Aether's main thread was busy (the stutter people see when scrolling).
struct FrameTally: Equatable, Sendable {
    var delivered = 0
    var missed = 0
    /// Longest time between two frames, in seconds.
    var longestGap: Double = 0

    /// Frames while the gallery was actually scrolling (0.65, #49). Idle frames are almost
    /// always on time, so the overall figure hid scrolling hitches.
    var scrollingDelivered = 0
    var scrollingMissed = 0
    /// Scrolling frames that came one or more refreshes late (what people see as a stutter).
    var hitches = 0
    var longestScrollingGap: Double = 0
    /// The display's refresh rate during the check (60 on most Macs, 120 on ProMotion).
    var refreshRate: Int = 0

    mutating func add(gap: Double, interval: Double, scrolling: Bool = false) {
        guard gap > 0, interval > 0, gap.isFinite, interval.isFinite else { return }
        let skipped = max(0, Int((gap / interval).rounded()) - 1)
        delivered += 1
        missed += skipped
        longestGap = max(longestGap, gap)
        refreshRate = max(refreshRate, Int((1 / interval).rounded()))
        guard scrolling else { return }
        scrollingDelivered += 1
        scrollingMissed += skipped
        if skipped > 0 { hitches += 1 }
        longestScrollingGap = max(longestScrollingGap, gap)
    }

    /// Share of frames shown on time while scrolling, or nil when there was no scrolling.
    var scrollingSmoothness: Double? {
        let expected = scrollingDelivered + scrollingMissed
        return expected > 0 ? Double(scrollingDelivered) / Double(expected) : nil
    }

    /// Seconds of scrolling measured, from the frames and the refresh rate.
    var scrollingSeconds: Double {
        refreshRate > 0 ? Double(scrollingDelivered + scrollingMissed) / Double(refreshRate) : 0
    }

    /// Share of frames shown on time, or nil when nothing was measured.
    var smoothness: Double? {
        let expected = delivered + missed
        return expected > 0 ? Double(delivered) / Double(expected) : nil
    }
}

/// Turns the samples into the plain report. Kept apart from the recording so it can be tested.
struct PerformanceSummary: Equatable {
    struct Part: Equatable {
        var seconds: Int
        var averageMemory: UInt64
        var peakMemory: UInt64
        var averageCPU: Double
        var peakCPU: Double
    }

    static let megabyte: UInt64 = 1_048_576
    /// The 0.63 targets: under 500 MB with the window open, under 250 MB with only the wallpaper.
    static let windowMemoryTarget: UInt64 = 500 * megabyte
    static let wallpaperOnlyMemoryTarget: UInt64 = 250 * megabyte
    /// At least 95 % of frames on time while the window is open.
    static let smoothnessTarget = 0.95
    /// #49: no frame a refresh late while scrolling, judged on at least this much scrolling.
    static let minimumScrollingSeconds = 10.0
    /// A part shorter than this is reported as "too short to judge" instead of passing or failing
    /// (0.64.5: two early runs had only 3 and 12 seconds with the window closed).
    static let minimumSeconds = 20

    var windowOpen: Part?
    var wallpaperOnly: Part?
    var frames: FrameTally

    init(samples: [PerformanceSample], frames: FrameTally) {
        windowOpen = Self.part(samples.filter(\.windowOpen))
        wallpaperOnly = Self.part(samples.filter { !$0.windowOpen })
        self.frames = frames
    }

    private static func part(_ samples: [PerformanceSample]) -> Part? {
        guard !samples.isEmpty else { return nil }
        let memory = samples.map(\.memoryBytes), cpu = samples.map(\.cpuPercent)
        return Part(seconds: samples.count,
                    averageMemory: memory.reduce(0, +) / UInt64(samples.count),
                    peakMemory: memory.max() ?? 0,
                    averageCPU: cpu.reduce(0, +) / Double(samples.count),
                    peakCPU: cpu.max() ?? 0)
    }

    var memoryTargetsMet: Bool? {
        let checks = [windowOpen.flatMap { $0.seconds >= Self.minimumSeconds ? $0.peakMemory < Self.windowMemoryTarget : nil },
                      wallpaperOnly.flatMap { $0.seconds >= Self.minimumSeconds ? $0.peakMemory < Self.wallpaperOnlyMemoryTarget : nil }]
            .compactMap { $0 }
        return checks.isEmpty ? nil : !checks.contains(false)
    }

    static func megabytes(_ bytes: UInt64) -> String { "\(Int((Double(bytes) / Double(megabyte)).rounded())) MB" }
    private static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }
    private static func verdict(_ met: Bool, seconds: Int) -> String {
        seconds < minimumSeconds ? "too short to judge, let the check run to the end" : met ? "met" : "NOT met"
    }

    /// The report is in English on purpose: it is meant to be sent to support, like the diagnostics.
    func text(context: [String]) -> String {
        var lines = ["Aether performance check"] + context
        let total = (windowOpen?.seconds ?? 0) + (wallpaperOnly?.seconds ?? 0)
        lines.append("Recorded: \(total / 60) min \(total % 60) s (window open \(windowOpen?.seconds ?? 0) s, wallpaper only \(wallpaperOnly?.seconds ?? 0) s)")
        lines.append("")
        lines.append("With the Aether window open")
        if let part = windowOpen {
            lines.append("  Memory: average \(Self.megabytes(part.averageMemory)), peak \(Self.megabytes(part.peakMemory)) (target under 500 MB: \(Self.verdict(part.peakMemory < Self.windowMemoryTarget, seconds: part.seconds)))")
            lines.append("  Processor: average \(Self.percent(part.averageCPU)) of one core, peak \(Self.percent(part.peakCPU))")
            if let smooth = frames.smoothness {
                let pause = Int((frames.longestGap * 1000).rounded())
                lines.append("  Smoothness: \(String(format: "%.1f", smooth * 100))% of frames on time (\(frames.delivered) frames, \(frames.missed) skipped; longest pause \(pause) ms) (target 95%: \(Self.verdict(smooth >= Self.smoothnessTarget, seconds: part.seconds)))")
            } else {
                lines.append("  Smoothness: not measured")
            }
            if let smooth = frames.scrollingSmoothness {
                let pause = Int((frames.longestScrollingGap * 1000).rounded())
                let enough = frames.scrollingSeconds >= Self.minimumScrollingSeconds
                let verdict = !enough ? "too short to judge, scroll for at least \(Int(Self.minimumScrollingSeconds)) s"
                    : frames.hitches == 0 ? "met" : "NOT met"
                lines.append("  Scrolling: \(String(format: "%.1f", frames.scrollingSeconds)) s at \(frames.refreshRate) Hz, \(String(format: "%.1f", smooth * 100))% of frames on time, \(frames.hitches) hitches (longest pause \(pause) ms) (target no hitch: \(verdict))")
            } else {
                lines.append("  Scrolling: not measured (scroll through Discover while the check runs)")
            }
        } else {
            lines.append("  Not measured: the window was not open during the check.")
        }
        lines.append("")
        lines.append("Wallpaper only (window closed, measured from 10 s after closing)")
        if let part = wallpaperOnly {
            lines.append("  Memory: average \(Self.megabytes(part.averageMemory)), peak \(Self.megabytes(part.peakMemory)) (target under 250 MB: \(Self.verdict(part.peakMemory < Self.wallpaperOnlyMemoryTarget, seconds: part.seconds)))")
            lines.append("  Processor: average \(Self.percent(part.averageCPU)) of one core, peak \(Self.percent(part.peakCPU))")
        } else {
            lines.append("  Not measured: the window stayed open during the whole check.")
        }
        lines.append("")
        lines.append("Notes: memory is the figure Activity Monitor shows for Aether Engine. Video decoding runs in a separate macOS process (VTDecoderXPCService) and is not included. Smoothness counts frames on the main window's display while the window is visible; it is an estimate.")
        return lines.joined(separator: "\n")
    }
}

/// Help → Measure Performance (0.64.3, guided since 0.64.5). One minute with the window open
/// (scroll through Discover), then the person is asked to close the window; after 10 seconds for
/// memory to settle, one more minute with only the wallpaper. The report is shown and copied.
/// Nothing is sent anywhere and nothing is kept after the app quits.
@MainActor
final class PerformanceCheck: ObservableObject {
    static let shared = PerformanceCheck()
    static let windowSeconds: TimeInterval = 60
    static let settleSeconds: TimeInterval = 10
    static let wallpaperSeconds: TimeInterval = 60
    /// How long the check waits for the window to be closed before finishing with what it has.
    static let closeWaitSeconds: TimeInterval = 90
    /// The measured time in total (the wait for the window to close is not counted).
    static let duration = windowSeconds + settleSeconds + wallpaperSeconds

    enum State: Equatable { case idle, recording, finished }
    enum Stage: Equatable { case scrolling, closeWindow, settling, wallpaperOnly }

    @Published private(set) var state: State = .idle
    @Published private(set) var stage: Stage = .scrolling
    /// Seconds left in the current step (0 while waiting for the window to close).
    @Published private(set) var secondsLeft = Int(windowSeconds)
    /// Measured seconds so far, for the progress bar.
    @Published private(set) var progress: TimeInterval = 0
    @Published private(set) var latest: PerformanceSample?
    @Published private(set) var report = ""
    /// Set by the Help menu, so the result window can open again if it was closed during the check.
    var presentWindow: (() -> Void)?

    private var samples: [PerformanceSample] = []
    private var frames = FrameTally()
    private var timer: Timer?
    private var previous: ProcessMetrics?
    private var stageStarted = Date()
    private var activity: NSObjectProtocol?
    private let clock = FrameClock()

    func start() {
        guard state != .recording else { return }
        samples = []; frames = FrameTally(); report = ""; latest = nil
        previous = ProcessMetrics.sample()
        state = .recording
        enter(.scrolling)
        // Without this, macOS slows timers down while Aether has no visible window (App Nap).
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                         reason: "Measuring Aether's performance")
        clock.onFrame = { [weak self] gap, interval in
            self?.frames.add(gap: gap, interval: interval, scrolling: ScrollActivity.isScrolling)
        }
        // #45: the check asks to scroll Discover, so open the window on Discover first.
        MainWindowCoordinator.shared.show()
        AppServices.shared.library.navigationRequest = .discover
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common) // keeps sampling while a list is being scrolled
        self.timer = timer
        clock.follow(Self.mainWindowVisible ? MainWindowCoordinator.shared.registeredWindow : nil)
    }

    func stop() { finish() }

    private func enter(_ next: Stage) {
        stage = next
        stageStarted = Date()
        update(inStage: 0)
        // Bring the check's window forward so the request to close the main window is seen.
        if next == .closeWindow { presentWindow?() }
    }

    private func tick() {
        guard state == .recording else { return }
        let open = Self.mainWindowVisible
        // Smoothness is counted only while scrolling with the window on screen.
        clock.follow(open && stage == .scrolling ? MainWindowCoordinator.shared.registeredWindow : nil)
        // Sample every second so processor use is always per second, but keep only the parts asked for.
        var sample: PerformanceSample?
        if let now = ProcessMetrics.sample(), let memory = ProcessMetrics.footprintBytes() {
            let cpu = previous.map { now.cpuPercent(since: $0) } ?? 0
            previous = now
            sample = PerformanceSample(windowOpen: open, memoryBytes: memory, cpuPercent: cpu)
            latest = sample
        }
        let inStage = Date().timeIntervalSince(stageStarted)
        switch stage {
        case .scrolling:
            if open, let sample { samples.append(sample) }
            if inStage >= Self.windowSeconds {
                if open { enter(.closeWindow) } else { enter(.settling) }
            } else if !open, samples.contains(where: \.windowOpen) {
                enter(.settling) // closed early: go straight on to the wallpaper-only part
            }
        case .closeWindow:
            if !open { enter(.settling) } else if inStage >= Self.closeWaitSeconds { finish() }
        case .settling:
            if open { enter(.closeWindow) } else if inStage >= Self.settleSeconds { enter(.wallpaperOnly) }
        case .wallpaperOnly:
            if !open, let sample { samples.append(sample) }
            if inStage >= Self.wallpaperSeconds { finish() }
        }
        if state == .recording { update(inStage: Date().timeIntervalSince(stageStarted)) }
    }

    private func update(inStage: TimeInterval) {
        let left: (TimeInterval) -> Int = { max(0, Int(($0 - inStage).rounded(.up))) }
        switch stage {
        case .scrolling:
            secondsLeft = left(Self.windowSeconds); progress = min(inStage, Self.windowSeconds)
        case .closeWindow:
            secondsLeft = 0; progress = Self.windowSeconds
        case .settling:
            secondsLeft = left(Self.settleSeconds + Self.wallpaperSeconds); progress = Self.windowSeconds + min(inStage, Self.settleSeconds)
        case .wallpaperOnly:
            secondsLeft = left(Self.wallpaperSeconds)
            progress = Self.windowSeconds + Self.settleSeconds + min(inStage, Self.wallpaperSeconds)
        }
    }

    private func finish() {
        guard state == .recording else { return }
        timer?.invalidate(); timer = nil
        clock.follow(nil)
        clock.onFrame = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        report = PerformanceSummary(samples: samples, frames: frames).text(context: Self.context())
        state = .finished
        // The report is copied only when the person presses Copy Report (#45).
        NSApp.activate(ignoringOtherApps: true)
        presentWindow?()
    }

    static var mainWindowVisible: Bool {
        guard let window = MainWindowCoordinator.shared.registeredWindow else { return false }
        return window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible) && !NSApp.isHidden
    }

    private static func context() -> [String] {
        let services = AppServices.shared
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let screens = NSScreen.screens.map { screen -> String in
            let size = screen.convertRectToBacking(screen.frame).size
            return "\(Int(size.width))×\(Int(size.height)) at \(screen.maximumFramesPerSecond) Hz"
        }
        let playing = services.engine.connectedAssignments(on: services.displays.displays)
            .map { services.library.wallpaper(id: $0.wallpaperID)?.kind == .animated ? "video" : "still" }.sorted()
        let paused = services.engine.isSuspended || services.engine.isManuallyPaused
        #if DEBUG
        let build = "Build: debug (started from Xcode; uses more memory and processor than the App Store build)"
        #else
        let build = "Build: release"
        #endif
        return [build,"Aether Engine \(ProblemReporter.appVersion()), macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) on \(ProblemReporter.macModel())",
                "Displays: \(screens.count) (\(screens.joined(separator: "; ")))",
                "Playing: \(playing.isEmpty ? "nothing" : playing.joined(separator: ", "))\(paused ? " (paused at the end)" : "")",
                "Power: \(services.system.isOnBattery ? "battery" : "power adapter"), Low Power Mode \(services.system.isLowPowerModeEnabled ? "on" : "off"), playback quality \(services.engine.performanceMode.rawValue)"]
    }
}

/// Follows the main window's display refresh (macOS 14 display link) and reports the time between
/// frames. The callbacks run on the main thread, so a busy main thread shows up as a long gap.
@MainActor
final class FrameClock: NSObject {
    var onFrame: ((Double, Double) -> Void)?
    private var link: CADisplayLink?
    private weak var window: NSWindow?
    private var last: CFTimeInterval?

    func follow(_ window: NSWindow?) {
        if window === self.window, (window == nil) == (link == nil) { return }
        link?.invalidate()
        link = nil
        last = nil
        self.window = window
        guard let window else { return }
        let link = window.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        defer { last = link.timestamp }
        guard let last else { return }
        onFrame?(link.timestamp - last, link.duration)
    }
}
