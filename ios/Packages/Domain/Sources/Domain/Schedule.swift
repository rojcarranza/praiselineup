import Foundation

/// A person on the team (PRD 7.5 sample data). `role` is the line under their name, "Leader · Acoustic guitar".
public struct Member: Hashable, Identifiable, Sendable {
    public var name: String
    public var role: String
    /// Who they are (PLS-587): a member of a group on the server by their account, since two can share a name; the sample band by name.
    public var key: PersonKey
    public var id: PersonKey { key }

    public init(name: String, role: String, key: PersonKey? = nil) {
        self.name = name
        self.role = role
        self.key = key ?? .name(name)
    }

    public var firstName: String { String(name.split(separator: " ").first ?? Substring(name)) }
    public var isLeader: Bool { role.hasPrefix("Leader") }
    /// "Leader" or "Member", as Settings and the iPad sidebar show it under the name (design SettingsScreen, IPadApp).
    public var roleLabel: String { isLeader ? String(localized: "Leader") : String(localized: "Member") }
}

/// The parts a service needs filled, in the design's order, with their icons.
public enum DateRole: String, CaseIterable, Codable, Identifiable, Sendable {
    case leader = "Leader"
    case acousticGuitar = "Acoustic guitar"
    case keys = "Keys"
    case drums = "Drums"
    case bass = "Bass"
    case vocals = "Vocals"
    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .leader: "flag"
        case .acousticGuitar, .bass: "guitar"
        case .keys: "piano"
        case .drums: "drum"
        case .vocals: "mic-vocal"
        }
    }
}

/// How far a date's setlist is. One value, one function (`after`) for every move, so the editor, the Schedule and the team read the same phase.
/// The raw values are the ones saved before `publishing` and `editWaiting` existed, so a saved file reads as it was.
public enum SetlistPhase: String, Codable, Sendable {
    /// No songs, and the team sees none.
    case none
    /// Songs saved on this device (and on the server), never shown to the team.
    case draft
    /// Publish was tapped and the server has not answered yet: the team does not see the songs.
    case publishing
    /// The team sees the songs.
    case published
    /// A leader edited a published setlist and has not published the edit: the team still sees the earlier setlist (PLS-492, answer edited_badge).
    case editWaiting
    /// Publish was tapped on an edit and the server has not answered yet: the team still sees the earlier setlist.
    case publishingEdit

    /// What happens to a setlist (PLS-374, PLS-492).
    public enum Event: Equatable, Sendable {
        /// A leader changed the setlist, which now holds this many songs. `keptForTeam` is whether a team on the server keeps reading the
        /// earlier setlist meanwhile; with no server there is no team, so the edit makes a draft.
        case edited(songCount: Int, keptForTeam: Bool)
        case publishTapped
        /// The server took a publish while another, asked for by an edit made since, still waits: the team reads the setlist as it was before
        /// that edit, and the phone goes on saying Publishing until the last publish is taken.
        case earlierPublished
        /// The server took the publish, or this group has no server to ask.
        case serverPublished
        /// The server refused the publish for good, or an edit it was to show the team.
        case publishRefused
        /// The server's copy arrived: when it was published (nil while an edit waits or when it never was), when it was first published
        /// (nil when it never was), and how many songs it holds.
        case pulled(publishedAt: Date?, firstPublishedAt: Date?, songCount: Int)
    }

    /// The phase after an event. An edit to a published setlist leaves an edit waiting, which the team does not see until the leader publishes
    /// again; an edit made while a publish waits leaves it waiting, since the edit goes to the team with a publish too. Taking out the last
    /// song is an edit like any other then: only a setlist the team never saw is none once it holds no song.
    public func after(_ event: Event) -> SetlistPhase {
        switch (self, event) {
        case (_, .edited(let count, let keptForTeam)): edited(count: count, keptForTeam: keptForTeam)
        case (.none, .publishTapped): .none
        case (.editWaiting, .publishTapped), (.publishingEdit, .publishTapped): .publishingEdit
        case (_, .publishTapped): .publishing
        case (.none, .earlierPublished): .none
        case (_, .earlierPublished): .publishingEdit
        case (_, .serverPublished): .published
        case (.publishing, .publishRefused): .draft
        case (.publishingEdit, .publishRefused): .editWaiting
        case (_, .publishRefused): self
        case (_, .pulled(let publishedAt, let firstPublishedAt, let count)):
            if publishedAt != nil {
                .published
            } else if self == .publishing || self == .publishingEdit {
                self
            } else if firstPublishedAt != nil {
                .editWaiting
            } else if count == 0 {
                .none
            } else {
                .draft
            }
        }
    }

