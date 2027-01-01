import Domain
import Foundation
import PretendServer

@testable import PraiseLineup

/// A fact an order broke, and how.
struct Broken {
    enum Fact { case shown, lost, undone, leaked, asked }
    let fact: Fact, how: String

    init(_ fact: Fact, _ how: String) { (self.fact, self.how) = (fact, how) }
}

/// The facts a random order must keep. It writes down each change a person makes on a screen and checks each save the
/// server takes against them, so it never asks the app what the app meant to do.
@MainActor
final class Facts {
    /// One change a person made that the server has not taken yet.
    struct Change {
        enum What { case made, removed, changed }
        let person: String, group: Int, kind: Kind, row: String, what: What
        /// The words of the row it covers, as `Row.register` names them; one that ends in a space covers each word that starts so, and one that
        /// ends in a song names it by the id the phone had for it.
        var words: Set<String> = []
        /// How the server has these words once it took the change.
        var wanted: Words = [:]
        /// The songs its setlist plays with their notes, each song by the id the phone had for it.
        var songs: [Played]?
        /// Whether only a leader may do it.
        var isLeaders = true
        /// False once it need not reach the server any more.
        var mustArrive = true
        var isTaken = false
        /// A person's away days are the same in every group, and go with their sign-in alone.
        var isAway: Bool { kind == .mine && words.contains { $0.hasPrefix("away:") } }
    }

    /// The run of a live set a leader left.
    struct End { var run: String, person: String, group: Int }

    /// A song of a setlist, and its note.
    struct Played: Equatable { var song: String, note: String }

    var changes: [Change] = []
    let own = OwnFacts()
    private var savesRead = 0
    /// The task that mends a fault this order met, which is why it breaks no fact here.
    var known: String?
    var ends: [End] = []
    var endsRead = 0
    var awayAnswersRead = 0
    /// The people without the app whose end or link is known here.
    var peopleRead: Set<String> = []
    /// The server's id of a row the phone made, by the id the phone gave it.
    private var ids: [String: String] = [:]
    /// The group each typed word was typed in, and by whom.
    private var typed: [String: (group: Int, person: String)] = [:]
    /// The typed words the server ever let each person see.
    private var seen: [String: Set<String>] = [:]
    private struct Song: Hashable { var person: String, group: Int, id: String }
    /// The version of a song a person's unsent changes are made on.
    private var bases: [Song: Int] = [:]

    // MARK: What people do

    /// Somebody gave a song's key another name with its chords left where they are.
    func corrects(_ song: String) { own.corrected.insert(ids[song] ?? song) }

    func types(_ word: String, by person: String, in g: Int) { typed[word] = (g, person) }

