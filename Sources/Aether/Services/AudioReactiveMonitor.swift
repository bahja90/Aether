import AVFoundation
import Foundation

/// The audio callback and Metal draw path share only a small locked scalar. No audio is retained.
final class AudioLevelBus: @unchecked Sendable {
    static let shared = AudioLevelBus()
    private let lock = NSLock()
    private var value: Float = 0
    private var bandValues = [Float](repeating: 0, count: AudioBands.count)
    private var lastUpdate: TimeInterval = 0

    /// Loudness in eight bands from low to high (0…1), for the sound visualiser.
    var bands: [Float] {
        get {
            lock.lock(); defer { lock.unlock() }
            return ProcessInfo.processInfo.systemUptime - lastUpdate <= 1
                ? bandValues : [Float](repeating: 0, count: AudioBands.count)
        }
        set {
            lock.lock()
            var cleaned: [Float] = []
            for value in newValue.prefix(AudioBands.count) {
                let safe: Float = value.isFinite ? min(max(value, 0), 1) : 0
                cleaned.append(safe)
            }
            while cleaned.count < AudioBands.count { cleaned.append(0) }
            bandValues = cleaned
            lock.unlock()
        }
    }
    var level: Float {
        get {
            lock.lock(); defer { lock.unlock() }
            return ProcessInfo.processInfo.systemUptime - lastUpdate <= 1 ? value : 0
        }
        set {
            lock.lock()
            value = newValue.isFinite ? min(max(newValue, 0), 1) : 0
            lastUpdate = ProcessInfo.processInfo.systemUptime
            lock.unlock()
        }
    }
}

/// What effects listen to.
enum SoundSource: String, CaseIterable, Identifiable, Sendable {
    case mac = "Sound on This Mac", microphone = "Microphone"
    var id: Self { self }

    /// Reading the Mac's own sound needs macOS 14.2.
    static var available: [SoundSource] {
        if #available(macOS 14.2, *) { return allCases }
        return [.microphone]
    }
}

/// Lets effects move with sound. Two sources, both off until the person turns one on:
/// - the sound this Mac plays (0.67). The choice is remembered, but Aether listens only while a
///   wallpaper with a sound effect is playing on a display;
/// - the microphone. It switches off with every pause and is never turned on again by itself.
@MainActor
final class AudioReactiveMonitor: ObservableObject {
    static let shared = AudioReactiveMonitor()
    static let sourceKey = "Aether.SoundSource.v1"
    static let macSoundKey = "Aether.MacSoundEffects.v1"

    /// Aether is listening right now.
    @Published private(set) var active = false
    @Published private(set) var requesting = false
    @Published private(set) var status = ""
    @Published private(set) var source: SoundSource
    /// The person let effects use the Mac's sound.
    @Published private(set) var usesMacSound: Bool

    private let defaults: UserDefaults
    private var engine: AVAudioEngine?
    /// `SystemAudioTap`, which needs macOS 14.2.
    private var tap: AnyObject?
    private var generation = 0
    /// A wallpaper with a sound effect is playing (set by WallpaperEngine).
    private var isNeeded = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.string(forKey: Self.sourceKey).flatMap(SoundSource.init(rawValue:))
        let source = saved.flatMap { SoundSource.available.contains($0) ? $0 : nil } ?? SoundSource.available[0]
        self.source = source
        usesMacSound = source == .mac && defaults.bool(forKey: Self.macSoundKey)
        status = idleStatus
    }

    private var idleStatus: String {
        switch source {
        case .microphone: String(localized: "Microphone input is off")
        case .mac: usesMacSound ? String(localized: "Ready: starts with a wallpaper that has a sound effect")
                                : String(localized: "Sound effects are off")
        }
    }

    func choose(_ value: SoundSource) {
        guard value != source, SoundSource.available.contains(value) else { return }
        stop()
        source = value
        defaults.set(value.rawValue, forKey: Self.sourceKey)
        if value != .mac { setUsesMacSound(false) }
        status = idleStatus
    }

    func setUsesMacSound(_ value: Bool) {
        let value = value && source == .mac
        guard value != usesMacSound else { return }
        usesMacSound = value
        defaults.set(value, forKey: Self.macSoundKey)
        if value { updateMacSound() } else { stop() }
    }

    /// Called when a wallpaper with a sound effect starts or stops playing on a display.
    func setNeeded(_ needed: Bool) {
        guard needed != isNeeded else { return }
        isNeeded = needed
        updateMacSound()
    }

    private func updateMacSound() {
        guard source == .mac else { return }
        if usesMacSound, isNeeded { startMacSound() } else { stop() }
    }

    private func startMacSound() {
        guard !active, !requesting, #available(macOS 14.2, *) else { return }
        requesting = true
        let requestGeneration = generation
        let tap = SystemAudioTap()
        self.tap = tap
        Task {
            do {
                try await tap.start()
                // Turned off while macOS was starting the tap.
                guard generation == requestGeneration else { tap.stop(); return }
                requesting = false
                active = true
                status = String(localized: "Effects move with the sound on this Mac")
            } catch {
                guard generation == requestGeneration else { return }
                requesting = false
                self.tap = nil
                status = String(localized: "Aether can’t read this Mac’s sound right now. Turn it off and on again to retry.")
                await DiagnosticsService.shared.record("System audio could not start: \(error)")
            }
        }
    }

    /// Starts the microphone after the person asked for it.
    func startMicrophone() async {
        guard source == .microphone, !active, !requesting else { return }
        requesting = true
        let requestGeneration = generation
        let allowed = await AVCaptureDevice.requestAccess(for: .audio)
        guard generation == requestGeneration else { return }
        requesting = false
        guard allowed else { status = String(localized: "Microphone access denied. You can change it in macOS Privacy & Security."); return }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { status = String(localized: "No microphone input is available"); return }
        let sampleRate = format.sampleRate
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { (buffer: AVAudioPCMBuffer, _: AVAudioTime) in
            AudioBands.listen(to: buffer, sampleRate: sampleRate)
        }
        do {
            try engine.start()
            self.engine = engine
            active = true
            status = String(localized: "Microphone drives audio-reactive scene layers")
        } catch {
            input.removeTap(onBus: 0)
            status = String(localized: "Audio input could not start: \(error.localizedDescription)")
        }
    }

    /// Stops listening. The choice to use the Mac's sound stays, so it continues with the wallpaper.
    func stop() {
        generation += 1
        requesting = false
        if let engine { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        engine = nil
        if #available(macOS 14.2, *) { (tap as? SystemAudioTap)?.stop() }
        tap = nil
        active = false
        AudioLevelBus.shared.level = 0
        status = idleStatus
    }
}

