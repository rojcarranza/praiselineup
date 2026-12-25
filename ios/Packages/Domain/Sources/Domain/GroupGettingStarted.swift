import Foundation

/// The steps of the Getting started card on a group's home page (PLS-442): five for a leader, four for a member.
public enum GroupGuideStep: String, CaseIterable, Identifiable, Sendable {
    // A leader's.
    case invite, addSongs, choosePlayers, planDate, buildSetlist, publish
    // A member's.
    case seeSchedule, openSong, markReady, playStage
    public var id: String { rawValue }

    /// Steps that need the group's setlist to be there before a member can do them.
    public var needsSetlist: Bool { self == .openSong || self == .markReady || self == .playStage }
}
