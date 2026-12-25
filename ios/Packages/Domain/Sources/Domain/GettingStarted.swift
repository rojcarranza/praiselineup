import Foundation

/// The four steps of the Getting started card on a Just me player's Practice (PLS-435, piece 3). With a new player's first songs on
/// (PLS-923), Choose your first songs takes Add a song's place.
public enum GuideStep: String, CaseIterable, Identifiable, Sendable {
    case openSong, addSong, chooseSongs, buildSetlist, playStage
    public var id: String { rawValue }
}

/// What the Getting started card remembers on this device. The steps that can be read from the songs and the setlist are not stored.
public struct GettingStartedState: Codable, Hashable, Sendable {
    public var hidden: Bool?
    public var openedSong: Bool?
    public var playedStage: Bool?
    /// A group's card only: the person started or joined the group after the card shipped, or turned it on in Settings (PLS-442).
    public var enrolled: Bool?
    /// A member's step: the Schedule was opened.
    public var openedSchedule: Bool?
    /// Every step read done once, so the card stays gone for good, whatever is undone later (a setlist edited back to draft, an emptied setlist,
    /// ready marks cleared for the next date).
    public var finished = false

    public init(
        hidden: Bool? = nil, openedSong: Bool? = nil, playedStage: Bool? = nil, enrolled: Bool? = nil, openedSchedule: Bool? = nil, finished: Bool = false
    ) {
        self.hidden = hidden
        self.openedSong = openedSong
        self.playedStage = playedStage
        self.enrolled = enrolled
        self.openedSchedule = openedSchedule
        self.finished = finished
    }
}

extension GettingStartedState {
    /// Every key keeps its name; a field added to `GettingStartedState` must be read here too, or it is lost at the next save.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden)
        openedSong = try c.decodeIfPresent(Bool.self, forKey: .openedSong)
        playedStage = try c.decodeIfPresent(Bool.self, forKey: .playedStage)
        enrolled = try c.decodeIfPresent(Bool.self, forKey: .enrolled)
        openedSchedule = try c.decodeIfPresent(Bool.self, forKey: .openedSchedule)
        finished = try c.decode(.finished, default: false)
    }
}
