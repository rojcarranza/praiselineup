import Foundation

/// A person's own mark on how well they know a song (PLS-975): personal like capo and text size, never shown to a leader or teammate.
/// It is progress only, as the owner chose for practice (PRD 7.1): no points, scores, streaks or percentages.
public enum SongProgress: String, Codable, CaseIterable, Identifiable, Sendable {
    case learning
    case canPlay = "can-play"
    case byHeart = "by-heart"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .learning: String(localized: "Learning")
        case .canPlay: String(localized: "Can play")
        case .byHeart: String(localized: "By heart")
        }
    }

    /// The server's copy: "" is a cleared mark, so a clear reaches the person's other devices; a value this build does not know is none.
    public init?(server raw: String) {
        guard let mark = SongProgress(rawValue: raw) else { return nil }
        self = mark
    }
}

/// Why the song page offers Can play in one tap. The offer is a suggestion only: the person's tap sets the mark, and nothing lowers one.
public enum CanPlayOffer: Codable, Hashable, Sendable {
    /// The person marked the song ready for a date.
    case ready
    /// The person's practice tempo reached the song's tempo, which it names.
    case tempo(Int)
}

extension SongPrefs {
    /// The Can play offer to show: only while the song is unmarked or Learning, so a higher mark is never offered a lower one.
    public var shownOffer: CanPlayOffer? {
        guard let canPlayOffer, progress == nil || progress == .learning else { return nil }
        return canPlayOffer
    }

    /// Saves the tempo a tempo ladder pass reached as the person's practice tempo (the tempo ladder, `PracticeLoop`) against `target`, the tempo the
    /// song plays at for them (the date's tempo for a setlist song). The target itself is kept as none, so the practice tempo follows the team
    /// when it changes, as the dock's tempo buttons keep it. A climb from below to the target offers Can play; the tempo buttons offer nothing.
    public mutating func ladderReached(_ bpm: Int, target: Int) {
        let before = practiceBpm ?? target
        practiceBpm = bpm == target ? nil : bpm
        if before < target, bpm >= target, progress == nil || progress == .learning { canPlayOffer = .tempo(target) }
    }
}
