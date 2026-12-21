import Foundation

/// The four steps of the Getting started card on a Just me player's Practice (PLS-435, piece 3). With a new player's first songs on
/// (PLS-923), Choose your first songs takes Add a song's place.
enum GuideStep: String, CaseIterable, Identifiable {
    case openSong, addSong, chooseSongs, buildSetlist, playStage
    var id: String { rawValue }
}

/// What the Getting started card remembers on this device. The steps that can be read from the songs and the setlist are not stored.
struct GettingStartedState: Codable, Hashable {
    var hidden: Bool?
    var openedSong: Bool?
    var playedStage: Bool?
    /// A group's card only: the person started or joined the group after the card shipped, or turned it on in Settings (PLS-442).
    var enrolled: Bool?
    /// A member's step: the Schedule was opened.
    var openedSchedule: Bool?
    /// Every step read done once, so the card stays gone for good, whatever is undone later (a setlist edited back to draft, an emptied setlist,
    /// ready marks cleared for the next date).
    var finished = false
}

extension GettingStartedState {
    /// Every key keeps its name; a field added to `GettingStartedState` must be read here too, or it is lost at the next save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden)
        openedSong = try c.decodeIfPresent(Bool.self, forKey: .openedSong)
        playedStage = try c.decodeIfPresent(Bool.self, forKey: .playedStage)
        enrolled = try c.decodeIfPresent(Bool.self, forKey: .enrolled)
        openedSchedule = try c.decodeIfPresent(Bool.self, forKey: .openedSchedule)
        finished = try c.decode(.finished, default: false)
    }
}