    private func edited(count: Int, keptForTeam: Bool) -> SetlistPhase {
        switch self {
        case .publishing, .publishingEdit, .editWaiting: self
        case .published where keptForTeam: .editWaiting
        case .none, .draft, .published: count == 0 ? .none : .draft
        }
    }

    /// Whether the team reads a setlist for this date: it is published, or it was and an edit waits (they read the earlier one).
    public var teamSees: Bool { self == .published || self == .editWaiting || self == .publishingEdit }

    /// Whether a publish waits for the server's answer.
    public var isPublishing: Bool { self == .publishing || self == .publishingEdit }

    /// Whether the lineup save tells the server to keep the date published: an edit has already moved the phase, so a save sent while the phone
    /// still holds the setlist published changes nothing the team may not read yet. It is one that only fetches the songs' places for a tempo,
    /// a key or a ready mark, or a removed set's, queued by a version of the app that sent the setlist with it.
    public var keepsPublishedOnSend: Bool { self == .published }
}

/// What a date is (PRD M): a church's service, or a band's gig or rehearsal.
public enum DateKind: String, Codable, CaseIterable, Sendable {
    case service, gig, rehearsal
    public var title: String {
        switch self {
        case .service: String(localized: "Service")
        case .gig: String(localized: "Gig")
        case .rehearsal: String(localized: "Rehearsal")
        }
    }

    /// The kinds a group's dates take, the usual one first. The server enforces the same rule: a church's dates are services, a band's are
    /// gigs or rehearsals. The date form and Home read it here so none sends a kind the server refuses.
    public static func allowed(in group: GroupKind) -> [DateKind] {
        group == .band ? [.gig, .rehearsal] : [.service]
    }

    /// Whether a date of this kind has sets. The server refuses sets on a service.
    public var takesSets: Bool { self != .service }

    /// This kind if the group's dates take it, else the group's usual one: a service stored on a band's date opens as a gig, a gig on a church's as a service.
    public func resolved(in group: GroupKind) -> DateKind {
        Self.allowed(in: group).contains(self) ? self : Self.allowed(in: group)[0]
    }
}

/// One set of a gig: its name and how many minutes the leader plans it for ("Set 1, 45 minutes").
public struct GigSet: Hashable, Codable, Sendable {
    public var name: String
    public var minutes: Int

    /// The name a person reads. A set kept under its default "Set 2" is saved in English and shown in the phone's language; a name the leader typed shows as typed.
    public static func displayName(_ name: String) -> String {
        if name.hasPrefix("Set "), let n = Int(name.dropFirst(4)), name == "Set \(n)" { return String(localized: "Set \(n)") }
        return name
    }

    public init(name: String, minutes: Int) {
        self.name = name
        self.minutes = minutes
    }
}

/// Someone without the app who has a part on a date, as the server named them there.
public struct ServedPerson: Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

/// One Sunday, gig or rehearsal on the schedule: when it is, how far its lineup is, and who plays what (nil means unassigned).
public struct GroupDate: Identifiable, Hashable, Codable, Sendable {
    /// A service runs an hour and a half (the lineup has no end time).
    public static let length: TimeInterval = 90 * 60

    public var id: String
    public var date: Date
    public var lineup: SetlistPhase = .none
    /// Part name to who plays it: a member's account, or the name of a person without the app (PLS-587).
    public var assignments: [String: PersonKey] = [:]
    public var kind: DateKind = .service
    public var place = ""
    /// A gig's sets in order. Empty means one set with no name: a service, or a rehearsal that plays straight through.
    public var sets: [GigSet] = []
    /// The people without the app the server last named on this date, by part. `assignments` holds only a name, which a removed person may
    /// share with somebody added since.
    public var people: [String: ServedPerson] = [:]

    /// English dates read the British way (24-hour clock, Sunday 1 November); any other language reads in the phone's own language.
    public static var displayLocale: Locale {
        Locale.current.language.languageCode?.identifier == "en" ? Locale(identifier: "en_GB") : Locale.current
    }

    /// The calendar `displayLocale` writes dates in, in the phone's time zone: Gregorian on an English phone, even one set to the
    /// Japanese or Buddhist calendar, so a year read from it belongs to the month names and days the dates show.
    public static var displayCalendar: Calendar {
        var calendar = displayLocale.calendar
        calendar.timeZone = .current
        return calendar
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = displayLocale
        f.dateFormat = format
        return f
    }
    private static let short = formatter("EEE d MMM")
    private static let long = formatter("EEEE d MMMM")
    private static let clock = formatter("HH:mm")
    private static let month = formatter("MMMM")

    /// "Sun 1 Nov"
    public var shortDate: String { Self.short.string(from: date) }
    /// "Sunday 1 November"
    public var longDate: String { Self.long.string(from: date) }
    /// "10:00"
    public var time: String { Self.clock.string(from: date) }
    public var monthName: String { Self.month.string(from: date) }

