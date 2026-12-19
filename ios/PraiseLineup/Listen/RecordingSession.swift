import Foundation

/// Which player plays a recording.
enum RecordingService: Equatable {
    case spotify, appleMusic
}

/// Why a song's recording did not start or stopped.
enum RecordingProblem: Equatable {
    /// The Spotify app is not on this phone.
    case notInstalled
    case message(String)
}

/// Where one song's recording stands.
enum RecordingPhase: Equatable {
    /// Nothing is playing for this song and nothing went wrong.
    case idle
    /// A start was asked for and the player has not answered yet.
    case starting
    case playing
    /// The recording was playing and the player went away (the Spotify app closed, say).
    case linkLost
    case problem(RecordingProblem)

    /// The message the person reads for this phase, if it is one that needs one.
    var message: String? {
        switch self {
        case .linkLost: String(localized: "Lost the connection to the recording. Press Play to start it again.")
        case .problem(.message(let text)): text
        case .problem(.notInstalled), .idle, .starting, .playing: nil
        }
    }
}

/// What each song's recording is doing (PLS-400, candidate 8). One recording plays at a time, from Spotify or from Apple Music; the
/// session knows which song it is for, so one song's error or title never shows on another, and both players tell it what happened.
/// The rule for which service plays a song is written once, in `source(for:)`.
@MainActor @Observable
final class RecordingSession {
    /// What can happen to the recording. `service` names the player that says it, so a player that was already replaced is not heard.
    enum Event: Equatable {
        /// `mode` is the version that sounds, the recording or its sing-along version: the session keeps it, so no screen works it out again.
        case start(songID: String, service: RecordingService, mode: RecordingMode = .recording)
        case playing(RecordingService)
        /// `at` is the second the recording had reached, kept for Play to pick it up there; nil when the player cannot say.
        case linkLost(RecordingService, at: TimeInterval? = nil)
        /// Play on a bar whose link was lost: the same recording starts again and is moved to the kept second once it sounds.
        case resume(RecordingService)
        /// The bar was dragged while the link was lost, or while Play brings the recording back: the kept second moves there.
        case keptSecond(TimeInterval)
        /// The recording sounds again and the move to the kept second is done (or no longer wanted).
        case resumeDone
        /// The player moved to another track while this song's recording played (the person changed it in the player): the bar names that
        /// track and offers Use for this song or Back to the pick.
        case movedOn(RecordingService)
        /// The person chose Use for this song (the other track is now the pick) or the bar went back to the pick.
        case movedOnSettled(RecordingService)
        /// A start failed; `start` is the number `.start` returned, so a rename of its song since then does not lose the failure.
        case failed(start: Int, service: RecordingService, RecordingProblem)
        case stopped(RecordingService)
        /// The song's id changed (its first save answered): the recording playing for it follows the new id.
        case songRenamed(from: String, to: String)
        /// A screen shows this song now (nil: no song is shown). A recording for another song does not go on: a start in flight is
        /// stopped, one that plays is paused and stays this song's, so coming back finds it paused.
        case shown(songID: String?)
        /// The click track sounds. A streamed recording never sounds under it (Spotify's developer policy III.7, Apple's DPLA 3.3.6(D)): a
        /// start in flight is stopped and one that plays is paused, as when its song leaves the screen.
        case clickSounds
        /// Stage mode's pad starts. The pad lets other apps' audio play along, so the recording is quieted as for the click (Spotify's
        /// developer policy III.7); a recording started after the pad fades the pad instead (`StageView`).
        case padStarted
    }

    /// The song of the latest start, and the player that plays it.
    private(set) var songID: String?
    private(set) var service: RecordingService?
    /// The version the latest start plays.
    private var mode: RecordingMode = .recording
    private var phase: RecordingPhase = .idle
    /// The second a lost recording picks up at, from the lost link until the resumed recording sounds there. `.start` forgets it: a start
    /// from the stage control's Play again, or a new pick, begins at 0.
    private(set) var keptSecond: TimeInterval?
    /// Whether the person dragged the bar while the link was lost: only then does a reconnect move the track, since Spotify's own second
    /// is the right one for a song that played or was paused elsewhere meanwhile. Cleared with the kept second.
    private(set) var keptSecondMoved = false
    /// Whether the player plays another track than the song's pick, which the bar offers to keep or leave. Cleared by every start, stop,
    /// failure and lost link: the pick that is gone has nothing to go back to.
    private(set) var movedOn = false
    /// Counts the starts, so a start that answers after a newer one began knows it is late.
    private(set) var generation = 0
    /// Stops a player; the session calls the one that is not playing the new recording.
    private var stoppers: [RecordingService: () -> Void] = [:]
    /// Pauses a player, keeping its recording; the session calls it when its song leaves the screen.
    private var pausers: [RecordingService: () -> Void] = [:]

