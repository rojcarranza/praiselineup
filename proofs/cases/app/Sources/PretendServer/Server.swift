import Foundation

/// The pretend server the random orders play against: two churches, Grace and Hope, with the songs, dates, setlists, events, posts and ready
/// marks of each, and everybody's sign-in. It answers as the backend's own rules say (its repository is praiselineup-backend): who may save what,
/// what a member sees of an edited setlist, a first save sent again, a song saved on an older version, a song a setlist holds, and what each
/// person keeps for themselves (`OwnThings.swift`).
/// same-answers.sh asks the real server the same and fails on an answer that differs; every change here needs it to pass again.
///
/// It counts its changes, and `/changes` answers with what changed after the last count read, so a phone that reads past a change is not sent
/// it again. The real server sends the last two seconds once more, which hides that fault for a moment only, so
/// same_answers.py reads once those two seconds are over.
@MainActor
package final class Server {
    /// The server the phones of this order talk to.
    package static var now = Server(groups: [])

    /// The accounts, by name. An id is the same in every order, so a printed order plays the same again.
    package nonisolated static let people = [
        "anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11", "cas": "0F4C9A1E-5E0B-4B53-9E53-8B0E3B7A9D21",
        "dana": "5D0C5F0A-7A44-4B8B-9A35-5E9E2B0E6F33",
    ]

    package internal(set) var groups: [Group]
    package internal(set) var changes = 1
    /// Every save it took, oldest first.
    package private(set) var taken: [Taken] = []
    /// Which of those the phone never heard the answer of.
    package var unheard: Set<Int> = []
    /// What each person has in no group.
    package internal(set) var mine: [String: Own] = [:]
    /// The ends of a live set it took: the run the phone asked to end, and the one that ended.
    package internal(set) var endedRuns: [(person: String, asked: String?, ended: String?)] = []
    /// Whether it ends only the run an end names (PL-399).
    package var knowsRuns = false
    private var signIns: [String: (person: String, phone: String)] = [:]
    private var idsMade = 0

    package init(groups: [(name: String, members: [Member])]) {
        self.groups = groups.enumerated().map { n, group in
            Group(
                id: "E880D9ED-9385-4F35-9923-A58B20F4C55\(n)", team: "43E725AC-5216-4FA2-8EBD-2C5382BEFE7\(n)", name: group.name,
                code: "RT4MW\(n + 2)", members: [])
        }
        for (g, group) in groups.enumerated() {
            for var member in group.members {
                changes += 1
                welcome(&member)
                self.groups[g].members.append(member)
            }
            self.groups[g].invites = [Invite(code: self.groups[g].code, role: "member", used: group.members.filter { !$0.leads }.count)]
        }
    }

    // MARK: Connections

    // A phone is named by the first part of its server address (`Link`): one person can be signed in on two.
    package var offline: Set<String> = []
    /// Whose next save is taken with its answer never heard.
    package var losesAnswerOf: Set<String> = []
    package enum Request: String, Sendable { case saving, reading, leaving }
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
    /// Whether it was answered so, with nothing changed for it. The real server does not know the keys yet, so it cannot be asked the same.
    var isSkipped = false
    /// The id of the group open on a phone.
    package var openGroup: (String) -> String? = { _ in nil }

    // MARK: What each phone has read

    /// The count at a phone's last read of a group's rows of a kind. It counts once the round that read it ends well.
    private var read: [String: Int] = [:]
    /// The count at a phone's last read of what is in no group, by what it is. It counts at once: the phone takes each answer as it comes.
    var readOwn: [String: [String: Int]] = [:]
    /// The away days each answer about a person's own gave a phone of theirs.
    package internal(set) var awayAnswers: [(phone: String, person: String, days: Set<String>)] = []
    private var reading: [String: [String: Int]] = [:]
    private static func name(_ phone: String, _ g: Int, _ what: String) -> String { "\(phone) \(g) \(what)" }

    func reads(_ phone: String, _ g: Int, _ what: String) { reading[phone, default: [:]][Self.name(phone, g, what)] = changes }
    func unread(_ phone: String, _ g: Int, _ what: String) {
        read[Self.name(phone, g, what)] = nil
        reading[phone]?[Self.name(phone, g, what)] = nil
    }
    func readAt(_ phone: String, _ g: Int, _ what: String) -> Int? { read[Self.name(phone, g, what)] }
    package func roundEnded(on phone: String, well: Bool) {
        if well { read.merge(reading[phone] ?? [:]) { $1 } }
        reading[phone] = nil
    }
    /// The phone has forgotten what it read: signed out, left the group.
    package func forgetReads(on phone: String, in group: Int? = nil) {
        for g in groups.indices where group == nil || g == group {
            for what in read.keys where what.hasPrefix(Self.name(phone, g, "")) { read[what] = nil }
            reading[phone] = reading[phone]?.filter { !$0.key.hasPrefix(Self.name(phone, g, "")) }
        }
        if group == nil { readOwn[phone] = nil }
    }

    /// Whether the phone has read the group's rows of a kind since the last of them changed. What of a date it gets and shows hangs on the
    /// members and on its person's role too, and those are read apart from the rows.
    package func isRead(_ kind: Kind, in g: Int, on phone: String) -> Bool {
        let group = groups[g]
        let last = group.rows.filter { $0.kind == kind }.map(\.changed).max() ?? 0
        guard let rows = read[Self.name(phone, g, kind.rawValue)], rows >= last else { return false }
        guard kind == .date else { return true }
        return rows >= group.membersChanged && read[Self.name(phone, g, "members"), default: -1] >= group.membersChanged
    }
    /// Whether the phone has read the group's feed since it, or whom its person blocked, last changed: they may block on another phone.
    package func isFeedRead(in g: Int, on phone: String, of person: String) -> Bool {
        isRead(.post, in: g, on: phone) && read[Self.name(phone, g, "post"), default: -1] >= mine[person, default: Own()].blockedChanged
    }
    package func isReadyRead(in g: Int, on phone: String) -> Bool {
        guard let at = read[Self.name(phone, g, "ready")] else { return false }
        let group = groups[g]
        let marks = group.ready + group.kept.map(\.mark) + group.erased.map(\.mark)
        return at >= (marks.map(\.changed).max() ?? 0) && isRead(.date, in: g, on: phone)
    }
    /// Whether the phone has read its person's settings and notes since the last of them changed: those on the group's songs, and the settings
    /// of the Songbook's, which every group's answer brings.
    package func isOwnRead(in g: Int, on phone: String, of person: String) -> Bool {
        guard let at = read[Self.name(phone, g, "own")] else { return false }
        let songs = Set(groups[g].rows.filter { $0.kind == .song }.map(\.id))
        let settings = (settings[person] ?? [:]).filter { songs.contains($0.key) || UUID(uuidString: $0.key) == nil }.map(\.value.changed)
        return at >= (settings + notes.filter { $0.author == person && $0.group == g }.map(\.changed)).max() ?? 0
    }

    // MARK: What a person keeps for themselves

    /// Each person's settings by song: a group's by the server's id, one of the Songbook's by the app's name for it.
    package internal(set) var settings: [String: [String: Settings]] = [:]
    package internal(set) var notes: [Note] = []
    /// Each person's Starter songs switch, once a phone sent it, with the count at which it last changed.
    package internal(set) var showsSongbook: [String: (on: Bool, changed: Int)] = [:]
    /// The count at which each phone last heard the switch.
    var switchHeard: [String: Int] = [:]
    /// Every save it took of the above, oldest first.
    package internal(set) var ownTaken: [OwnSave] = []
    /// What a phone sent to a group about a song that group never had.
    package internal(set) var strays: [String] = []

    /// The answers to these saves reached their phone.
    func heard(_ saves: Range<Int>) { for i in saves { ownTaken[i].isHeard = true } }
    package func isSwitchHeard(on phone: String, of person: String) -> Bool {
        guard let at = switchHeard[phone] else { return false }
        return at >= showsSongbook[person]?.changed ?? 0
    }

    // MARK: Changes

    func note(_ save: Taken) { taken.append(save) }

    func nextID() -> String {
        idsMade += 1
        return "14F4D73A-BD66-42E5-A0E4-" + String(format: "%012X", idsMade)
    }

    /// The next count of changes.
    func counted() -> Int {
        changes += 1
        return changes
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
        groups[g].ready.append(Mark(song: song, person: person, on: on, changed: changes))
    }

    /// The marks on the songs a save took out go, at the time of the save. Members keep those on a song of the copy they read.
    func takeMarks(offSongsOf before: Row, _ i: Int, _ g: Int) {
        let row = groups[g].rows[i]
        let out = before.setlist.songs.map(\.id).filter { id in !row.setlist.songs.contains { $0.id == id } }
        for mark in groups[g].ready where out.contains(mark.song) {
            let isKept = row.copy?.songs.contains { $0.id == mark.song } == true
            if isKept { groups[g].kept.append((row.id, mark)) }
            groups[g].erased.append((Mark(song: mark.song, person: mark.person, on: false, changed: changes), !isKept && !row.hides(mark.song)))
        }
        groups[g].ready.removeAll { out.contains($0.song) }
    }
    /// A publish or the date's removal ends what members kept.
    func releaseKept(_ row: Row, _ g: Int) {
        for (_, mark) in groups[g].kept.filter({ $0.date == row.id }) {
            groups[g].erased.append((Mark(song: mark.song, person: mark.person, on: false, changed: changes), true))
        }
        groups[g].kept.removeAll { $0.date == row.id }
        let read = row.copy?.songs.map(\.id) ?? []
        for n in notes.indices where notes[n].kept.map(read.contains) == true { (notes[n].kept, notes[n].changed) = (nil, changes) }
    }
    /// A publish shows members the marks on songs they had not been shown.
    func showMarks(on before: Row, _ g: Int) {
        for m in groups[g].ready.indices {
            let song = groups[g].ready[m].song
            if before.hides(song), before.setlist.songs.contains(where: { $0.id == song }) { groups[g].ready[m].changed = changes }
        }
    }

    /// Leaders read the same and members read less, so a move between the two has the person's phones read the group's dates and marks anew.
    package func setRole(_ role: String, of person: String, in g: Int) {
        guard let i = groups[g].members.firstIndex(where: { $0.name == person }) else { return }
        note("role", person, in: g, role: role)
        changes += 1
        if (role == "member") == groups[g].members[i].leads { groups[g].members[i].readsChanged = changes }
        if role == "member" { groups[g].members[i].ledUntil = changes }
        groups[g].members[i].role = role
        groups[g].membersChanged = changes
    }

    package func join(_ person: String, in g: Int) {
        note("join", person, in: g)
        takeIn(person, g, by: groups[g].code)
    }
    package func leave(_ person: String, in g: Int) {
        note("leave", person, in: g)
        letGo(person, g)
    }

    func makeInvite(role: String, in g: Int) -> Invite {
        groups[g].invitesMade += 1
        groups[g].invites.append(Invite(code: "\(groups[g].code)N\(groups[g].invitesMade)", role: role))
        return groups[g].invites.last!
    }

    func takeIn(_ person: String, _ g: Int, by code: String) {
        guard groups[g].member(person) == nil, let i = groups[g].invites.firstIndex(where: { $0.code == code }) else { return }
        groups[g].invites[i].used += 1
        changes += 1
        var member = Member(name: person, role: groups[g].invites[i].role)
        welcome(&member)
        // A phone may still hold what they read before they left.
        if let led = groups[g].left.removeValue(forKey: person) {
            member.readsChanged = changes
            if led { member.ledUntil = changes }
        }
        groups[g].members.append(member)
        groups[g].membersChanged = changes
        mine[person, default: Own()].groupsChanged = changes
    }

    /// A first group is green, and each next one has the first color this person's groups do not have yet.
    private func welcome(_ member: inout Member) {
        let taken = groups.compactMap { $0.member(member.name)?.color }
        member.color = ["green", "gold", "teal"].first { !taken.contains($0) }!
        member.joined = changes
    }

    /// The parts they had are free again, what they cannot make goes, the ready marks they made are taken back, and the server sends those dates
    /// again. Somebody without the app who was linked to them goes too.
    func letGo(_ person: String, _ g: Int) {
        guard let member = groups[g].member(person) else { return }
        for i in groups[g].rows.indices where groups[g].rows[i].kind == .date && !groups[g].rows[i].gone {
            let row = groups[g].rows[i]
            let saidSo = row.cantMake.contains(person)
            var isOnIt = saidSo || row.roles.contains { $0.person == person }
            groups[g].rows[i].cantMake.removeAll { $0 == person }
            groups[g].rows[i].roles.removeAll { $0.person == person }
            for mark in groups[g].ready where mark.person == person && mark.on && row.setlist.songs.contains(where: { $0.id == mark.song }) {
                markReady(false, mark.song, of: person, in: g)
                isOnIt = true
            }
            for k in groups[g].kept.indices where groups[g].kept[k].date == row.id && groups[g].kept[k].mark.person == person && groups[g].kept[k].mark.on {
                changes += 1
                (groups[g].kept[k].mark.on, groups[g].kept[k].mark.changed) = (false, changes)
                isOnIt = true
            }
            guard isOnIt else { continue }
            changes += 1
            groups[g].rows[i].changed = changes
            if saidSo { groups[g].rows[i].cantMakeChanged = changes }
        }
        for i in groups[g].guests.indices where groups[g].guests[i].member == person && !groups[g].guests[i].gone {
            changes += 1
            (groups[g].guests[i].gone, groups[g].guests[i].changed) = (true, changes)
        }
        groups[g].left[person] = member.leads || member.ledUntil != nil
        groups[g].members.removeAll { $0.name == person }
        changes += 1
        groups[g].membersChanged = changes
        mine[person, default: Own()].groupsChanged = changes
    }

    // MARK: Sign-ins

    func signIn(_ person: String, on phone: String) -> String {
        idsMade += 1
        let token = "sign-in \(idsMade)"
        signIns[token] = (person, phone)
        return token
    }
    func person(of token: String) -> String? { signIns[token]?.person }
    func endSignIn(_ token: String) { signIns[token] = nil }
    /// The server ends the phone's sign-ins, as after its person erased it from another one.
    package func endSignIns(on phone: String) {
        Self.record?.add(["change": "end sign-ins", "phone": phone])
        signIns = signIns.filter { $0.value.phone != phone }
    }

    // MARK: Times

    static let start = Date(timeIntervalSince1970: 1_793_357_754)
    package static func iso(_ count: Int) -> String { format.string(from: start.addingTimeInterval(Double(count))) }
    static func count(at time: String) -> Int? { format.date(from: time).map { Int($0.timeIntervalSince(start).rounded()) } }
    private static let format = ISO8601DateFormatter()
}
