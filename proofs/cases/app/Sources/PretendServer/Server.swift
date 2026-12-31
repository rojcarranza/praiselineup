import Foundation

/// The pretend server the random orders play against: two churches, Grace and Hope, with the songs, dates, setlists, events, posts and ready
/// marks of each, and everybody's sign-in. It answers as the backend's own rules say (its repository is praiselineup-backend): who may save what,
/// what a member sees of an edited setlist, a first save sent again, a song saved on an older version, a song a setlist holds. What the real
/// server does is checked in its own repository, not here.
///
/// It counts its changes, and `/changes` answers with what changed after the last count read, so a phone that reads past a change is not sent
/// it again. The real server sends the last two seconds once more, which hides that fault for a moment only.
@MainActor
package final class Server {
    /// The server the phones of this order talk to.
    package static var now = Server(groups: [])

    /// The accounts, by name. An id is the same in every order, so a printed order plays the same again.
    package static let people = [
        "anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11", "cas": "0F4C9A1E-5E0B-4B53-9E53-8B0E3B7A9D21",
        "dana": "5D0C5F0A-7A44-4B8B-9A35-5E9E2B0E6F33",
    ]

    package private(set) var groups: [Group]
    package private(set) var changes = 1
    /// Every save it took, oldest first.
    package private(set) var taken: [Taken] = []
    private var signIns: [String: String] = [:]
    private var idsMade = 0

    package init(groups: [(name: String, members: [Member])]) {
        self.groups = groups.enumerated().map { n, group in
            Group(
                id: "E880D9ED-9385-4F35-9923-A58B20F4C55\(n)", team: "43E725AC-5216-4FA2-8EBD-2C5382BEFE7\(n)", name: group.name,
                code: "RT4MW\(n + 2)", members: group.members)
        }
    }

    // MARK: Connections

    package var offline: Set<String> = []
    /// Whose next save is taken with its answer never heard.
    package var losesAnswerOf: Set<String> = []
    package enum Request: String, Sendable { case saving, reading }
    /// Whose next request of a kind is answered only once the order says so.
    package var holds: [String: Request] = [:]
    /// An answer held back: the phone hears it, or never does.
    package struct Held { package let hear: @MainActor () -> Void, lose: @MainActor () -> Void }
    package var held: [String: Held] = [:]
    /// The order has ended: what a phone still asks is never answered.
    package var isOver = false
    /// Called when an answer is held back.
    package var onHold: (@MainActor (String) -> Void)?
    /// The keys of the saves it took, each with its person and group. A refused save leaves none.
    var saveKeys: Set<String> = []
    /// Whether the save being answered was taken before, by its key: it changes nothing and is answered with what the row says now, whatever it
    /// names. A save with no key, as an app from before the keys sends, is always a new one.
    var isTakenBefore = false
    /// The id of the group open on a person's phone.
    package var openGroup: (String) -> String? = { _ in nil }

    // MARK: What each phone has read

    /// The count at a person's last read of a group's rows of a kind. It counts once the round that read it ends well.
    private var read: [String: Int] = [:]
    private var reading: [String: [String: Int]] = [:]
    private static func name(_ person: String, _ g: Int, _ what: String) -> String { "\(person) \(g) \(what)" }

    func reads(_ person: String, _ g: Int, _ what: String) { reading[person, default: [:]][Self.name(person, g, what)] = changes }
    func unread(_ person: String, _ g: Int, _ what: String) {
        read[Self.name(person, g, what)] = nil
        reading[person]?[Self.name(person, g, what)] = nil
    }
    package func roundEnded(of person: String, well: Bool) {
        if well { read.merge(reading[person] ?? [:]) { $1 } }
        reading[person] = nil
    }
    /// The phone has forgotten what it read: signed out, left the group.
    package func forgetReads(of person: String, in group: Int? = nil) {
        for g in groups.indices where group == nil || g == group {
            for what in ["song", "date", "event", "post", "ready", "members"] { unread(person, g, what) }
        }
    }

    /// Whether the phone has read the group's rows of a kind since the last of them changed. What of a date it gets and shows hangs on the
    /// members and on this person's role too, and those are read apart from the rows.
    package func isRead(_ kind: Kind, in g: Int, by person: String) -> Bool {
        let group = groups[g]
        let last = group.rows.filter { $0.kind == kind }.map(\.changed).max() ?? 0
        guard let rows = read[Self.name(person, g, kind.rawValue)], rows >= last else { return false }
        guard kind == .date else { return true }
        return rows >= group.membersChanged && read[Self.name(person, g, "members"), default: -1] >= group.membersChanged
    }
    package func isReadyRead(in g: Int, by person: String) -> Bool {
        guard let at = read[Self.name(person, g, "ready")] else { return false }
        return at >= (groups[g].ready.map(\.changed).max() ?? 0) && isRead(.date, in: g, by: person)
    }

    // MARK: Changes

    func nextID() -> String {
        idsMade += 1
        return "14F4D73A-BD66-42E5-A0E4-" + String(format: "%012X", idsMade)
    }

    @discardableResult
    package func add(_ kind: Kind, _ words: Words, in g: Int, by author: String, key: String? = nil, _ fill: (inout Row) -> Void = { _ in }) -> Int {
        changes += 1
        var row = Row(kind: kind, id: nextID(), key: key, author: author, words: words, changed: changes)
        fill(&row)
        groups[g].rows.append(row)
        taken.append(
            Taken(
                person: author, group: g, kind: kind, row: row.id, key: key, version: row.version, before: nil, after: row.register,
                part: .words))
        return groups[g].rows.count - 1
    }

    /// One change of one row. A save that changes nothing still counts, as the real server's row time does.
    func change(_ i: Int, in g: Int, by person: String, part: Taken.Part = .words, _ edit: (inout Row) -> Void) {
        let before = groups[g].rows[i].register
        edit(&groups[g].rows[i])
        changes += 1
        groups[g].rows[i].changed = changes
        let row = groups[g].rows[i]
        taken.append(
            Taken(
                person: person, group: g, kind: row.kind, row: row.id, key: row.key, version: row.version, before: before,
                after: row.gone ? nil : row.register, part: part))
    }

    func markReady(_ on: Bool, _ song: String, of person: String, in g: Int) {
        changes += 1
        groups[g].ready.removeAll { $0.song == song && $0.person == person }
        groups[g].ready.append((song, person, on, changes))
    }

    package func setRole(_ role: String, of person: String, in g: Int) {
        // The server keeps the role apart from the rows, so no row is sent again for it.
        guard let i = groups[g].members.firstIndex(where: { $0.name == person }) else { return }
        groups[g].members[i].role = role
        changes += 1
        groups[g].membersChanged = changes
    }

    package func join(_ person: String, in g: Int) {
        guard groups[g].member(person) == nil else { return }
        groups[g].members.append(Member(name: person, role: "member"))
        changes += 1
        groups[g].membersChanged = changes
    }

    /// The parts they had are free again and the ready marks they made are taken back, and the server sends those dates again.
    package func leave(_ person: String, in g: Int) {
        guard groups[g].member(person) != nil else { return }
        for i in groups[g].rows.indices where groups[g].rows[i].roles.contains(where: { $0.person == person }) && !groups[g].rows[i].gone {
            groups[g].rows[i].roles.removeAll { $0.person == person }
            changes += 1
            groups[g].rows[i].changed = changes
        }
        for mark in groups[g].ready where mark.person == person && mark.on { markReady(false, mark.song, of: person, in: g) }
        groups[g].members.removeAll { $0.name == person }
        changes += 1
        groups[g].membersChanged = changes
    }

    // MARK: Sign-ins

    func signIn(_ person: String) -> String {
        idsMade += 1
        let token = "sign-in \(idsMade)"
        signIns[token] = person
        return token
    }
    func person(of token: String) -> String? { signIns[token] }
    func endSignIn(_ token: String) { signIns[token] = nil }
    /// The server ends every sign-in of this person, as after they erased another phone.
    package func endSignIns(of person: String) { signIns = signIns.filter { $0.value != person } }

    // MARK: Times

    static let start = Date(timeIntervalSince1970: 1_793_357_754)
    package static func iso(_ count: Int) -> String { format.string(from: start.addingTimeInterval(Double(count))) }
    static func count(at time: String) -> Int? { format.date(from: time).map { Int($0.timeIntervalSince(start).rounded()) } }
    private static let format = ISO8601DateFormatter()
}
