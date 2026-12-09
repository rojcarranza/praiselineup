import Foundation

/// Looping one section on the song page while its click or band plays, and the tempo ladder that climbs to the song's tempo a pass at a time
/// (PLS-751, PRD 6.1 C). One value holds where it is and `handle` makes every move; what the page must do comes back as effects.
/// It sits behind a feature switch (TECH-SPEC section 13) that stays off until the owner turns it on. Stage mode never loops.
struct PracticeLoop: Equatable {
    /// The feature switch, read through `AppStatusModel.isEnabled` with the default `fallback: false`.
    static let switchKey = "practice-loop"

    /// Release builds: set to true in the release that shows signed-out people the loop. They have no server switch to read, so they follow
    /// this one (TECH-SPEC section 13). Debug builds turn it on for one run with `-plPracticeLoop`.
    static let releaseEnabled = true

    #if DEBUG
        nonisolated(unsafe) static var forced = CommandLine.arguments.contains("-plPracticeLoop")
        /// A Debug launch with `-plPracticeLoopOff` turns it off whatever the build-time switch says, for the tests of the switch-off look now that
        /// signed-out people have it on.
        nonisolated(unsafe) static var forcedOff = CommandLine.arguments.contains("-plPracticeLoopOff")
    #else
        static let forced = false
        static let forcedOff = false
    #endif

    /// Whether the feature is on: a signed-in person follows the server's switch, their open group's own setting first; a signed-out person
    /// follows the build-time switch, since no server answers them.
    static func isOn(signedIn: Bool, serverSwitch: () -> Bool) -> Bool {
        if forcedOff { return false }
        if forced { return true }
        return signedIn ? serverSwitch() : releaseEnabled
    }

    /// The ladder starts at this share of the target unless the person's saved practice tempo is already closer (the captain's plan: 80%).
    static let startShare = 0.8
    static let defaultStep = 2
    static let steps = 1...10
    /// The slowest start the ladder offers.
    static let slowest = 40

    struct Ladder: Equatable {
        var start: Int
        var step: Int
        /// The song's tempo, or the date's for a song opened from a setlist: the ladder never climbs past it.
        var target: Int
        /// The tempo the click plays now.
        var bpm: Int
        /// Again was pressed during this pass: the next pass keeps `bpm`.
        var holding = false
        var reached: Bool { bpm >= target }
    }

    enum State: Equatable {
        case off
        /// A section's tag was tapped while the click plays: Loop is offered for it.
        case offered(section: Int)
        /// The click and band play `section` over and over; `passes` played through since it started or moved.
        case looping(section: Int, passes: Int, ladder: Ladder?)
    }

    enum Event: Equatable {
        /// A tap on a section's tag while this page's click plays.
        case tagTapped(section: Int)
        /// The offer was not taken in time.
        case offerExpired
        /// Loop was pressed on the offer.
        case loop
        /// The loop played through once more.
        case passEnded
        /// Again on the panel, or a page-turner pedal press.
        case again
        /// The Tempo ladder switch. `target` is the song's tempo here; `saved` the person's practice tempo, if any.
        case ladder(on: Bool, target: Int, saved: Int?)
        case setStart(Int)
        case setStep(Int)
        /// The close button, the click stopping, another song or leaving the page.
        case stop
    }

    enum Effect: Equatable {
        /// Play this section over and over from its first beat.
        case loop(section: Int)
        /// Play the click at this tempo and keep it as the person's practice tempo (never the team's), so the click's bar shows the tempo
        /// that plays and the next session starts there.
        case tempo(Int)
        /// A pass ended and the ladder climbed to this tempo: play it and keep it through `SongPrefs.ladderReached`, which offers Can play when
        /// it is the target.
        case reached(Int)
        /// Play the song through again.
        case endLoop
        /// Count one practice start in the anonymous practice-started signal: a loop when Loop is pressed and a ladder when it is turned on,
        /// never a pass, Again or a move to another section, so a count is a person starting to practise, not how long they stay.
        case count(AnalyticsPractice)
    }

    private(set) var state: State = .off

    var section: Int? {
        switch state {
        case .off: nil
        case .offered(let s): s
        case .looping(let s, _, _): s
        }
    }

    var ladder: Ladder? { if case .looping(_, _, let ladder) = state { ladder } else { nil } }
    var isOffered: Bool { if case .offered = state { true } else { false } }
    var isLooping: Bool { if case .looping = state { true } else { false } }

    @discardableResult
    mutating func handle(_ event: Event) -> [Effect] {
        switch (state, event) {
        case (.off, .tagTapped(let s)), (.offered, .tagTapped(let s)):
            state = .offered(section: s)
        case (.looping(let current, _, let ladder), .tagTapped(let s)):
            // While looping a tap moves the loop: the light alone moving would leave it on a section the band is not playing.
            guard s != current else { return [] }
            state = .looping(
                section: s, passes: 0,
                ladder: ladder.map {
                    var l = $0
                    l.holding = false
                    return l
                })
            return [.loop(section: s)]
        case (.offered, .offerExpired):
            state = .off
        case (.offered(let s), .loop):
            state = .looping(section: s, passes: 0, ladder: nil)
            return [.loop(section: s), .count(.loop)]
        case (.looping(let s, let passes, var ladder?), .passEnded):
            defer { state = .looping(section: s, passes: passes + 1, ladder: ladder) }
            if ladder.holding {
                ladder.holding = false
                return []
            }
            guard !ladder.reached else { return [] }
            ladder.bpm = min(ladder.bpm + ladder.step, ladder.target)
            return [.reached(ladder.bpm)]
        case (.looping(let s, let passes, nil), .passEnded):
            state = .looping(section: s, passes: passes + 1, ladder: nil)
        case (.looping(let s, let passes, var ladder?), .again):
            guard !ladder.reached else { return [] }
            ladder.holding = true
            state = .looping(section: s, passes: passes, ladder: ladder)
        case (.looping(let s, let passes, nil), .ladder(true, let target, let saved)):
            let start = Self.start(target: target, saved: saved)
            state = .looping(section: s, passes: passes, ladder: Ladder(start: start, step: Self.defaultStep, target: target, bpm: start))
            return [.tempo(start), .count(.ladder)]
        case (.looping(let s, let passes, _?), .ladder(false, _, _)):
            state = .looping(section: s, passes: passes, ladder: nil)
        case (.looping(let s, let passes, var ladder?), .setStart(let bpm)):
            ladder.start = min(max(bpm, min(Self.slowest, ladder.target)), ladder.target)
            ladder.bpm = ladder.start
            ladder.holding = false
            state = .looping(section: s, passes: passes, ladder: ladder)
            return [.tempo(ladder.bpm)]
        case (.looping(let s, let passes, var ladder?), .setStep(let step)):
            ladder.step = min(max(step, Self.steps.lowerBound), Self.steps.upperBound)
            state = .looping(section: s, passes: passes, ladder: ladder)
        case (.offered, .stop):
            state = .off
        case (.looping, .stop):
            state = .off
            return [.endLoop]
        default:
            break
        }
        return []
    }

    /// Where the ladder starts: the practice tempo saved last time when it lies between the slowest start and the target, so a session
    /// starts where the last one reached, else 80% of the target.
    static func start(target: Int, saved: Int?) -> Int {
        let low = min(slowest, target)
        if let saved, saved >= low, saved < target { return saved }
        return max(Int((Double(target) * startShare).rounded()), low)
    }
}