    func made(_ kind: Kind, _ row: String, isLeaders: Bool = true, by person: String, in g: Int) {
        append(Change(person: person, group: g, kind: kind, row: row, what: .made, isLeaders: isLeaders))
        if kind == .song { bases[Song(person: person, group: g, id: row)] = 1 }
    }
    func removed(_ kind: Kind, _ row: String, by person: String, in g: Int) {
        for i in changes.indices where changes[i].person == person && same(changes[i].row, row) { changes[i].mustArrive = false }
        append(Change(person: person, group: g, kind: kind, row: row, what: .removed))
    }
    func changed(
        _ kind: Kind, _ row: String, _ words: Set<String>, to wanted: Words = [:], songs: [Played]? = nil, isLeaders: Bool = true, by person: String, in g: Int
    ) {
        // The phone sends a row's words as they are when it is sent, so a later change of the same words takes the place of the earlier one.
        for i in changes.indices where changes[i].person == person && changes[i].what == .changed && same(changes[i].row, row) {
            // An edit of a setlist whose publish is not sent yet goes out before it, and the publish follows or waits with the edit.
            if words.contains("published"), changes[i].wanted["published"] != nil {
                changes[i].mustArrive = false
                continue
            }
            let isWhole = wanted.isEmpty && songs == nil
            let replaced = changes[i].wanted.keys.filter { isWhole ? words.contains($0) : wanted[$0] != nil }
            for word in replaced { changes[i].wanted[word] = nil }
            if let songs {
                changes[i].songs = nil
                // A song this setlist leaves out takes its tempo and key along, also when a later one brings it back.
                if let song = songNamed(in: changes[i]), !songs.contains(where: { same($0.song, song) }) { changes[i].mustArrive = false }
            }
            if changes[i].wanted.isEmpty, changes[i].songs == nil { changes[i].mustArrive = false }
        }
        append(Change(person: person, group: g, kind: kind, row: row, what: .changed, words: words, wanted: wanted, songs: songs, isLeaders: isLeaders))
    }
    /// A song's tempo or key on a date, saved for the team. It is no edit of the setlist: the song stays out when a teammate took it out.
    func changed(_ word: String, of song: String, onDate row: String, to wanted: AnyHashable, by person: String, in g: Int) {
        let name = "\(word) \(song)"
        changed(.date, row, [name], to: [name: wanted], by: person, in: g)
        let isAddedHere = changes.contains { change in
            change.person == person && same(change.row, row) && change.songs?.contains { same($0.song, song) } == true
        }
        let date = Server.now.groups[g].rows.first { $0.id == (ids[row] ?? row) }
        if !isAddedHere, let date, date.register[serverWord(name)] == nil { changes[changes.count - 1].mustArrive = false }
    }
    /// The phone may not have heard yet that the person no longer leads the group.
    private func append(_ change: Change) {
        var change = change
        let group = Server.now.groups[change.group]
        if !group.leads(change.person), change.isLeaders { change.mustArrive = false }
        if group.member(change.person) == nil, !change.isAway { change.mustArrive = false }
        // The server refuses parts for somebody who left, which the phone may not have heard either.
        if parts(of: change).contains(where: { !group.serves($0) }) { change.mustArrive = false }
        changes.append(change)
    }
    /// The version of the server's song that a person's change of it starts from.
    func starts(_ song: String, from version: Int?, by person: String, in g: Int) {
        let song = Song(person: person, group: g, id: ids[song] ?? song)
        bases[song] = min(bases[song] ?? .max, version ?? 1)
    }
    /// The person answered the question about a song with their own version, made on the one they were shown, or with the server's.
    func answered(_ song: String, by person: String, mineOn version: Int?, in g: Int) {
        changes.removeAll { $0.person == person && same($0.row, song) }
        bases[Song(person: person, group: g, id: ids[song] ?? song)] = nil
        guard let version else { return }
        starts(song, from: version, by: person, in: g)
        let whole: Set<String> = [
            "title", "tempo", "key", "chordpro", "singers", "timeSignature", "stageNote", "feel", "countIn", "artist", "writers", "archived",
        ]
        changed(.song, song, whole, by: person, in: g)
    }

    /// The person no longer leads the group, so the server refuses what still waits, unless they lead it again by then.
    func stoppedLeading(_ person: String, in g: Int) {
        for i in changes.indices where changes[i].person == person && changes[i].group == g && changes[i].isLeaders {
            changes[i].mustArrive = false
        }
        ends.removeAll { $0.person == person && $0.group == g }
    }
    /// The server refuses the parts that still wait for a person who left the group.
    func left(_ person: String, in g: Int) {
        for i in changes.indices where changes[i].group == g && parts(of: changes[i]).contains(person) { changes[i].mustArrive = false }
    }
    func parts(of change: Change) -> [String] {
        (change.wanted["roles"]?.base as? [String] ?? []).compactMap { $0.split(separator: " ").last.map(String.init) }
    }
    /// Everything unsent went with the person's sign-in or membership, and may not be sent any more.
    func dropped(_ person: String, in group: Int? = nil) {
        changes.removeAll { $0.person == person && (group == nil || $0.group == group && $0.kind != .mine) }
        // A block is no group's row, so it may still go once the person left the group they made it in.
        for i in changes.indices where changes[i].person == person && changes[i].group == group && !changes[i].isAway { changes[i].mustArrive = false }
        ends.removeAll { $0.person == person && (group == nil || $0.group == group) }
        bases = bases.filter { $0.key.person != person || (group != nil && $0.key.group != group) }
    }

    /// The song whose tempo or key on a date a change is.
    private func songNamed(in change: Change) -> String? {
        change.wanted.keys.lazy.compactMap { word in word.firstIndex(of: " ").map { String(word[word.index(after: $0)...]) } }.first
    }
    /// A word with its song named as the server names it.
    private func serverWord(_ word: String) -> String {
        guard let space = word.firstIndex(of: " "), let id = ids[String(word[word.index(after: space)...])] else { return word }
        return word[...space] + id
    }
    private func covers(_ change: Change, _ word: String) -> Bool {
        change.words.contains { serverWord($0) == word || $0.hasSuffix(" ") && word.hasPrefix($0) }
    }
    func same(_ a: String, _ b: String) -> Bool { a == b || (ids[a] ?? a) == (ids[b] ?? b) }