    /// Whether the server counts this date as past: it keeps who served on one, and frees one still to start of somebody who goes.
    public func hasStarted(at now: Date) -> Bool { date < now }

    /// The server's id of the person of this name on this date. One moved to another part here keeps it, unless two there share the name.
    public func personID(named name: String, for part: String) -> UUID? {
        if let person = people[part], person.name == name { return person.id }
        let ids = Set(people.values.filter { $0.name == name }.map(\.id))
        return ids.count == 1 ? ids.first : nil
    }

    public func member(for part: String) -> PersonKey? { assignments[part] }
    /// Who leads the singing on this date: its Leader, or, where no one leads it (a band has no Leader role), its Vocals player.
    public var lead: PersonKey? { assignments[DateRole.leader.rawValue] ?? assignments[DateRole.vocals.rawValue] }
    /// The parts this person plays on this date, in the group's order, then any part the group no longer lists.
    public func roles(of person: PersonKey, in parts: [String] = DateRole.allCases.map(\.rawValue)) -> [String] {
        let listed = parts.filter { assignments[$0] == person }
        return listed + assignments.filter { $0.value == person && !parts.contains($0.key) }.keys.sorted()
    }
    public func openRoles(in parts: [String]) -> Int { parts.filter { assignments[$0] == nil }.count }
    /// How many sets a lineup is divided into: at least one.
    public var setCount: Int { max(sets.count, 1) }
    public var isGig: Bool { kind == .gig }
    /// "Set 1" for the set at that index, or the leader's own name for it.
    public func setName(_ index: Int) -> String { sets.indices.contains(index) ? GigSet.displayName(sets[index].name) : String(localized: "Set \(index + 1)") }
    public func setMinutes(_ index: Int) -> Int? { sets.indices.contains(index) ? sets[index].minutes : nil }

    /// "Friday 6 November · 20:30", the line above a date's title.
    public var whenLine: String { "\(longDate) · \(time)" }

    /// A date at the service's hour on that day. The numbers are Gregorian, so they are read in the Gregorian calendar where the phone
    /// is: in the phone's own Japanese or Buddhist calendar, 2026 is another year and 1 November no Sunday.
    public static func sunday(year: Int, month: Int, day: Int, hour: Int = 10) -> Date {
        Calendar.gregorianHere.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .now
    }

    public init(
        id: String, date: Date, lineup: SetlistPhase = .none, assignments: [String: PersonKey] = [:], kind: DateKind = .service, place: String = "",
        sets: [GigSet] = [], people: [String: ServedPerson] = [:]
    ) {
        self.id = id
        self.date = date
        self.lineup = lineup
        self.assignments = assignments
        self.kind = kind
        self.place = place
        self.sets = sets
        self.people = people
    }
}

extension Calendar {
    /// The Gregorian calendar in the phone's time zone, whichever calendar the phone is set to: for dates written as Gregorian numbers,
    /// such as the server's day names and the sample church's Sundays.
    public static var gregorianHere: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }
}

/// New Life Church's Sunday band and its November schedule, as the design's sample data shows them (PRE-9 assumption 2).
extension SampleGroup {
    public static let teamName = "Sunday band"
    public static let runThrough = "9:15"

    public static let people: [Member] = [
        Member(name: "Anna Visser", role: "Leader · Acoustic guitar"),
        Member(name: "Daniel Bakker", role: "Keys"),
        Member(name: "Ruth Jansen", role: "Drums"),
        Member(name: "Mark de Boer", role: "Bass"),
        Member(name: "Esther de Vries", role: "Vocals"),
    ]
    /// People who can be assigned but are not in the Sunday band picture.
    public static let extraPeople = ["Sam Mulder", "Lotte Smit"]

    /// The band grown to that many people, or cut down to them, for pictures and tests of a team of another size (`-plState team=14`).
    /// A church on the server takes its team from its members, whatever their number; the two lists' lengths give each newcomer a name of their own.
    public static func band(of size: Int) -> [Member] {
        let first = ["Sam", "Lotte", "Bram", "Noor", "Thijs", "Eva", "Lars", "Fleur"]
        let last = ["Mulder", "Smit", "Kok", "Dekker", "Vos", "Bos", "Meijer", "Peters", "Hendriks"]
        let newcomers = (0..<max(size - people.count, 0)).map { Member(name: "\(first[$0 % first.count]) \(last[$0 % last.count])", role: "Vocals") }
        return Array((people + newcomers).prefix(max(size, 0)))
    }

    /// Who in the band has marked every lineup song ready, apart from this person, whose own marks decide.
    public static let teammatesReady: [String: Bool] = [
        "Anna Visser": true, "Daniel Bakker": true, "Ruth Jansen": false, "Mark de Boer": true, "Esther de Vries": false,
    ]

