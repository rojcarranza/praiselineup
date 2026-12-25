import Foundation

/// Where a drummer's "Save for team" opens from: a chart or Tools in the Library, or a chart opened from a date's setlist.
public enum TempoPlace: Equatable, Sendable {
    case library
    /// This Sunday's lineup, whichever date that is now: its chart, and Tools' click.
    case nextDate
    /// Another date's lineup, a chart opened from that date's page.
    case date(String)
}

/// Where "Save for team" writes the tempo, which is also whether it is offered at all. One value per song and place, answered by
/// `Store.tempoTarget(for:from:)`; `Store.saveTeamTempo(_:for:from:)` is the only writer and moves by it (PLS-492, Team tempo).
public enum TempoTarget: Equatable, Sendable {
    /// The lineup of the date the chart was opened from: the date's tempo, sent as a tempo change. A member may save it too.
    case date
    /// A group song a leader (or a Just me player) changes: the song's own tempo, sent to the group.
    case groupSong
    /// A song of the person's own: saved as any edit of it is, never sent to a group (PLS-487).
    case ownSong
    /// A starter song for a Just me player: the tempo stays on this phone, since nobody else plays it.
    case thisPhone
    /// Nothing to save for the team: a member on a group song, a starter song in a group (as Edit chart does for starter songs),
    /// a parked group's song, a song that left the date's lineup, or a date that has passed.
    case notOffered

    public var isOffered: Bool { self != .notOffered }
}

extension TempoPlace {
    /// The date a place names; nil for the Library and for This Sunday, which is whichever date that is now.
    public var dateID: String? { if case .date(let id) = self { id } else { nil } }
}
