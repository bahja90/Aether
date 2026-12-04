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

@MainActor
final class AudioReactiveMonitor: ObservableObject {
    static let shared = AudioReactiveMonitor()
    @Published private(set) var active = false
    @Published private(set) var requesting = false
    @Published private(set) var status = String(localized: "Microphone input is off")
    private var engine: AVAudioEngine?
    private var generation = 0

    func start() async {
        guard !active, !requesting else { return }
        requesting = true
        let requestGeneration = generation
        defer { requesting = false }
        let allowed = await AVCaptureDevice.requestAccess(for: .audio)
        guard generation == requestGeneration else { return }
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

    func stop() {
        generation += 1
        if let engine { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        engine = nil
        active = false
        AudioLevelBus.shared.level = 0
        status = String(localized: "Microphone input is off")
    }
}

/// Splits sound into eight bands from bass to treble with the Goertzel method: a fixed set of
/// frequencies, cheap enough for the audio thread. Only these eight numbers leave the callback;
/// no audio is kept or sent anywhere.
enum AudioBands {
    static let count = 8
    static let frequencies: [Double] = [60, 150, 350, 700, 1400, 2800, 5600, 11000]

    /// Called for each microphone buffer. Written step by step with plain types so the
    /// compiler checks it quickly on slower Macs.
    static func listen(to buffer: AVAudioPCMBuffer, sampleRate: Double) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let samples: UnsafeMutablePointer<Float> = channels[0]
        let frames = Int(buffer.frameLength)
        var energy: Float = 0
        for index in 0..<frames {
            let sample: Float = samples[index]
            energy += sample * sample
        }
        let rms: Float = (energy / Float(frames)).squareRoot()
        let previousLevel: Float = AudioLevelBus.shared.level
        let loudness: Float = min(1, rms * 8)
        AudioLevelBus.shared.level = previousLevel * 0.7 + loudness * 0.3
        // Eight sound bands for the visualiser: rise quickly, fall slowly.
        let fresh: [Float] = levels(samples, count: frames, sampleRate: sampleRate)
        AudioLevelBus.shared.bands = smoothed(old: AudioLevelBus.shared.bands, fresh: fresh)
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