    /// Where this song's recording stands.
    func phase(for id: String) -> RecordingPhase { songID == id ? phase : .idle }

    /// Whether this song's bar stays on screen: the recording plays, its link was lost (the bar keeps the second it reached), or Play on such a
    /// bar started it again.
    func showsBar(for id: String) -> Bool {
        switch phase(for: id) {
        case .playing, .linkLost: true
        case .starting: keptSecond != nil
        case .idle, .problem: false
        }
    }

    /// Whether `service` is the player of the recording now.
    func plays(_ service: RecordingService) -> Bool { self.service == service }

    /// The version that plays this song's recording (starting, playing or with a lost link); nil when nothing plays for it.
    func version(for id: String) -> RecordingMode? { phase(for: id) == .idle ? nil : mode }

    func register(_ service: RecordingService, stop: @escaping () -> Void, pause: (() -> Void)? = nil) {
        stoppers[service] = stop
        pausers[service] = pause
    }

    /// Applies an event. Returns the start's number for `.start`, so its caller can tell later whether it was replaced.
    @discardableResult
    func handle(_ event: Event) -> Int {
        switch event {
        case .start(let id, let service, let mode):
            // A recording from the other player stops: two recordings never sound together, and the strip shows one.
            if let other = self.service, other != service { stoppers[other]?() }
            generation += 1
            songID = id
            self.service = service
            self.mode = mode
            phase = .starting
            keptSecond = nil
            keptSecondMoved = false
            movedOn = false
        case .playing(let service):
            // A late push from a recording that failed or was stopped must not bring it back.
            guard self.service == service, phase != .idle, !isProblem else { break }
            phase = .playing
        case .linkLost(let service, let at):
            guard self.service == service else { break }
            switch phase {
            case .playing:
                phase = .linkLost
                keptSecond = at
                keptSecondMoved = false
                movedOn = false
            // The player was asked to start and never answered: the person is told, not left waiting.
            case .starting:
                phase = .problem(.message(String(localized: "Could not reach the recording. Try Play again.")))
                keptSecond = nil
                keptSecondMoved = false
            case .idle, .linkLost, .problem: break
            }
        case .resume(let service):
            guard self.service == service, phase == .linkLost, keptSecond != nil else { break }
            generation += 1
            phase = .starting
        case .keptSecond(let second):
            guard keptSecond != nil else { break }
            keptSecond = second
            keptSecondMoved = true
        case .resumeDone:
            keptSecond = nil
            keptSecondMoved = false
        case .movedOn(let service):
            guard self.service == service, phase == .playing else { break }
            movedOn = true
        case .movedOnSettled(let service):
            guard self.service == service else { break }
            movedOn = false
        case .failed(let start, let service, let problem):
            // Only the start that is current can fail: a failure that answers after a newer start changes nothing.
            guard generation == start, self.service == service else { break }
            phase = .problem(problem)
            keptSecond = nil
            keptSecondMoved = false
            movedOn = false
        case .songRenamed(let old, let new):
            if songID == old { songID = new }
        case .stopped(let service):
            guard self.service == service else { break }
            // A start that is still waiting for its token or its queue is late from now on: it must not sound.
            generation += 1
            songID = nil
            self.service = nil
            phase = .idle
            keptSecond = nil
            keptSecondMoved = false
            movedOn = false
        case .shown(let shown):
            guard let service, let playing = songID, playing != shown else { break }
            quiet(service)
        case .clickSounds, .padStarted:
            guard let service else { break }
            quiet(service)
        }
        return generation
    }

    private func quiet(_ service: RecordingService) {
        switch phase {
        case .starting: stoppers[service]?()
        case .playing, .linkLost: pausers[service]?()
        case .idle, .problem: break
        }
    }

    /// Whether a recording is starting or playing, which the click must not sound with.
    var isSounding: Bool { phase == .starting || phase == .playing }