    // MARK: What the server took

    /// Learns the server's id of each row a phone made: from the phone once it heard, and by the key its first save came with before that.
    private func learnIDs(of phone: Phone) {
        for change in changes where phone.name != "C" && change.person == phone.person && ids[change.row] == nil && !SavedState.isServerID(change.row) {
            let group = Server.now.groups[change.group]
            let sync = phone.rows(of: change.group)?.sync
            // Songs and dates have a key of their own; an event's and a post's is the id the phone gave them.
            let renamed = [sync?.renamedSongs[change.row], sync?.renamedServices[change.row], sync?.renamedEvents[change.row], sync?.renamedPosts?[change.row]]
            let key = sync?.firstSaves[change.row]?.key ?? change.row
            ids[change.row] = renamed.compactMap(\.self).first ?? group.rows.last { $0.kind == change.kind && $0.key == key }?.id
        }
        for (song, version) in bases {
            guard let id = ids[song.id] else { continue }
            bases[song] = nil
            bases[Song(person: song.person, group: song.group, id: id)] = version
        }
    }

    /// Reads the saves the server took since the last call and says the first that no change of its sender covers.
    private func readSaves() -> Broken? {
        let server = Server.now
        defer {
            savesRead = server.taken.count
            changes.removeAll(where: \.isTaken)
        }
        for save in server.taken[savesRead...] {
            let mine = changes.indices.filter { i in
                let change = changes[i]
                return !change.isTaken && change.person == save.person && change.kind == save.kind && (ids[change.row] ?? change.row) == save.row
            }
            let row = "the \(save.kind.noun) \(Self.name(save.after ?? save.before ?? [:]))"
            func finish(_ done: (Change) -> Bool) {
                for i in mine where done(changes[i]) { changes[i].isTaken = true }
            }
            guard let after = save.after else {
                guard mine.contains(where: { changes[$0].what == .removed }) else {
                    return Broken(.undone, "\(save.person)'s phone removed \(row), which they did not ask now")
                }
                finish { _ in true }
                continue
            }
            if save.before == nil {
                // The server knows a first save sent again only while what it made is still there.
                if let key = save.key, let old = server.groups[save.group].rows.first(where: { $0.key == key && $0.kind == save.kind && $0.gone }) {
                    known = "PL-532"
                    for (phoneID, id) in ids where id == old.id { ids[phoneID] = save.row }
                    continue
                }
                guard mine.contains(where: { changes[$0].what == .made }) else {
                    return Broken(.undone, "\(save.person)'s phone made \(row) a second time")
                }
                finish { $0.what == .made }
            }
            for word in save.changed.sorted() {
                let covered =
                    mine.contains { covers(changes[$0], word) || changes[$0].what == .removed && word == "archived" } || isOfCorrectedSong(word)
                if !covered, isListSentAgain(save, word) {
                    known = "PL-534"
                } else if !covered {
                    let (was, now) = (save.before![word]?.base ?? "nothing", after[word]?.base ?? "nothing")
                    return Broken(.undone, "\(save.person)'s phone changed the \(Self.plain(word)) of \(row) from \(was) to \(now), which they did not ask now")
                }
            }
            for i in changes.indices where changes[i].kind == .date && (ids[changes[i].row] ?? changes[i].row) == save.row {
                let isOut = changes[i].wanted.keys.map(serverWord).contains { save.before?[$0] != nil && after[$0] == nil }
                if isOut, changes[i].songs == nil { changes[i].mustArrive = false }
            }
            finish { $0.what == .removed && after["archived"] == AnyHashable(true) }
            for i in mine where changes[i].what == .changed && !changes[i].isTaken { take(save, after, i) }
        }
        return nil
    }

    /// Notes what of a change this save brought. A setlist goes out as two saves, and a teammate's own save may come between them: what the first
    /// brought has arrived for good, and the second may not bring it again over theirs.
    private func take(_ save: Taken, _ after: Words, _ i: Int) {
        if changes[i].wanted.isEmpty, changes[i].songs == nil {
            changes[i].isTaken = save.changed.contains { covers(changes[i], $0) }
            return
        }
        for (word, value) in changes[i].wanted
        where (after[serverWord(word)] == value || isOfCorrectedSong(serverWord(word)) && after[serverWord(word)] != nil)
            && (word != "published" || save.part == .publish)
        {
            changes[i].wanted[word] = nil
            if changes[i].songs != nil { changes[i].words.remove(word) }
        }
        if save.part == .songs {
            var songs = changes[i]
            songs.wanted = [:]
            if songs.songs != nil, arrived(songs, in: after, of: save.group) { changes[i].songs = nil }
        }
        changes[i].isTaken = changes[i].wanted.isEmpty && changes[i].songs == nil
    }

