import AudioToolbox
import CoreAudio
import Foundation

/// Reads the sound this Mac is playing (music, films, games) with a Core Audio process tap, so
/// effects can move with it (0.67). macOS asks for permission the first time.
///
/// Every buffer becomes one loudness value and eight band levels (`AudioBands`) and is then
/// dropped: no sound is stored, written to a file or sent anywhere. The tap never mutes or
/// changes what you hear.
@available(macOS 14.2, *)
final class SystemAudioTap: @unchecked Sendable {
    enum Failure: Error { case step(String, OSStatus), format }

    /// Creating and closing the tap can wait for macOS, so it happens here and never on the main thread.
    private let queue = DispatchQueue(label: "app.aether.system-audio", qos: .userInitiated)
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var mono: [Float] = []

    /// Music is much closer to full scale than a microphone in a room, so it needs less gain.
    static let gain: Float = 3

    func start() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try self.open()
                    continuation.resume()
                } catch {
                    self.close()
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stop() { queue.async { self.close() } }

    private func open() throws {
        close()
        // Everything the Mac plays, mixed to stereo, and only for this app.
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "Aether Engine effects"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check("tap", AudioHardwareCreateProcessTap(description, &tapID))

        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        try check("format", AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &format))
        guard format.mSampleRate > 0, format.mBitsPerChannel == 32,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0 else { throw Failure.format }
        let sampleRate = format.mSampleRate

        // A private device that carries only the tap: no microphone and no speaker is opened.
        let device: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Aether Engine effects",
            kAudioAggregateDeviceUIDKey: "app.aether.system-audio.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[String: Any]](),
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true
            ]]
        ]
        try check("device", AudioHardwareCreateAggregateDevice(device as CFDictionary, &deviceID))
        try check("reader", AudioDeviceCreateIOProcIDWithBlock(&procID, deviceID, queue) { [weak self] _, input, _, _, _ in
            self?.read(input, sampleRate: sampleRate)
        })
        try check("start", AudioDeviceStart(deviceID, procID))
    }

    private func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw Failure.step(step, status) }
    }

    private func close() {
        if deviceID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(deviceID, procID)
                AudioDeviceDestroyIOProcID(deviceID, procID)
            }
            AudioHardwareDestroyAggregateDevice(deviceID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        deviceID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
        mono.removeAll()
    }

    private func read(_ input: UnsafePointer<AudioBufferList>, sampleRate: Double) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let buffer = buffers.first, let data = buffer.mData, buffer.mNumberChannels > 0 else { return }
        let channels = Int(buffer.mNumberChannels)
        let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
        guard frames > 0 else { return }
        let samples = data.assumingMemoryBound(to: Float.self)
        AudioBands.mix(samples, frames: frames, channels: channels, into: &mono)
        mono.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return }
            AudioBands.listen(samples: base, count: frames, sampleRate: sampleRate, gain: Self.gain)
        }
    }

    deinit { close() }
}