/// Splits sound into eight bands from bass to treble with the Goertzel method: a fixed set of
/// frequencies, cheap enough for the audio thread. Only the loudness and these eight numbers leave the callback;
/// no audio is kept or sent anywhere.
enum AudioBands {
    static let count = 8
    static let frequencies: [Double] = [60, 150, 350, 700, 1400, 2800, 5600, 11000]

    /// Called for each microphone buffer. Written step by step with plain types so the
    /// compiler checks it quickly on slower Macs.
    static func listen(to buffer: AVAudioPCMBuffer, sampleRate: Double) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        listen(samples: channels[0], count: Int(buffer.frameLength), sampleRate: sampleRate, gain: 8)
    }

    /// One buffer of mono samples; `gain` lifts a quiet source to the range effects use.
    static func listen(samples: UnsafePointer<Float>, count frames: Int, sampleRate: Double, gain: Float) {
        guard frames > 0 else { return }
        var energy: Float = 0
        for index in 0..<frames {
            let sample: Float = samples[index]
            energy += sample * sample
        }
        let rms: Float = (energy / Float(frames)).squareRoot()
        let previousLevel: Float = AudioLevelBus.shared.level
        let loudness: Float = min(1, rms * gain)
        AudioLevelBus.shared.level = previousLevel * 0.7 + loudness * 0.3
        // Eight sound bands for the visualiser: rise quickly, fall slowly.
        let fresh: [Float] = levels(samples, count: frames, sampleRate: sampleRate)
        AudioLevelBus.shared.bands = smoothed(old: AudioLevelBus.shared.bands, fresh: fresh)
    }

    /// Averages interleaved channels into one, reusing `output`'s memory.
    static func mix(_ samples: UnsafePointer<Float>, frames: Int, channels: Int, into output: inout [Float]) {
        guard frames > 0, channels > 0 else { output.removeAll(keepingCapacity: true); return }
        if output.count != frames { output = [Float](repeating: 0, count: frames) }
        for frame in 0..<frames {
            var sum: Float = 0
            for channel in 0..<channels { sum += samples[frame * channels + channel] }
            output[frame] = sum / Float(channels)
        }
    }

    /// Bands rise quickly when the sound gets louder and fall slowly when it gets quieter.
    static func smoothed(old: [Float], fresh: [Float]) -> [Float] {
        var result: [Float] = []
        result.reserveCapacity(fresh.count)
        for index in 0..<min(old.count, fresh.count) {
            let previous: Float = old[index]
            let next: Float = fresh[index]
            if next > previous {
                result.append(previous * 0.4 + next * 0.6)
            } else {
                result.append(previous * 0.85 + next * 0.15)
            }
        }
        return result
    }

    static func levels(_ samples: UnsafePointer<Float>, count: Int, sampleRate: Double) -> [Float] {
        guard count > 0, sampleRate.isFinite, sampleRate > 0 else { return [Float](repeating: 0, count: Self.count) }
        return frequencies.map { frequency in
            guard frequency < sampleRate / 2 else { return 0 }
            let coefficient = 2 * cos(2 * Double.pi * frequency / sampleRate)
            var s1 = 0.0, s2 = 0.0
            for index in 0..<count {
                let s = Double(samples[index]) + coefficient * s1 - s2
                s2 = s1
                s1 = s
            }
            let power = max(s1 * s1 + s2 * s2 - coefficient * s1 * s2, 0)
            let amplitude = 2 * power.squareRoot() / Double(count)
            // Decibels mapped to 0…1: -60 dB is silent, 0 dB is full.
            guard amplitude > 0 else { return 0 }
            let decibels = 20 * log10(amplitude)
            return Float(min(max((decibels + 60) / 60, 0), 1))
        }
    }
}
