import ChordKit
import CryptoKit
import Domain
import Foundation

/// What this phone kept of its timings, per song, in one file in its caches: never synced, never part of the team's chart, and worked out again
/// by the phone when the file is gone. One entry is kept for a song (its newest key), so an edited chart or a new recording replaces the old one.
struct ChordTimingStore {
    struct Entry: Codable, Equatable {
        var key: ChordTimingMachine.Key
        var outcome: ChordTimingMachine.Outcome
        var at: Date
        /// Reached while the tempo service could not be read, so the chart was timed at its own tempo: kept for a day, like a not-timed answer.
        var withoutTempo: Bool?

        /// When the answer is asked again: a day after it was reached for a chart that was not timed or was timed without the tempo, and never
        /// (nil) for a timing reached with the tempo. The store stops reading it then, and the machine asks again on the song's next want.
        var askAgain: Date? {
            if case .timed = outcome, withoutTempo != true { return nil }
            return at.addingTimeInterval(ChordTimingStore.retryAfter)
        }
    }

    /// A chart that was not timed, or was timed without the tempo, is looked at again after this long (seconds): its lyrics may have been added,
    /// or a service was changing.
    static let retryAfter: TimeInterval = 24 * 60 * 60

    let file: URL?

    static var standard: ChordTimingStore {
        let folder = DataRoot.current?.folder ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        return ChordTimingStore(file: folder?.appendingPathComponent("ChordTimings.json"))
    }

    private func all() -> [String: Entry] {
        guard let file, let data = try? Data(contentsOf: file), let entries = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return entries
    }

    /// What was kept for exactly this key, until its `askAgain`.
    func entry(for key: ChordTimingMachine.Key, now: Date = Date()) -> Entry? {
        guard let entry = all()[key.songID], entry.key == key else { return nil }
        if let askAgain = entry.askAgain, now >= askAgain { return nil }
        return entry
    }

    /// Keeps the answer as its song's newest.
    func keep(_ entry: Entry) {
        guard let file else { return }
        var entries = all()
        entries[entry.key.songID] = entry
        guard let data = PLLog.encoded(entries, "The chord timing", in: PLLog.listen) else { return }
        PLLog.attempt("Writing the chord timing", in: PLLog.listen) { try data.write(to: file, options: .atomic) }
    }

    /// Keeps the timings of these songs alone. The file goes first: a phone with no free space would keep the old one.
    func forget(allBut songs: Set<String>) {
        guard let file else { return }
        let entries = all()
        let kept = entries.filter { songs.contains($0.key) }
        guard kept.count < entries.count else { return }
        forgetAll()
        guard !kept.isEmpty, let data = PLLog.encoded(kept, "The chord timing", in: PLLog.listen) else { return }
        PLLog.attempt("Writing the chord timing", in: PLLog.listen) { try data.write(to: file, options: .atomic) }
    }

    /// This device is erased: the file goes, as on a new install.
    func forgetAll() {
        guard let file else { return }
        try? FileManager.default.removeItem(at: file)
    }
}

/// The recording a song is timed from: the one this device picked from Apple Music in Listen (the sing-along version does not line up with the
/// timed lyrics). A Spotify pick is never one: Spotify's Developer Terms (IV.2.5) and Policy (III.5, III.9) keep its track data from other
/// services and its recordings from lyrics, so a song picked from Spotify is timed from its lineup link or its own title and artist.
struct TimingPick: Equatable {
    var recording: LRCLib.Recording
    /// Names the pick, so another recording of the song is timed again.
    var id: String

    static func current(for songID: String, picks: RememberedRecordings = RememberedRecordings()) -> TimingPick? {
        if let track = picks.appleTrack(for: songID, mode: .recording) {
            return TimingPick(recording: LRCLib.Recording(title: track.title, artist: track.artist, duration: track.duration), id: "apple:" + track.id)
        }
        return nil
    }

    /// The recording to time the song from: this phone's Apple Music pick, whose length tells one recording of a title from another; with no
    /// pick, the recording `finder` finds from the lineup's links or the tempo service's search. Without an answer the song is not timed.
    @MainActor static func resolved(
        for songID: String, title: String = "", artist: String = "", links: [ReferenceLink] = [],
        finder: RecordingFinder
    ) async -> TimingPick? {
        if let pick = current(for: songID) { return pick }
        return await finder.find(songID: songID, title: title, artist: artist, links: links)
    }
}

