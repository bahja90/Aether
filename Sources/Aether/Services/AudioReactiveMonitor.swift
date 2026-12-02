import AVFoundation
import Foundation

/// The audio callback and Metal draw path share only a small locked scalar. No audio is retained.
final class AudioLevelBus: @unchecked Sendable {
    static let shared = AudioLevelBus()
    private let lock = NSLock()
    private var value: Float = 0
    private var lastUpdate: TimeInterval = 0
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
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var energy: Float = 0
            for index in 0..<Int(buffer.frameLength) { energy += channel[index] * channel[index] }
            let rms = sqrt(energy / Float(buffer.frameLength))
            let previous = AudioLevelBus.shared.level
            AudioLevelBus.shared.level = previous * 0.7 + min(1, rms * 8) * 0.3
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
