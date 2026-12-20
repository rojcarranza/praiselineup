import Foundation

/// A church event's way to the church (PLS-529 change C, the captain's answer event_refused = marked). One value on each event, moved only by
/// `after(_:)`: `queued` (made here, waiting to be sent), `sending` (on its way, or stopped without an answer: the server may have it), `sent`
/// (the server has it and gave it its own id) and `refused` (the server turned it down for good: it stays on the leader's Schedule, marked
/// Not sent, with Edit and Delete). Deleting an event that was refused or never went only drops it.
enum EventDelivery: Codable, Hashable {
    case queued, sending, sent
    case refused(String)

    enum Event: Equatable {
        /// The first save of the event starts.
        case sendStarted
        /// The server has the event.
        case accepted
        /// The server refused it for good, with its words.
        case refused(String)
        /// The leader edited a refused event: it waits to be sent again.
        case retried
    }

    /// The server's words when the event was refused.
    var refusal: String? { if case .refused(let why) = self { why } else { nil } }

    func after(_ event: Event) -> EventDelivery {
        switch (self, event) {
        case (.queued, .sendStarted), (.refused, .sendStarted): return .sending
        case (.queued, .accepted), (.sending, .accepted), (.refused, .accepted): return .sent
        case (.queued, .refused(let why)), (.sending, .refused(let why)), (.refused, .refused(let why)): return .refused(why)
        case (.refused, .retried): return .queued
        default: return self
        }
    }
}

/// One church event (PLS-309): a title, a time, a place and a note that every member of a church group sees, kept by the server beside
/// the dates. Not a kind of date: it has no setlist, parts or lineup. Bands have none.
struct ChurchEvent: Codable, Hashable, Identifiable {
    /// The server's id once it has the event; until then a local id from `ChurchEvent.newLocalID()`, which is also the key that makes a send
    /// repeated after a timeout or a kill the same save (`clientID`).
    var id: String
    var title: String
    var startsAt: Date
    var endsAt: Date?
    var place: String
    var note: String
    /// How the event is getting to the church. Missing in an event saved before this existed: `deliveryState` reads a server id as sent and a
    /// local id as queued. Moved only by `move(_:)`.
    private(set) var delivery: EventDelivery?

    var deliveryState: EventDelivery { delivery ?? (isOnServer ? .sent : .queued) }
    mutating func move(_ event: EventDelivery.Event) { delivery = deliveryState.after(event) }

    static let titleLimit = 80
    static let placeLimit = 120
    static let noteLimit = 1000

    /// An event the server has not heard of: "local-" and a UUID, 42 characters, inside the server's 64 for a client id.
    static func newLocalID() -> String { "local-\(UUID().uuidString)" }
    static func isServerID(_ id: String) -> Bool { UUID(uuidString: id) != nil }
    var isOnServer: Bool { Self.isServerID(id) }

    /// When it ends, or 90 minutes after it starts when no end is set, as a service does in the calendar (`CalendarPlan.length`).
    var end: Date { endsAt ?? startsAt.addingTimeInterval(CalendarPlan.length) }

    /// "Thu 24 Dec" and "19:00", in the calendar and language the phone uses, as a date's are (`Service.longDate`).
    var day: String { Service(id: id, date: startsAt).longDate }
    var time: String { Service(id: id, date: startsAt).time }

    /// "19:00 to 20:30", or just the start when no end is set.
    var timeRange: String {
        guard let endsAt else { return time }
        return String(localized: "\(time) to \(Service(id: id, date: endsAt).time)")
    }

    init(id: String, title: String, startsAt: Date, endsAt: Date? = nil, place: String = "", note: String = "") {
        self.id = id
        self.title = title
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.place = place
        self.note = note
    }

    init(_ dto: ChurchEventDTO) {
        self.init(id: dto.id.uuidString, title: dto.title, startsAt: dto.startsAt, endsAt: dto.endsAt, place: dto.place, note: dto.note)
    }
}

/// An event on Lineup, with the church it belongs to.
struct LineupEvent: Identifiable, Hashable {
    var group: GroupInfo
    var event: ChurchEvent
    var id: String { "\(group.id)-\(event.id)" }
}

/// `GET churches/{id}/events`, an event in `/changes` (a deleted one has `deletedAt` and empty words) and the answer to a save.
struct ChurchEventDTO: Codable, Hashable {
    var id: UUID
    var title: String
    var startsAt: Date
    var endsAt: Date?
    var place: String
    var note: String
    var updatedAt: Date?
    var deletedAt: Date?
}

/// `POST churches/{id}/events`. `clientID` is the event's local id: sent again after a kill mid-send, the server answers with the event it already has.
struct ChurchEventBody: Encodable {
    var title: String
    var startsAt: Date
    var endsAt: Date?
    var place: String
    var note: String
    var clientID: String
}

/// `PATCH churches/{id}/events/{eventID}`: every field is sent, and a missing end is sent as null, which takes a set end away.
struct ChurchEventPatch: Encodable {
    var event: ChurchEvent

    enum CodingKeys: String, CodingKey { case title, startsAt, endsAt, place, note }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(event.title, forKey: .title)
        try c.encode(event.startsAt, forKey: .startsAt)
        if let end = event.endsAt { try c.encode(end, forKey: .endsAt) } else { try c.encodeNil(forKey: .endsAt) }
        try c.encode(event.place, forKey: .place)
        try c.encode(event.note, forKey: .note)
    }
}

/// `GET`/`POST churches/{id}/calendar-link`: the address the congregation adds to their calendar, from the server's own root.
struct CalendarLinkDTO: Codable, Hashable {
    var path: String
    var token: String
    var createdAt: Date?
}