extension TimingPick {
    /// The song's reference links on this Sunday's lineup, in order.
    @MainActor static func lineupLinks(of songID: String, in store: Store) -> [ReferenceLink] {
        ReferenceLink.links(store.lineup(for: store.nextDate.id).entries.first { $0.songID == songID }?.links)
    }

    /// The recording for a library song: this phone's pick, else its lineup link, else the tempo service's search.
    /// Apple Music's catalog is read only once Apple Music is allowed, so timing never brings up Apple's permission sheet.
    @MainActor static func resolved(for song: Song, in store: Store, apple: AppleMusicPlayback) async -> TimingPick? {
        let links = lineupLinks(of: song.id, in: store)
        let answers = RecordingFinder.Store()
        if apple.access == .unknown, links.contains(where: { $0.appleMusicSongID != nil }) { await apple.refreshAccess() }
        let catalog: (([String]) async throws -> [AppleMusicTrack])? = apple.access == .ready ? { try await apple.library.tracks(ids: $0) } : nil
        return await resolved(
            for: song.id, title: song.title, artist: song.artist, links: links,
            finder: RecordingFinder(store: answers, appleTracks: catalog))
    }
}

/// Times each song by itself: when it shows, and ahead of time for the next lineup (PLS-767 part 3). `ChordTimingMachine` decides what runs; this
/// runs it, reads and keeps the answers on the phone, and tells the song page what a song came to.
@MainActor @Observable
final class ChordTimer {
    typealias Outcome = ChordTimingMachine.Outcome

    private(set) var machine = ChordTimingMachine()
    @ObservationIgnored private let store: ChordTimingStore
    @ObservationIgnored private let lyrics: (LRCLib.Recording) async throws -> TimedLyrics
    @ObservationIgnored private let tempo: (LRCLib.Recording) async throws -> Double?
    @ObservationIgnored private let now: () -> Date

    private struct Request {
        var chordPro: String
        var beatsPerBar: Int
        var bpm: Int
        var recording: LRCLib.Recording
    }
    @ObservationIgnored private var requests: [ChordTimingMachine.Key: Request] = [:]

    /// `lyrics` and `tempo` are the two services, so a test hands them answers.
    init(
        store: ChordTimingStore = .standard,
        lyrics: @escaping (LRCLib.Recording) async throws -> TimedLyrics = { try await LRCLib.lyrics(for: $0) },
        tempo: @escaping (LRCLib.Recording) async throws -> Double? = { try await RecordingTempo.lookup(for: $0) },
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.lyrics = lyrics
        self.tempo = tempo
        self.now = now
    }