    /// Whether a recording is on its way to sounding: the player's paused state still describes what it played before.
    var isStarting: Bool { phase == .starting }

    /// Whether the recording sounds now: starting, or playing and not paused on the player that plays it (`paused` reads that player).
    func sounds(paused: (RecordingService) -> Bool?) -> Bool {
        guard isSounding, let service else { return false }
        if isStarting { return true }
        return paused(service) != true
    }

    private var isProblem: Bool { if case .problem = phase { true } else { false } }

    /// Whether the start numbered `generation` is still the newest.
    func isCurrent(_ generation: Int) -> Bool { self.generation == generation }

    // MARK: Which service plays a song

    /// What plays a song: a Spotify track or an Apple Music one.
    enum Source: Equatable {
        case spotify(uri: String)
        case appleMusic(AppleMusicTrack)

        var service: RecordingService {
            switch self {
            case .spotify: .spotify
            case .appleMusic: .appleMusic
            }
        }
    }

    /// What plays a song and which version it is.
    struct Choice: Equatable {
        var source: Source
        var mode: RecordingMode
    }

    /// Spotify plays the song's remembered track when this person is connected to it; otherwise Apple Music plays the remembered track
    /// when it is allowed with a subscription. nil when neither can. Of the song's two picks, the version the person chose last plays
    /// (the sing-along one, once picked), and the recording plays when the sing-along one has no pick on this service.
    static func choice(for songID: String, spotifyConnected: Bool, appleReady: Bool, remembered: RememberedRecordings = RememberedRecordings()) -> Choice? {
        let last = remembered.mode(for: songID)
        func pick(_ mode: RecordingMode) -> Choice? {
            Self.pick(for: songID, mode: mode, spotifyConnected: spotifyConnected, appleReady: appleReady, remembered: remembered).map {
                Choice(source: $0, mode: mode)
            }
        }
        return pick(last) ?? (last == .singAlong ? pick(.recording) : nil)
    }

    static func source(for songID: String, spotifyConnected: Bool, appleReady: Bool, remembered: RememberedRecordings = RememberedRecordings()) -> Source? {
        choice(for: songID, spotifyConnected: spotifyConnected, appleReady: appleReady, remembered: remembered)?.source
    }

    /// The pick of exactly this mode on the service that plays; no fallback to the other one.
    static func pick(
        for songID: String, mode: RecordingMode, spotifyConnected: Bool, appleReady: Bool, remembered: RememberedRecordings = RememberedRecordings()
    ) -> Source? {
        if spotifyConnected { return remembered.playableURI(for: songID, mode: mode).map(Source.spotify) }
        if appleReady { return remembered.appleTrack(for: songID, mode: mode).map(Source.appleMusic) }
        return nil
    }

    // MARK: The stage play control

    /// What the stage play control does when tapped.
    enum StageAction: Equatable {
        case start(Choice)
        /// Pause or resume the player that plays it (the one the session names, not the one the settings would pick now).
        case toggle(RecordingService)
        case wait
    }

    enum StageLabel: Equatable { case play, pause, starting, playAgain, failed }

    struct StageControl: Equatable {
        var action: StageAction
        var label: StageLabel
        /// The version the button plays or pauses.
        var mode: RecordingMode
    }

    /// The stage button for a song: what a tap does and what it says, from the session's phase. `choice` is what the settings would play
    /// now, `paused` whether the player that plays is paused. nil hides the button: nothing plays and nothing can.
    func control(for id: String, choice: Choice?, paused: Bool) -> StageControl? {
        let shown = version(for: id) ?? choice?.mode ?? .recording
        switch phase(for: id) {
        case .starting: return StageControl(action: .wait, label: .starting, mode: shown)
        case .playing:
            guard let service else { return nil }
            return StageControl(action: .toggle(service), label: paused ? .play : .pause, mode: shown)
        case .linkLost: return choice.map { StageControl(action: .start($0), label: .playAgain, mode: shown) }
        case .problem: return choice.map { StageControl(action: .start($0), label: .failed, mode: $0.mode) }
        case .idle: return choice.map { StageControl(action: .start($0), label: .play, mode: $0.mode) }
        }
    }

    /// Test launches only: a recording already playing for the song.
    func showDemo(songID: String, service: RecordingService) {
        handle(.start(songID: songID, service: service))
        handle(.playing(service))
    }
}
