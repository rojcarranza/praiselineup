import Foundation

/// The steps of the Getting started card on a group's home page (PLS-442): five for a leader, four for a member.
enum GroupGuideStep: String, CaseIterable, Identifiable {
    // A leader's.
    case invite, addSongs, choosePlayers, planDate, buildSetlist, publish
    // A member's.
    case seeSchedule, openSong, markReady, playStage
    var id: String { rawValue }

    /// Steps that need the group's setlist to be there before a member can do them.
    var needsSetlist: Bool { self == .openSong || self == .markReady || self == .playStage }
}