    static func chartHash(of song: Song) -> String {
        let digest = SHA256.hash(data: Data("\(song.chordPro)\n\(song.beatsPerBar)\n\(song.bpm)".utf8))
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    static func key(for song: Song, pick: TimingPick) -> ChordTimingMachine.Key {
        ChordTimingMachine.Key(songID: song.id, chart: chartHash(of: song), recording: pick.id)
    }

    /// The song, as the library holds it, is wanted: from the phone's own store when it holds the answer, otherwise by asking the services, and
    /// again once an answer kept for a day is a day old, with the app open all the while.
    func want(_ song: Song, pick: TimingPick?, priority: ChordTimingMachine.Priority) {
        guard let pick, !LRCLib.Recording.plain(pick.recording.title).isEmpty else { return }
        let key = Self.key(for: song, pick: pick)
        requests[key] = Request(chordPro: song.chordPro, beatsPerBar: song.beatsPerBar, bpm: song.bpm, recording: pick.recording)
        let at = now()
        let effect: ChordTimingMachine.Effect?
        if machine.phase(of: key) == nil, let kept = store.entry(for: key, now: at) {
            effect = machine.handle(.loaded(key, kept.outcome, askAgain: kept.askAgain))
        } else {
            effect = machine.handle(.want(key, priority, at: at))
        }
        if case .run(let first)? = effect { start(first) }
    }

    /// What the newest timing wanted for this song came to, when it is for the chart as it stands now; nil while it is being worked out.
    func outcome(for song: Song) -> Outcome? { machine.outcome(forSong: song.id, chart: Self.chartHash(of: song)) }

    /// `chordPro` as the timing of `song` (the library's version of it) reads it: the beats the phone worked out written in, for the song page's
    /// timeline and the recording's clock. A chart with no timing is returned as it is.
    func timed(_ chordPro: String, for song: Song) -> String {
        if case .timed(let timing)? = outcome(for: song) { return timing.apply(to: chordPro) }
        return chordPro
    }

    /// The chart the song page reads for its order line and its timeline: `chordPro` as the timing of `song` reads it, parsed.
    func timedChart(_ chordPro: String, for song: Song) -> ChordProSong { ChordPro.parse(timed(chordPro, for: song)) }

    /// The machine hands over one run at a time; the next starts when this one answers.
    private func start(_ first: ChordTimingMachine.Key) {
        Task {
            var next: ChordTimingMachine.Key? = first
            while let key = next { next = await run(key) }
        }
    }

    private func run(_ key: ChordTimingMachine.Key) async -> ChordTimingMachine.Key? {
        guard let request = requests[key] else { return follow(machine.handle(.failed(key))) }
        let outcome: Outcome
        // A failed tempo lookup times the chart at its own tempo, as without the service, and keeps that for a day only, so the phone has the timing
        // offline and looks the tempo up again later: a chart far from the recording is not left timed at the wrong pace for good.
        var tempoFailed = false
        let found: TimedLyrics?
        do {
            found = try await lyrics(request.recording)
        } catch LRCLib.Failure.noTimedLyrics {
            found = nil
        } catch {
            // Nothing is kept: the song is timed as it is, and asked again when it is next shown or on the next lineup.
            return follow(machine.handle(.failed(key)))
        }
        // The tempo lookup keeps its own answer, with the song's title, so it is not asked once everything was forgotten.
        guard machine.wantsAnswer(key) else { return follow(machine.handle(.failed(key))) }
        var recordingTempo: Double?
        do { recordingTempo = try await tempo(request.recording) } catch { tempoFailed = true }
        if let found {
            outcome = ChordFit.outcome(
                chordPro: request.chordPro, beatsPerBar: request.beatsPerBar, chartTempo: request.bpm, lyrics: found, recordingTempo: recordingTempo)
        } else if case .far(let chart, let recording) = RecordingPace.choose(chart: request.bpm, recording: recordingTempo) {
            // No timed lyrics, yet the far tempo still shows people who may change the chart both tempos.
            outcome = .notTimed(.farTempo(chart: chart, recording: recording))
        } else {
            outcome = .notTimed(.noTimedLyrics)
        }
        let answer = ChordTimingStore.Entry(key: key, outcome: outcome, at: now(), withoutTempo: tempoFailed ? true : nil)
        let effect = machine.handle(.finished(key, outcome, askAgain: answer.askAgain))
        // The machine drops the answer of a run under way when everything was forgotten, unless its song was wanted again since: only what it
        // took is kept.
        if case .settled? = machine.phase(of: key) { store.keep(answer) }
        return follow(effect)
    }

    /// This device is erased (Start over, or a sign-out or delete that erases): the kept file and every answer go, as on a new install, and a
    /// run under way keeps nothing.
    func forgetAll() {
        requests = [:]
        machine.handle(.forgotten)
        store.forgetAll()
    }

    /// A group has left this device, and only these songs are still on it. What is shown now is read again when its song is wanted.
    func forget(allBut songs: Set<String>) {
        requests = [:]
        machine.handle(.forgotten)
        store.forget(allBut: songs)
    }

    private func follow(_ effect: ChordTimingMachine.Effect?) -> ChordTimingMachine.Key? {
        if case .run(let key)? = effect { return key }
        return nil
    }

    /// What each song's newest timing came to, sorted, as `song=timed` or `song=not-timed:noMatch`: what the debug readout shows, so a UI test sees
    /// whether a song was timed, not only answered, before it is opened.
    var settledAnswers: [String] {
        machine.state.latest.compactMap { id, key -> String? in
            guard case .settled(let outcome, _)? = machine.state.phases[key] else { return nil }
            switch outcome {
            case .timed: return "\(id)=timed"
            case .notTimed(let reason):
                let name = String(describing: reason).prefix { $0 != "(" }
                return "\(id)=not-timed:\(name)"
            }
        }.sorted()
    }

    /// The chart each song's newest timing was made for, sorted, as `song=<chart hash>`: the debug readout shows it so a UI test sees a song timed again after its chart changed.
    var settledCharts: [String] {
        machine.state.latest.compactMap { id, key in
            guard case .settled? = machine.state.phases[key] else { return nil }
            return "\(id)=\(key.chart)"
        }.sorted()
    }

    /// Waits until nothing runs or waits, for a test.
    func settled() async {
        while machine.state.phases.values.contains(where: { if case .waiting = $0 { true } else { $0 == .running } }) {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}