    /// This Sunday's lineup, in order.
    public static let lineup = ["holy", "fount", "vision", "well", "grace"]
    /// The sample announcement has no post, so it has this id for the closed set.
    public static let announcementID = "sample-announcement"
    public static let announcement = (from: "Anna Visser", text: String(localized: "Run-through at 9:15. Ruth, the click is on in-ears this week."))
    public static let scriptNote = (
        from: "Anna Visser", text: String(localized: "Pray after Be Thou My Vision, then keys pad into It Is Well. Last chorus a cappella.")
    )

    public static let schedule: [GroupDate] = [
        GroupDate(
            id: "n1", date: GroupDate.sunday(year: 2026, month: 11, day: 1), lineup: .published,
            assignments: [
                "Leader": "Anna Visser", "Acoustic guitar": "Anna Visser", "Keys": "Daniel Bakker", "Drums": "Ruth Jansen", "Bass": "Mark de Boer",
                "Vocals": "Esther de Vries",
            ]),
        GroupDate(
            id: "n8", date: GroupDate.sunday(year: 2026, month: 11, day: 8), lineup: .draft,
            assignments: [
                "Leader": "Anna Visser", "Acoustic guitar": "Anna Visser", "Keys": "Lotte Smit", "Drums": "Ruth Jansen", "Bass": "Mark de Boer",
                "Vocals": "Esther de Vries",
            ]),
        GroupDate(
            id: "n15", date: GroupDate.sunday(year: 2026, month: 11, day: 15),
            assignments: [
                "Leader": "Daniel Bakker", "Acoustic guitar": "Sam Mulder", "Keys": "Daniel Bakker", "Drums": "Ruth Jansen", "Vocals": "Esther de Vries",
            ]),
        GroupDate(
            id: "n22", date: GroupDate.sunday(year: 2026, month: 11, day: 22),
            assignments: [
                "Leader": "Anna Visser", "Acoustic guitar": "Anna Visser", "Keys": "Daniel Bakker", "Bass": "Mark de Boer", "Vocals": "Lotte Smit",
            ]),
    ]
}

extension GroupDate {
    /// A date an earlier version saved has none of the newer fields.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id), date: try c.decode(Date.self, forKey: .date),
            lineup: try c.decodeIfPresent(SetlistPhase.self, forKey: .lineup) ?? .none,
            assignments: try c.decodeIfPresent([String: PersonKey].self, forKey: .assignments) ?? [:],
            kind: try c.decodeIfPresent(DateKind.self, forKey: .kind) ?? .service, place: try c.decodeIfPresent(String.self, forKey: .place) ?? "",
            sets: try c.decodeIfPresent([GigSet].self, forKey: .sets) ?? [],
            people: try c.decodeIfPresent([String: ServedPerson].self, forKey: .people) ?? [:])
    }
}

extension DateRole {
    /// The icon for a part by its name: the six a church starts with keep theirs, a name with a known word gets the nearest, and any other role gets a neutral person.
    /// Instruments come before lead, so Lead guitar gets the guitar and only a lead without an instrument, such as Worship leader, gets the leader's flag.
    public static func icon(forPart name: String) -> String {
        if let known = DateRole(rawValue: name) { return known.icon }
        let n = name.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { n.contains($0) } }
        if has(["drum", "perc"]) { return "drum" }
        if has(["key", "piano", "synth"]) { return "piano" }
        if has(["vocal", "sing", "mic"]) { return "mic-vocal" }
        if has(["guitar", "bass", "ukulele", "banjo", "violin", "cello"]) { return "guitar" }
        if has(["lead"]) { return "flag" }
        if has(["devotion", "prayer", "pray", "reading", "scripture", "bible", "word"]) { return "book-open" }
        if has(["welcome", "host", "greet", "usher", "hospitality"]) { return "hand-heart" }
        if has(["sound", "tech", "mix", "audio", "monitor"]) { return "audio-lines" }
        if has(["slide", "media", "lyric", "projection", "video", "stream"]) { return "presentation" }
        if has(["kid", "youth", "child", "choir", "team"]) { return "users" }
        return "user"
    }
}

/// "3 of 5 songs ready", with the singular for a setlist of one.
public func songsReadyText(_ ready: Int, of songs: Int) -> String {
    songs == 1 ? String(localized: "\(ready) of 1 song ready") : String(localized: "\(ready) of \(songs) songs ready")
}

/// "You're ready: all 5 songs", for a setlist of one "You're ready: the song".
public func allSongsReadyText(_ songs: Int) -> String {
    songs == 1 ? String(localized: "You're ready: the song") : String(localized: "You're ready: all \(songs) songs")
}
