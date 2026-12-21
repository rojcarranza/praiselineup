import AVFoundation

/// The note "Hear the note" plays for a string: its pitch with a few overtones, so a phone's small speaker carries a low string, decaying like a plucked
/// one. Made here, on the device; nothing is downloaded.
public enum ReferenceTone: Sendable {
    public static let seconds = 2.5
    public static let sampleRate = 44_100.0

    /// Strengths of the first four partials: a bass string's fundamental is lost on a phone speaker, so the overtones carry the pitch the ear
    /// then completes.
    private static let partials: [Float] = [1, 0.55, 0.3, 0.15]

    public static func samples(frequency: Double, sampleRate: Double = sampleRate) -> [Float] {
        let count = Int(seconds * sampleRate)
        let total = partials.reduce(0, +)
        return (0..<count).map { n in
            let t = Double(n) / sampleRate
            // A 15 ms rise avoids a click; the fall is slow so the note rings, and ends at silence.
            let envelope = Float(min(1, t / 0.015) * exp(-t * 1.1) * min(1, (seconds - t) / 0.2))
            var sum: Float = 0
            for (i, strength) in partials.enumerated() { sum += strength * Float(sin(2 * .pi * frequency * Double(i + 1) * t)) }
            return 0.8 * envelope * sum / total
        }
    }

    /// Plays the note and returns when it has ended; a cancelled task stops it at once. Claims the audio session for playback while it sounds.
    @MainActor
    public static func play(frequency: Double) async {
        let engine = AudioOutput.engine()
        let node = AVAudioPlayerNode()
        let token = Token()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        let data = samples(frequency: frequency)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(data.count)) else { return }
        buffer.frameLength = buffer.frameCapacity
        data.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: data.count) }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        if AudioOutput.managesSession { PlaybackSession.shared.claim(by: token, mixesWithOthers: false) }
        defer {
            node.stop()
            engine.stop()
            if AudioOutput.managesSession { PlaybackSession.shared.release(by: token) }
        }
        engine.prepare()
        do { try engine.start() } catch { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in done.resume() }
                node.play()
            }
        } onCancel: {
            // Stopping the node completes the pending buffer, which ends the wait above.
            Task { @MainActor in node.stop() }
        }
    }

    private final class Token {}
}
