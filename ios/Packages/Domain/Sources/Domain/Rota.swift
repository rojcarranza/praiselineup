import Foundation

/// Who can make one date (PLS-492 change 23): each person on it stands in one of six ways, and the badges count them, so the badge and
/// the role rows never count different people. A can't make it notice takes precedence over away, as the rows always showed.
///
/// A value built for one date from what the screens know (the parts and who plays them, who said they can't make it, who marked the day
/// away); it holds no state of its own, so the only way to a person's standing is `standing(of:)`.
public struct Rota: Equatable, Sendable {
    /// Where one person stands on the date.
    public enum Standing: Equatable, Sendable {
        /// No part, and no word that they cannot come.
        case free
        /// Has a part and can come.
        case playing
        /// Marked the day away, with no part.
        case away
        /// Said they can't make it, with no part (a member of the team who had none).
        case cantMake
        case playingAway
        case playingCantMake

        public var hasPart: Bool { self == .playing || self == .playingAway || self == .playingCantMake }
        public var cannotCome: Bool { self != .free && self != .playing }
        public var saidCantMake: Bool { self == .cantMake || self == .playingCantMake }
        public var markedAway: Bool { self == .away || self == .playingAway }
    }

    private let assignments: [String: PersonKey]
    private let cantMakePeople: Set<PersonKey>
    private let awayPeople: Set<PersonKey>

    /// `assignments` is part to person; `cantMake` the people who told the leader they cannot make it; `away` those who marked the day away.
    /// Each person is a member by account or a person without the app by name (`PersonKey`), so two members who share a name stand apart.
    public init(assignments: [String: PersonKey], cantMake: [PersonKey], away: [PersonKey]) {
        self.assignments = assignments
        cantMakePeople = Set(cantMake)
        awayPeople = Set(away)
    }

    /// Whether the person has a part on the date.
    public func hasPart(_ person: PersonKey) -> Bool { assignments.values.contains(person) }

    public func standing(of person: PersonKey) -> Standing {
        let part = hasPart(person)
        if cantMakePeople.contains(person) { return part ? .playingCantMake : .cantMake }
        if awayPeople.contains(person) { return part ? .playingAway : .away }
        return part ? .playing : .free
    }

    /// The standing of whoever plays a part, `.free` when nobody does.
    public func standing(ofPart part: String) -> Standing { assignments[part].map(standing(of:)) ?? .free }

    /// People with a part who said they can't make it: what the badge counts (answer badge_count, with-a-part).
    public var cantMakeWithPart: [PersonKey] { people(.playingCantMake) }

    /// People with a part who marked the day away and did not say they can't make it.
    public var awayWithPart: [PersonKey] { people(.playingAway) }

    /// Each person once, in the order of the names of their parts.
    private func people(_ standing: Standing) -> [PersonKey] {
        var listed: Set<PersonKey> = []
        return assignments.sorted { $0.key < $1.key }.map(\.value).filter { self.standing(of: $0) == standing && listed.insert($0).inserted }
    }
}
