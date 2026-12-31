import Foundation

/// A church event's way to the church (PLS-529 change C, the captain's answer event_refused = marked). One value on each event, moved only by
/// `after(_:)`: `queued` (made here, waiting to be sent), `sending` (on its way, or stopped without an answer: the server may have it), `sent`
/// (the server has it and gave it its own id) and `refused` (the server turned it down for good: it stays on the leader's Schedule, marked
/// Not sent, with Edit and Delete). Deleting an event that was refused or never went only drops it.
public enum EventDelivery: Codable, Hashable, Sendable {
    case queued, sending, sent
    case refused(String)

    public enum Event: Equatable, Sendable {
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
    public var refusal: String? { if case .refused(let why) = self { why } else { nil } }

    public func after(_ event: Event) -> EventDelivery {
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
public struct GroupEvent: Codable, Hashable, Identifiable, Sendable {
    /// The server's id once it has the event; until then a local id from `GroupEvent.newLocalID()`, which is also the key that makes a send
    /// repeated after a timeout or a kill the same save (`clientID`).
    public var id: String
    public var title: String
    public var startsAt: Date
    public var endsAt: Date?
    public var place: String
    public var note: String
    /// How the event is getting to the church. Missing in an event saved before this existed: `deliveryState` reads a server id as sent and a
    /// local id as queued. Moved only by `move(_:)`.
    public private(set) var delivery: EventDelivery?

    public var deliveryState: EventDelivery { delivery ?? (isOnServer ? .sent : .queued) }
    public mutating func move(_ event: EventDelivery.Event) { delivery = deliveryState.after(event) }

    public static let titleLimit = 80
    public static let placeLimit = 120
    public static let noteLimit = 1000

    /// An event the server has not heard of: "local-" and a UUID, 42 characters, inside the server's 64 for a client id.
    public static func newLocalID() -> String { "local-\(UUID().uuidString)" }
    public static func isServerID(_ id: String) -> Bool { UUID(uuidString: id) != nil }
    public var isOnServer: Bool { Self.isServerID(id) }

    /// When it ends, or 90 minutes after it starts when no end is set, as a service does in the calendar (`GroupDate.length`).
    public var end: Date { endsAt ?? startsAt.addingTimeInterval(GroupDate.length) }

    /// "Thu 24 Dec" and "19:00", in the calendar and language the phone uses, as a date's are (`GroupDate.longDate`).
    public var day: String { GroupDate(id: id, date: startsAt).longDate }
    public var time: String { GroupDate(id: id, date: startsAt).time }

    /// "19:00 to 20:30", or just the start when no end is set.
    public var timeRange: String {
        guard let endsAt else { return time }
        return String(localized: "\(time) to \(GroupDate(id: id, date: endsAt).time)")
    }

    public init(id: String, title: String, startsAt: Date, endsAt: Date? = nil, place: String = "", note: String = "") {
        self.id = id
        self.title = title
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.place = place
        self.note = note
    }

    public init(_ dto: GroupEventDTO) {
        self.init(id: dto.id.uuidString, title: dto.title, startsAt: dto.startsAt, endsAt: dto.endsAt, place: dto.place, note: dto.note)
    }

    /// The words that differ from `other`'s. A request drops the part of a second a time has, so times are compared without it.
    public func words(otherThan other: GroupEvent) -> Set<EventWord> {
        func second(_ date: Date?) -> TimeInterval? { date?.timeIntervalSince1970.rounded(.down) }
        return Set(
            EventWord.allCases.filter { word in
                switch word {
                case .title: title != other.title
                case .time: second(startsAt) != second(other.startsAt) || second(endsAt) != second(other.endsAt)
                case .place: place != other.place
                case .note: note != other.note
                }
            })
    }
}

/// The words of a church event a leader edits. The start and the end are one: a new start sent alone could come after the end another leader set.
public enum EventWord: String, Codable, CaseIterable, Sendable { case title, time, place, note }

/// `GET churches/{id}/events`, an event in `/changes` (a deleted one has `deletedAt` and empty words) and the answer to a save.
public struct GroupEventDTO: Codable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var startsAt: Date
    public var endsAt: Date?
    public var place: String
    public var note: String
    public var updatedAt: Date?
    public var deletedAt: Date?
}

/// `POST churches/{id}/events`. `clientID` is the event's local id: sent again after a kill mid-send, the server answers with the event it already has.
public struct GroupEventBody: Encodable, Sendable {
    public var title: String
    public var startsAt: Date
    public var endsAt: Date?
    public var place: String
    public var note: String
    public var clientID: String

    public init(title: String, startsAt: Date, endsAt: Date? = nil, place: String, note: String, clientID: String) {
        self.title = title
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.place = place
        self.note = note
        self.clientID = clientID
    }
}

/// `PATCH churches/{id}/events/{eventID}`: the words edited here. The server leaves a word it is not sent as it is, so a phone that has not read
/// another leader's change to the others puts nothing back. A missing end is sent as null, which takes a set end away.
public struct GroupEventPatch: Encodable, Sendable {
    public var event: GroupEvent
    public var words: Set<EventWord>

    public enum CodingKeys: String, CodingKey, Sendable { case title, startsAt, endsAt, place, note }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if words.contains(.title) { try c.encode(event.title, forKey: .title) }
        if words.contains(.time) {
            try c.encode(event.startsAt, forKey: .startsAt)
            if let end = event.endsAt { try c.encode(end, forKey: .endsAt) } else { try c.encodeNil(forKey: .endsAt) }
        }
        if words.contains(.place) { try c.encode(event.place, forKey: .place) }
        if words.contains(.note) { try c.encode(event.note, forKey: .note) }
    }

    public init(event: GroupEvent, words: Set<EventWord>) {
        self.event = event
        self.words = words
    }
}

/// `GET`/`POST churches/{id}/calendar-link`: the address the congregation adds to their calendar, from the server's own root.
public struct CalendarLinkDTO: Codable, Hashable, Sendable {
    public var path: String
    public var token: String
    public var createdAt: Date?
}
