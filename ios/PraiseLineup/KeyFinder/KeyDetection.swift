import AVFoundation
import Domain
import Observation
import PracticeAudio
import UniformTypeIdentifiers

/// One round of finding a song's original key: listen through the microphone, or read an audio file, then show the chart's best
/// match in each of the 12 keys. Nothing is kept until the leader confirms (`SongEditorScreen` sets the draft's original key).
@Observable @MainActor
final class KeyDetection {
    /// MP3, M4A, WAV and AIFF, as the tech spec lists.
    static let allowedTypes: [UTType] = [.mp3, .mpeg4Audio, .wav, .aiff]

    enum State: Equatable {
        case idle
        /// Waiting for the answer to the microphone question; nothing is heard yet.
        case asking
        case listening
        case reading
        case result(KeyFinder.Estimate)
        /// The person said no to the microphone.
        case denied
        /// A reason in the app's words: no input, a file that cannot be read, a chart without chords, too little sound.
        case failed(String)
    }

    /// How long the recording must be heard before a result is trusted.
    static let minimumSeconds = 10.0
    /// Listening ends by itself after this long.
    static let maximumSeconds = 45.0

    private(set) var state: State = .idle
    /// Seconds heard while listening, refreshed a few times a second.
    private(set) var heard = 0.0

    let writtenKey: String
    private let chart: [Double]
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var analyzer: ChromaAnalyzer?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var reader: Task<Void, Never>?

    init(song: Song) {
        writtenKey = song.key
        chart = KeyFinder.profile(of: song.chart)
    }

    var hasChords: Bool { chart.contains { $0 > 0 } }
    var canFinish: Bool { heard >= Self.minimumSeconds }

    // MARK: The microphone

    /// Asks for the microphone now, then listens. The sheet calls it on the person's tap, never at launch.
    func listen() async {
        guard state != .listening, state != .asking, state != .reading else { return }
        guard hasChords else {
            state = .failed(String(localized: "This chart has no chords to match yet."))
            return
        }
        state = .asking
        let granted = await AVAudioApplication.requestRecordPermission()
        guard state == .asking else { return }
        guard granted else {
            state = .denied
            return
        }
        state = .listening
        PlaybackSession.shared.startListening(by: self, onSystemEvent: { [weak self] in self?.systemEvent($0) })
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            PlaybackSession.shared.stopListening(by: self)
            state = .failed(String(localized: "This device has no microphone input."))
            return
        }
        let analyzer = ChromaAnalyzer(sampleRate: format.sampleRate)
        self.analyzer = analyzer
        heard = 0
        do {
            try Self.listen(to: input, format: format, feeding: analyzer)
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            PlaybackSession.shared.stopListening(by: self)
            state = .failed(String(localized: "The microphone could not start."))
            return
        }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, self.state == .listening else { return }
                self.heard = analyzer.seconds
                if self.heard >= Self.maximumSeconds {
                    self.finish()
                    return
                }
            }
        }
    }

    /// iOS took the audio for a call: the listen ends and the sheet is back at its start, since the seconds heard so far are cut in two.
    /// It does not carry on by itself: a round of listening is one unbroken recording of the song.
    func systemEvent(_ event: AudioRunEvent) {
        guard event == .systemStopped, state == .listening else { return }
        reset()
    }

    /// Ends listening and shows what the chart matched.
    func finish() {
        guard state == .listening, let analyzer else { return }
        stopListening()
        show(analyzer)
    }

    /// Puts the tap on `node`: the microphone's input in `listen()`, and an engine that plays a recording in the unit tests.
    static func listen(to node: AVAudioNode, format: AVAudioFormat, feeding analyzer: ChromaAnalyzer) throws {
        node.removeTap(onBus: 0)
        // iOS 27's installTap reports an error; its Swift refinement is missing from this SDK, so the imported name is used.
        try node.__installTap(onBus: 0, bufferSize: 4_096, format: format, error: (), block: tap(analyzer: analyzer))
    }

    /// The tap runs on an audio thread of its own. Made outside the main actor, so the closure does not take on its isolation
    /// and trap on the audio thread.
    nonisolated private static func tap(analyzer: ChromaAnalyzer) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            analyzer.append(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        }
    }

    private func stopListening() {
        ticker?.cancel()
        ticker = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        PlaybackSession.shared.stopListening(by: self)
    }

    // MARK: An audio file

    func read(_ url: URL) {
        guard state != .listening, state != .asking, state != .reading else { return }
        guard hasChords else {
            state = .failed(String(localized: "This chart has no chords to match yet."))
            return
        }
        state = .reading
        reader = Task { [weak self] in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let analyzed = await Task.detached(priority: .userInitiated) { Self.analyse(file: url) }.value
            guard let self, !Task.isCancelled else { return }
            if let analyzed { self.show(analyzed) } else { self.state = .failed(String(localized: "That file could not be read as audio.")) }
        }
    }

    /// Decodes the whole file to mono and measures it; nil when the file cannot be read.
    nonisolated static func analyse(file url: URL) -> ChromaAnalyzer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        guard format.sampleRate > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 65_536) else { return nil }
        let analyzer = ChromaAnalyzer(sampleRate: format.sampleRate)
        while file.framePosition < file.length {
            guard (try? file.read(into: buffer)) != nil, buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            let count = Int(buffer.frameLength)
            let channelCount = Int(format.channelCount)
            var mono = [Float](repeating: 0, count: count)
            for c in 0..<channelCount { for i in 0..<count { mono[i] += channels[c][i] / Float(channelCount) } }
            mono.withUnsafeBufferPointer { analyzer.append($0) }
        }
        return analyzer
    }

    // MARK: The answer

    private func show(_ analyzer: ChromaAnalyzer) {
        guard analyzer.seconds >= 3 else {
            state = .failed(String(localized: "There was too little sound to tell."))
            return
        }
        guard let estimate = KeyFinder.estimate(heard: analyzer.chroma, chart: chart, writtenKey: writtenKey) else {
            state = .failed(String(localized: "There was too little sound to tell."))
            return
        }
        state = .result(estimate)
    }

    /// Back to the start, to listen again or pick another file.
    func reset() {
        if state == .listening { stopListening() }
        reader?.cancel()
        reader = nil
        analyzer = nil
        heard = 0
        state = .idle
    }

    func cancel() { reset() }
}
