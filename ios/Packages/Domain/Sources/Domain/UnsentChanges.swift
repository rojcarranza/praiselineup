import Foundation

/// The one record of what was changed here and the server has not taken yet: what changed, and what it is counted from. What it changed to is
/// the value this phone holds, so that is not kept twice. A send says both, and the server then writes only what differs between the two
/// (the backend's TECH-SPEC, "Part saves"), so what another phone saved stays. Its answer is weighed against the same record.
///
/// A person's own changes are kept with their data and a group's with the group's. Written only through `handle(_:)`.
public struct UnsentChanges: Codable, Equatable, Sendable {
    /// The away days, as a change waiting to go is counted from them; nil when none waits.
    public private(set) var awayDays: [AwayRange]?
    /// The group's parts list, likewise. Nil also for a change an older version left waiting, which goes as it is.
    public private(set) var parts: [String]?
    /// Each of the person's own songs that waits, by id: as the server last held it, or nil when it never held it as it reads here (a new
    /// song, say), which then goes whole.
    public private(set) var ownSongs: [String: Song?] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        awayDays = try c.decodeIfPresent([AwayRange].self, forKey: .awayDays)
        parts = try c.decodeIfPresent([String].self, forKey: .parts)
        ownSongs = try c.decodeIfPresent([String: Song?].self, forKey: .ownSongs) ?? [:]
    }

    public enum Event: Sendable {
        /// The away days shown here went from one list to another. `heard` is what a first change is counted from.
        case awayChanged(from: [AwayRange], to: [AwayRange], heard: [AwayRange])
        /// The away days are now counted from this list: the one the server was just read to hold, or the one it just took.
        case awayCounted(from: [AwayRange])
        /// Nothing of the away days waits: the server has them or refused them, or they are somebody else's now.
        case awayDropped
        /// The parts list went from one to another. `isWaiting` is whether an earlier change of it still waits.
        case partsChanged(from: [String], to: [String], isWaiting: Bool)
        case partsCounted(from: [String])
        /// The server does not hold this own song as it reads here: it is new, or what was last sent went to somebody else's account.
        case songUnheard(String)
        /// An own song changed here; what it was before counts unless it waits already.
        case songChanged(was: Song)
        /// The server took this copy of the song, which was changed again meanwhile: the rest is counted from it.
        case songCounted(from: Song)
        /// The song waits no more: the server has it as it is here, its copy took its place, or it is gone from this phone.
        case songDropped(String)
    }

    public mutating func handle(_ event: Event) {
        switch event {
        case .awayChanged(let old, let new, let heard): awayDays = (awayDays ?? heard).counting(from: old, to: new)
        case .awayCounted(let list): awayDays = list
        case .awayDropped: awayDays = nil
        case .partsChanged(let old, let new, let isWaiting): parts = (isWaiting ? parts : old)?.counting(from: old, to: new)
        case .partsCounted(let list): parts = list
        case .songUnheard(let id): ownSongs.updateValue(nil, forKey: id)
        case .songChanged(let was): if !ownSongs.keys.contains(was.id) { ownSongs[was.id] = was }
        case .songCounted(let sent): ownSongs[sent.id] = sent
        case .songDropped(let id): ownSongs.removeValue(forKey: id)
        }
    }
}
