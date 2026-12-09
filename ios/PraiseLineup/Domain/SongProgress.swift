import Foundation

/// A person's own mark on how well they know a song (PLS-975): personal like capo and text size, never shown to a leader or teammate.
/// It is progress only, as the owner chose for practice (PRD 7.1): no points, scores, streaks or percentages.
enum SongProgress: String, Codable, CaseIterable, Identifiable {
    case learning
    case canPlay = "can-play"
    case byHeart = "by-heart"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .learning: String(localized: "Learning")
        case .canPlay: String(localized: "Can play")
        case .byHeart: String(localized: "By heart")
        }
    }

    /// How a song row draws the mark (`PLProgressBadge`).
    var label: PLProgressLabel { PLProgressLabel(title: title, tone: self == .learning ? .neutral : self == .canPlay ? .accent : .solid) }

    /// The feature switch, read through `AppStatusModel.isEnabled` with the default `fallback: false` (TECH-SPEC section 13).
    static let switchKey = "song-progress"

    /// Release builds: set to true in the release that shows signed-out people their marks. They have no server switch to read, so they
    /// follow this one. Debug builds turn it on for one run with `-plSongProgress`.
    static let releaseEnabled = true

    #if DEBUG
        nonisolated(unsafe) static var forced = CommandLine.arguments.contains("-plSongProgress")
        /// A Debug launch with `-plSongProgressOff` turns it off whatever the build-time switch says, for the tests of the switch-off look now that
        /// signed-out people have it on.
        nonisolated(unsafe) static var forcedOff = CommandLine.arguments.contains("-plSongProgressOff")
    #else
        static let forced = false
        static let forcedOff = false
    #endif

    /// A signed-in person follows the server's switch, their open group's own setting first; a signed-out person follows the build-time
    /// switch, since no server answers them.
    static func isOn(signedIn: Bool, serverSwitch: () -> Bool) -> Bool {
        if forcedOff { return false }
        if forced { return true }
        return signedIn ? serverSwitch() : releaseEnabled
    }

    /// The server's copy: "" is a cleared mark, so a clear reaches the person's other devices; a value this build does not know is none.
    init?(server raw: String) {
        guard let mark = SongProgress(rawValue: raw) else { return nil }
        self = mark
    }
}

/// Why the song page offers Can play in one tap. The offer is a suggestion only: the person's tap sets the mark, and nothing lowers one.
enum CanPlayOffer: Codable, Hashable {
    /// The person marked the song ready for a date.
    case ready
    /// The person's practice tempo reached the song's tempo, which it names.
    case tempo(Int)
}

extension SongPrefs {
    /// The Can play offer to show: only while the song is unmarked or Learning, so a higher mark is never offered a lower one.
    var shownOffer: CanPlayOffer? {
        guard let canPlayOffer, progress == nil || progress == .learning else { return nil }
        return canPlayOffer
    }

    /// Saves the tempo a tempo ladder pass reached as the person's practice tempo (the tempo ladder, `PracticeLoop`) against `target`, the tempo the
    /// song plays at for them (the date's tempo for a setlist song). The target itself is kept as none, so the practice tempo follows the team
    /// when it changes, as the dock's tempo buttons keep it. A climb from below to the target offers Can play; the tempo buttons offer nothing.
    mutating func ladderReached(_ bpm: Int, target: Int) {
        let before = practiceBpm ?? target
        practiceBpm = bpm == target ? nil : bpm
        if before < target, bpm >= target, progress == nil || progress == .learning { canPlayOffer = .tempo(target) }
    }
}

extension ChurchStore {
    /// Whether song progress marks are on for this person (`SongProgress.isOn`); the app sets `songProgressSwitch` at launch.
    var songProgressOn: Bool { songProgressSwitch() }

    /// The mark a song row shows: the person's own, while the switch is on.
    func shownProgress(_ id: String) -> PLProgressLabel? { songProgressOn ? prefs(id).progress?.label : nil }

    /// Sets, or with nil clears, the person's mark on a song; it goes to their other devices with their other song settings. Any offer ends.
    func setProgress(_ mark: SongProgress?, for id: String) {
        update(id) {
            $0.progress = mark
            $0.canPlayOffer = nil
        }
    }
}