    private func arrived(_ change: Change, in words: Words, of g: Int) -> Bool {
        let isThere = change.wanted.allSatisfy { word, value in
            words[serverWord(word)] == value || isPartOff(word, value, in: words) || isOfCorrectedSong(serverWord(word))
        }
        guard isThere else { return false }
        guard let songs = change.songs else { return true }
        let there = Set(Server.now.groups[g].rows.filter { $0.kind == .song && !$0.gone }.map(\.id))
        let played = (words["setlist"]?.base as? [String] ?? []).map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) }
        return played.map { Played(song: $0[1], note: $0[4]) }.filter { there.contains($0.song) }
            == songs.map { Played(song: ids[$0.song] ?? $0.song, note: $0.note) }.filter { there.contains($0.song) }
    }

    /// A part that is not on the list has no word there.
    private func isPartOff(_ word: String, _ wanted: AnyHashable, in words: Words) -> Bool {
        word.hasPrefix("part:") && wanted == AnyHashable(false) && words[word] == nil
    }
    /// The key on a date of a song whose key name somebody corrected follows the name (`OwnFacts.corrected`).
    private func isOfCorrectedSong(_ word: String) -> Bool { own.corrected.contains { word == "key \($0)" } }

    private static func name(_ words: Words) -> String { (words["title"] ?? words["place"] ?? words["body"])?.base as? String ?? "" }
    private static func plain(_ word: String) -> String { String(word.prefix { $0 != " " }) }

    // MARK: The facts

    /// The order begins here: what the server took before this is nobody's change.
    func begin() {
        savesRead = Server.now.taken.count
        own.begin()
    }

    /// The first fact that does not hold now.
    func broken(on phones: [Phone]) -> Broken? {
        let server = Server.now
        for phone in phones { learnIDs(of: phone) }
        readPeople()
        readAway()
        if let undone = readSaves() ?? brokenShared() { return undone }
        if let broken = own.broken(on: phones, id: { ids[$0] ?? $0 }) { return broken }
        for person in Server.people.keys.sorted() {
            for g in server.groups.indices {
                for kind in Kind.allCases {
                    for row in server.groups[g].held(kind, by: person) {
                        let setlist = server.reads(row, g, person)
                        let words = row.words.values.compactMap { $0.base as? String } + [setlist.scriptNote, setlist.link] + setlist.songs.map(\.notes)
                        seen[person, default: []].formUnion(words)
                    }
                }
                if server.groups[g].member(person) != nil { seen[person, default: []].formUnion(server.groups[g].parts + server.groups[g].guests.map(\.name)) }
            }
        }
        for g in server.groups.indices {
            for row in server.groups[g].rows {
                for word in row.register.values.compactMap({ $0.base as? String }) + row.parts + server.groups[g].guests.map(\.name) {
                    if let home = typed[word], home.group != g {
                        return Broken(.leaked, "\(word), typed in \(server.groups[home.group].name), was sent to \(server.groups[g].name)")
                    }
                }
            }
        }
        for phone in phones { if let broken = broken(on: phone) { return broken } }
        return nil
    }

    private func broken(on phone: Phone) -> Broken? {
        let server = Server.now
        let person = phone.person
        // It changes none of a group's rows, so what is written down here of its person was done on another phone.
        let isThird = phone.name == "C"
        if !phone.isSignedIn, !phone.store.groups.isEmpty || phone.store.state.services?.isEmpty == false {
            return Broken(.leaked, "phone \(phone.name) shows a group with nobody signed in")
        }
        if let broken = brokenOwn(on: phone) { return broken }
        for g in server.groups.indices {
            let name = server.groups[g].name
            if phone.isSignedIn {
                for word in phone.typed(in: g).sorted() {
                    guard let home = typed[word] else { continue }
                    if home.group != g { return Broken(.leaked, "phone \(phone.name) keeps \(word) in \(name), typed in \(server.groups[home.group].name)") }
                    if home.person != person, seen[person]?.contains(word) != true {
                        return Broken(.leaked, "phone \(phone.name) shows \(person) \(word), which \(home.person) typed and the server never sent \(person)")
                    }
                }
            }
            for asked in phone.rows(of: g)?.sync?.conflicts ?? [] {
                if !isChangedByOthers(ids[asked.id] ?? asked.id, for: person, in: g) {
                    return Broken(.asked, "phone \(phone.name) asks \(person) about \(asked.mine.title), which nobody else changed")
                }
            }
            if !isThird { readRefusals(on: phone, in: g) }
            guard phone.isSignedIn, server.groups[g].member(person) != nil, !phone.waits(in: g) else { continue }
            // Nobody reads a blocked group. A phone that still has to read all of it, after a refused change or a sign-in, waits for the block to end.
            if server.groups[g].isBlocked || phone.showsBlocked(g), phone.rows(of: g)?.sync?.since == nil { continue }
            // With nothing left to send, no question and no open editor, the next change of a song starts from what the phone shows then.
            for song in bases.keys where song.person == person && song.group == g && !isThird {
                let isAsked = phone.rows(of: g)?.sync?.conflicts.contains { same($0.id, song.id) } == true
                if !isAsked, phone.editor.map({ same($0.opening.song.id, song.id) }) != true { bases[song] = nil }
            }
            // A date shows the titles of its songs.
            for kind in Kind.allCases where server.isRead(kind, in: g, on: phone.name) && (kind != .date || server.isRead(.song, in: g, on: phone.name)) {
                if kind == .post, !server.isFeedRead(in: g, on: phone.name, of: person) { continue }
                guard let shown = phone.shown(kind, in: g, besidesKeysOf: own.corrected)?.sorted() else { continue }
                let held = phone.held(kind, in: g, besidesKeysOf: own.corrected).sorted()
                // docs/PRD.md, Setlist editor: an edit to a published setlist reads as edited until it is published again.
                if shown != held, kind == .date, shown == phone.held(kind, in: g, emptied: "none", besidesKeysOf: own.corrected).sorted() {
                    known = "PL-512"
                    continue
                }
                if shown != held {
                    return Broken(
                        .shown,
                        "phone \(phone.name) shows the \(kind)s of \(name) as \(Self.list(shown, besides: held)), the server holds \(Self.list(held, besides: shown))"
                    )
                }
            }
            if let broken = brokenShared(on: phone, in: g) { return broken }
            if g == phone.open, server.isReadyRead(in: g, on: phone.name), server.isRead(.song, in: g, on: phone.name) {
                let (shown, held) = (phone.shownReady().sorted(), phone.heldReady(in: g).sorted())
                if shown != held {
                    return Broken(
                        .shown,
                        "phone \(phone.name) shows as ready in \(name) \(Self.list(shown, besides: held)), the server holds \(Self.list(held, besides: shown))")
                }
            }
        }
        return nil
    }

    /// Whether somebody else changed a song after the version this person's unsent changes of it are made on.
    private func isChangedByOthers(_ song: String, for person: String, in g: Int) -> Bool {
        let base = bases[Song(person: person, group: g, id: song)] ?? 1
        return Server.now.taken.contains { $0.kind == .song && $0.row == song && $0.person != person && ($0.version > base || $0.after == nil) }
    }

    /// A song some setlist plays is archived on the version its leader saw. Over somebody else's newer one the server refuses that, and Settings
    /// names the song.
    private func readRefusals(on phone: Phone, in g: Int) {
        let lines = phone.refusals.removeValue(forKey: g) ?? []
        for i in changes.indices where changes[i].person == phone.person && changes[i].group == g && changes[i].kind == .song && changes[i].what == .removed {
            let song = ids[changes[i].row] ?? changes[i].row
            let titles = Server.now.taken.filter { $0.row == song }.compactMap { $0.after?["title"]?.base as? String }
            if titles.contains(where: { lines.contains("\($0) changed on the server") }), isChangedByOthers(song, for: phone.person, in: g) {
                changes[i].mustArrive = false
            }
        }
        // A change of something somebody else removed first cannot be saved.
        if !lines.isEmpty {
            for i in changes.indices
            where changes[i].person == phone.person && changes[i].group == g && changes[i].what == .changed && isOfGoneRow(changes[i]) {
                changes[i].mustArrive = false
            }
        }
        // Two leaders who each take parts off can leave none, and the server refuses an empty list. Its reason is the same for a part in two
        // spellings, which a phone must not send, so the reason alone excuses nothing.
        guard lines.contains("A group has 1 to 20 different parts of 1 to 40 characters") else { return }
        let mine = changes.indices.filter { changes[$0].person == phone.person && changes[$0].group == g && changes[$0].kind == .parts }
        let wanted = mine.flatMap { changes[$0].wanted }
        let isNoneLeft = Server.now.groups[g].parts.allSatisfy { part in wanted.contains { $0.key == "part:\(part.lowercased())" } }
        if isNoneLeft, wanted.allSatisfy({ $0.value == AnyHashable(false) }) { for i in mine { changes[i].mustArrive = false } }
    }

    /// Whether a change is of a row the server no longer has. A post has no words to edit: what is changed of one is a report or a leader's
    /// decision on it, and both are done once the post is gone (docs/TECH-SPEC.md, Sync).
    private func isOfGoneRow(_ change: Change) -> Bool {
        change.kind != .post && Server.now.groups[change.group].rows.contains { $0.id == (ids[change.row] ?? change.row) && $0.gone }
    }

    /// The rows the other side does not have; "nothing more" when it has them all.
    private static func list(_ rows: [String], besides others: [String]) -> String {
        var others = others
        let more = rows.filter { row in
            guard let i = others.firstIndex(of: row) else { return true }
            others.remove(at: i)
            return false
        }
        return more.isEmpty ? "nothing more" : more.joined(separator: " and ")
    }

    /// Once every phone is online and has sent and read all it can: whatever still waits never leaves, and a change that never arrived was
    /// dropped with nobody told.
    func brokenAtTheEnd(on phones: [Phone]) -> Broken? {
        let server = Server.now
        for phone in phones {
            if let broken = brokenAtTheEnd(shared: phone) { return broken }
            for g in server.groups.indices where server.groups[g].member(phone.person) != nil {
                // A row's change is written down by person, and the third phone makes none.
                let changes = phone.name == "C" ? [] : changes
                let sync = phone.rows(of: g)?.sync
                if phone.showsBlocked(g) { return Broken(.shown, "phone \(phone.name) shows \(server.groups[g].name) as blocked, and it is not") }
                if let op = sync?.outbox.waiting.first ?? sync?.outbox.sending { return Broken(.lost, "phone \(phone.name) never sends \(op)") }
                for change in changes where change.person == phone.person && change.group == g && change.kind != .mine && change.mustArrive {
                    let id = ids[change.row] ?? change.row
                    let row = server.groups[g].rows.first { $0.id == id }
                    let isAsked = sync?.conflicts.contains { $0.id == change.row || $0.id == id } == true
                    let isMarked =
                        sync?.refusedDates[change.row] != nil || sync?.refusedSongs[change.row] != nil
                        || sync?.events.contains { $0.id == change.row && $0.deliveryState.refusal != nil } == true
                        || phone.rows(of: g)?.team?.posts.contains { $0.id == change.row && $0.deliveryState.refusal != nil } == true
                    // The server takes every new date, event and post of a leader, so the phone has no reason to mark one Not sent.
                    if isAsked || isMarked && change.what != .made { continue }
                    // One removed before it was ever sent has nothing to remove there, and somebody else may have removed it first.
                    if change.what == .removed, row == nil || row?.words["archived"] == AnyHashable(true) { continue }
                    // A setlist goes without a song the library lost before it was sent, and so do that song's tempo and key.
                    if let song = songNamed(in: change), server.groups[g].rows.contains(where: { $0.id == (ids[song] ?? song) && $0.gone }) { continue }
                    guard let row else {
                        return Broken(
                            .lost,
                            "\(phone.person)'s new \(change.kind) never reached the server, and phone \(phone.name) \(isMarked ? "marks it as refused" : "does not say so")"
                        )
                    }
                    if change.what == .changed, isOfGoneRow(change) {
                        return Broken(
                            .lost,
                            "somebody removed the \(change.kind.noun) \(Self.name(row.words)) before \(phone.person)'s change of it was sent, and phone \(phone.name) does not say so"
                        )
                    }
                    if !row.gone, change.what != .made, change.wanted.isEmpty && change.songs == nil || !arrived(change, in: row.register, of: g) {
                        let what = change.what == .removed ? "removal" : "change of the \(change.words.map(Self.plain).sorted().joined(separator: ", "))"
                        return Broken(
                            .lost,
                            "\(phone.person)'s \(what) of the \(change.kind.noun) \(Self.name(row.words)) never reached the server, and phone \(phone.name) does not say so"
                        )
                    }
                }
            }
        }
        return own.brokenAtTheEnd(on: phones)
    }
}
