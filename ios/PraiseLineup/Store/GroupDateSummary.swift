import Domain
import Foundation

/// One coming date of one group, as Lineup lists it.
struct GroupDateSummary: Codable, Hashable, Identifiable {
    var id: String
    var groupID: UUID
    var date: Date
    /// The part this person plays on that date, if they have one.
    var myPart: String?
    /// Every part this person plays on that date, in the server's order.
    var myParts: [String] = []
    /// What the date is; nil is the group's usual kind, which depends on the group and so has no default of its own.
    var kind: DateKind?
    /// How many songs its setlist holds and how many of them this person has marked ready (nil: not known yet).
    var songs: Int?
    var ready: Int?
}

extension GroupDateSummary {
    /// A field added to `GroupDateSummary` must be read here too: a field left out still compiles, then is lost at the next launch and save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        groupID = try c.decode(UUID.self, forKey: .groupID)
        date = try c.decode(Date.self, forKey: .date)
        myPart = try c.decodeIfPresent(String.self, forKey: .myPart)
        myParts = try c.decode(.myParts, default: [])
        kind = try c.decodeIfPresent(DateKind.self, forKey: .kind)
        songs = try c.decodeIfPresent(Int.self, forKey: .songs)
        ready = try c.decodeIfPresent(Int.self, forKey: .ready)
    }
}
