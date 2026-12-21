import AVFoundation

/// Where the click and the pad send their sound. A launch with `-plSilentAudio` (the UI tests and picture
/// harnesses that start the click) plays it into memory at real speed instead of through the audio
/// output. On the simulator that output is the Mac's, which takes in nothing while the Mac is in a dark wake, and the
/// simulator's audio client then aborts the app 9 seconds after it opens the output (ios/README.md). The engine, its nodes and
/// every schedule are the ones the app always uses; only the speaker at the end is left out, so the beat lights move
/// as they do live.
public enum AudioOutput: Sendable {
    /// Set once at start-up from the launch arguments (`AppDependencies`); false for the app a person holds.
    public nonisolated(unsafe) static var isSilent = false

    /// A live engine, or for a silent launch one that renders into memory.
    public static func engine() -> AVAudioEngine { isSilent ? SilentAudioEngine() : AVAudioEngine() }

    /// A silent launch never sets or releases the audio session: it has no output to share.
    static var managesSession: Bool { !isSilent }
}

/// An engine in real-time manual rendering mode whose output is pulled at the audio clock's own pace, as the device's
/// output would pull it, into a buffer nobody hears. It never opens the device's audio output, not even to read its format.
/// Its pull timer is made, read and cancelled on its own queue only, as the engine it inherits from is safe across threads.
public final class SilentAudioEngine: AVAudioEngine, @unchecked Sendable {
    public static let sampleRate = 48_000.0
    /// How often the output is pulled: a live output asks for about this much at a time.
    public static let interval: TimeInterval = 0.01

    private let queue = DispatchQueue(label: "praiselineup.silent-audio-output", qos: .userInitiated)
    private var timer: DispatchSourceTimer?

    override init() {
        super.init()
        // Before anything reads the output node, which on a live engine opens the device's output.
        let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 2)!
        do {
            try enableManualRenderingMode(.realtime, format: format, maximumFrameCount: 4_096)
        } catch {
            preconditionFailure("a silent launch could not render into memory: \(error)")
        }
    }

    deinit { timer?.cancel() }

    public override func start() throws {
        try super.start()
        queue.sync { if timer == nil { pull() } }
    }

    public override func pause() {
        queue.sync { stopPulling() }
        super.pause()
    }

    public override func stop() {
        queue.sync { stopPulling() }
        super.stop()
    }

    /// Renders every frame due since the engine started, on the host clock, each `interval`. A gap longer than half a
    /// second (the app held back by the system) is skipped rather than rendered at once, as a live output would skip it.
    private func pull() {
        let render = manualRenderingBlock
        let capacity = manualRenderingMaximumFrameCount
        guard let buffer = AVAudioPCMBuffer(pcmFormat: manualRenderingFormat, frameCapacity: capacity) else { return }
        let rate = manualRenderingFormat.sampleRate
        var origin = Self.now
        var rendered: Int64 = 0
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.interval, leeway: .milliseconds(1))
        timer.setEventHandler {
            var due = Int64((Self.now - origin) * rate) - rendered
            let most = Int64(rate / 2)
            if due > most {
                origin += Double(due - most) / rate
                due = most
            }
            while due > 0 {
                let frames = AVAudioFrameCount(min(due, Int64(capacity)))
                buffer.frameLength = frames
                var status = noErr
                _ = render(frames, buffer.mutableAudioBufferList, &status)
                rendered += Int64(frames)
                due -= Int64(frames)
            }
        }
        self.timer = timer
        timer.resume()
    }

    private func stopPulling() {
        timer?.cancel()
        timer = nil
    }

    private static var now: TimeInterval { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }
}
