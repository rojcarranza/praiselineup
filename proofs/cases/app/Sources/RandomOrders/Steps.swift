import ChordKit
import Domain
import Foundation
import PretendServer

@testable import PraiseLineup

/// The steps an order is written in, and what each does. A step is made with the call its screen makes, and only where that screen offers it;
/// the comment at the top of main.swift lists them.
@MainActor
final class Order {
    /// A and B, and C once a step uses it.
    private(set) var phones: [Phone] = []
    private let folder: URL
    let facts = Facts()
    /// The kinds of change that waited to be sent on a phone at some step.
    private(set) var queued: Set<String> = []
    /// Counts what is typed. Its first times lie after those the groups begin with.
    private(set) var words = 9

    init(in folder: URL) async {
        self.folder = folder
        let leader = "leader"
        let server = Server(groups: [
            ("Grace", [Member(name: "dana", role: "church_admin"), Member(name: "anna", role: leader), Member(name: "ben", role: leader)]),
            ("Hope", [Member(name: "dana", role: "church_admin"), Member(name: "anna", role: leader), Member(name: "ben", role: "member")]),
        ])
        Server.now = server
        let facts = self.facts
        for g in server.groups.indices {
            func word(_ name: String) -> AnyHashable {
                let word = "\(name) \(server.groups[g].name)"
                facts.types(word, by: "dana", in: g)
                return word
            }
            for (n, name) in ["Holy", "Worthy"].enumerated() {
                server.add(
                    .song,
                    [
                        "title": word(name), "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
                        "chordpro": AnyHashable("{title: \(name) \(server.groups[g].name)}\n{copyright: Public domain}\n[D]la [G]la"), "key": "D",
                        "tempo": AnyHashable(30 + n),
                        "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "archived": false,
                    ], in: g, by: "dana")
            }
            let songs = server.groups[g].rows.map(\.id)
            for (n, name) in ["Morning", "Evening"].enumerated() {
                server.add(
                    .date, ["serviceAt": AnyHashable(Self.time(n)), "place": word(name), "kind": "service", "sets": [AnyHashable]()], in: g, by: "dana"
                ) { row in
                    row.setlist.songs = songs.prefix(2 - n).enumerated().map { i, song in
                        SetSong(id: "913C3D93-A2A2-43B3-A868-7169000000\(g)\(2 * n + i)", songID: song, key: "D", tempo: 30 + i, time: "4/4")
                    }
                    row.seen = n == 0
                    row.roles = [("ben", "Keys")]
                }
            }
            server.add(.event, ["title": word("Picnic"), "startsAt": AnyHashable(Self.time(2)), "place": "", "note": ""], in: g, by: "dana")
            server.add(.post, ["kind": "post", "body": word("Welcome")], in: g, by: "dana")
            server.add(parts: ["Keys", "Bass", "Drums"], in: g, by: "dana")
        }
        server.begin()
        server.openGroup = { [unowned self] name in phones.first { $0.name == name && $0.isSignedIn }?.store.account?.church?.id.uuidString }
        for (name, person) in [("A", "anna"), ("B", "ben")] { await signIn(add(name, person: person), as: person) }
        facts.begin()
    }

    private func add(_ name: String, person: String) -> Phone {
        let phone = Phone(name, person: person, in: folder.appendingPathComponent(name))
        phones.append(phone)
        return phone
    }

    private func signIn(_ phone: Phone, as person: String) async {
        facts.own.signedIn(person, on: phone.name)
        await phone.signIn(as: person)
    }

    private static func time(_ minutes: Int) -> String { ISO8601DateFormatter().string(from: date(minutes)) }
    private static func date(_ minutes: Int) -> Date { Date(timeIntervalSince1970: 2_109_834_000 + 60 * Double(minutes)) }

    /// Does one step. False, with nothing changed, when no screen offers it now.
    func make(_ step: String) async -> Bool {
        guard await tryStep(step) else { return false }
        Server.now.made(step: step)
        return true
    }

    private func tryStep(_ step: String) async -> Bool {
        let words = step.split(separator: " ").map(String.init)
        guard words.count > 1 else { return false }
        defer { note() }
        let (verb, rest) = (words[1], Array(words.dropFirst(2)))
        // A third phone is new, with nobody signed in. It changes only what a person keeps for themselves, as the facts of a group's rows hold
        // each person to one phone.
        if words[0] == "C" {
            guard Self.thirdPhones.contains(verb) else { return false }
            if !phones.contains(where: { $0.name == "C" }) {
                guard verb == "plays-alone" || verb == "signs" && rest.count == 2 else { return false }
                _ = add("C", person: rest.last ?? "anna")
            }
        }
        guard let phone = phones.first(where: { $0.name == words[0] }) else { return others(words[0], verb, rest) }
        return await make(verb, rest, on: phone)
    }

    private static let thirdPhones: Set<String> = [
        "offline", "online", "loses", "light", "full", "hears", "reopens", "switches", "signs", "loses-sign-in", "plays-alone",
        "shows", "hides", "picks", "capos", "sizes", "marks", "jots", "unjots", "draws", "erases",
    ]

    private func note() {
        queued.formUnion(facts.own.sent.map(\.rawValue))
        for phone in phones {
            for g in Server.now.groups.indices { for op in phone.rows(of: g)?.sync?.outbox.waiting ?? [] { queued.insert(kindOf(op).name) } }
        }
    }

    // MARK: Anybody else

    /// What happens on a phone that is not one of these: Dana, who runs both groups, gives roles, and Cas comes and goes.
    private func others(_ person: String, _ verb: String, _ rest: [String]) -> Bool {
        let server = Server.now
        if let isMade = sharedByOthers(person, verb, rest) { return isMade }
        guard let g = server.groups.firstIndex(where: { $0.name.lowercased() == rest.last }) else { return false }
        switch (person, verb) {
        case ("dana", "promotes"), ("dana", "demotes"):
            let role = verb == "promotes" ? "leader" : "member"
            guard let member = server.groups[g].member(rest[0]), member.name != "dana", member.role != role else { return false }
            server.setRole(role, of: member.name, in: g)
            if role == "member" { facts.stoppedLeading(member.name, in: g) }
        case ("cas", "joins"):
            guard server.groups[g].member("cas") == nil, !phones.contains(where: { $0.person == "cas" }) else { return false }
            server.join("cas", in: g)
        case ("cas", "leaves"):
            guard server.groups[g].member("cas") != nil, !phones.contains(where: { $0.person == "cas" }) else { return false }
            server.leave("cas", in: g)
            facts.left("cas", in: g)
        default: return false
        }
        return true
    }

    // MARK: The phone and the connection

    private func make(_ verb: String, _ rest: [String], on phone: Phone) async -> Bool {
        let server = Server.now
        let person = phone.person
        let isHeld = phone.round != nil
        // "Your version or theirs" is an alert over the whole app: it closes an open sheet as it comes up, and no page under it can be used
        // until it is answered. A tapped notification still opens the other group.
        let isAsked = phone.isSignedIn && !phone.store.conflicts.isEmpty
        // Stage mode covers the app until the leader leaves it.
        guard phone.leads == nil || ["offline", "online", "loses", "light", "full", "hears", "stops", "reopens", "loses-sign-in"].contains(verb) else {
            return false
        }
        switch verb {
        case "offline" where phone.isOnline && !isHeld: server.offline.insert(phone.name)
        case "online" where !phone.isOnline: server.offline.remove(phone.name)
        case "loses" where phone.isOnline && phone.isSignedIn && !isHeld && !server.losesAnswerOf.contains(phone.name):
            server.losesAnswerOf.insert(phone.name)
        case "light" where phone.open != nil && !isHeld:
            if let request = rest.last.flatMap(Server.Request.init) {
                guard phone.isOnline else { return false }
                await phone.sync(holding: request)
            } else {
                await phone.sync(full: false)
            }
        case "full" where phone.open != nil && !isHeld: await phone.sync(full: true)
        case "hears" where rest == ["of", "leaving"] && phone.leaving != nil: await phone.hearOfLeaving()
        case "hears" where rest == ["nothing"] && isHeld: await phone.hearNothing()
        case "hears" where rest.isEmpty && isHeld: await phone.hear()
        case "reopens": await phone.reopen()
        case "switches" where phone.isSignedIn && phone.store.groups.count > 1: await phone.switchGroup()
        case "leaves":
            guard let g = phone.open, phone.isOnline, !isHeld, !isAsked, phone.leaving == nil else { return false }
            if rest == ["held"] {
                await phone.leaveHeld()
                facts.outOfGroup(person, in: g)
                forgetReads(of: person, in: g)
                return true
            }
            await phone.leave()
            guard server.groups[g].member(person) == nil else { return false }
            facts.dropped(person, in: g)
            facts.left(person, in: g)
            facts.own.left(person, in: g, on: phone.name)
            forgetReads(of: person, in: g)
        case "joins":
            guard let g = server.groups.firstIndex(where: { $0.name.lowercased() == rest.last }), phone.isSignedIn, phone.isOnline, !isHeld,
                server.groups[g].member(person) == nil, !server.groups[g].isBlocked
            else { return false }
            await phone.join(g)
        case "signs" where rest == ["out"] || rest == ["out", "and", "erases"]:
            guard phone.isSignedIn, !isAsked else { return false }
            await phone.signOut(keepingSongs: rest.count == 1)
            if phone.name != "C" { facts.dropped(person) }
            facts.own.signedOut(phone.name, erasing: rest.count > 1)
            server.forgetReads(on: phone.name)
        case "signs" where rest.first == "in":
            let next = rest.count > 1 ? rest[1] : person
            guard !phone.isSignedIn, !isHeld, Server.people[next] != nil, next != "dana",
                phone.name == "C" || !phones.contains(where: { $0 !== phone && $0.name != "C" && $0.person == next })
            else {
                return false
            }
            guard phone.isOnline else { return false }
            // What an ended sign-in left unsent waits for the same person, and leaves the phone when somebody else signs in (Store.startSession).
            if next != person, phone.name != "C" { facts.dropped(person) }
            if next != person { server.forgetReads(on: phone.name) }
            await signIn(phone, as: next)
        // The server ends the sign-in, which the phone hears at its next request.
        case "loses-sign-in" where phone.isSignedIn && phone.isOnline && !isHeld:
            server.endSignIns(on: phone.name)
            if phone.name != "C" { facts.signInEnded(of: person) }
            await phone.sync(full: false)
            // RootView closes every page then.
            phone.editor = nil
            phone.leads = nil
        case "plays-alone":  // Welcome, Just me
            guard !phone.isSignedIn, !phone.store.isJustMe else { return false }
            phone.store.startJustMe()
        case "shows" where rest == ["songbook"], "hides" where rest == ["songbook"]:
            guard !isAsked else { return false }
            return await turnSongbook(verb == "shows", on: phone)
        default:
            guard !isAsked || verb == "keeps" && rest.first == "song" else { return false }
            if let isMade = await shared(verb, rest, on: phone) { return isMade }
            return keep(verb, rest, on: phone) ?? edit(verb, rest, on: phone)
        }
        return true
    }

    // MARK: Changes

    func nextWord(by phone: Phone, in g: Int?) -> String {
        words += 1
        let word = "\(phone.person)\(words)"
        if let g { facts.types(word, by: phone.person, in: g) }
        return word
    }

    /// The row of a list a step names, counted from 1.
    func pick<T>(_ list: [T], _ rest: [String], after name: String? = nil) -> T? {
        let at = name.flatMap { rest.firstIndex(of: $0) }.map { $0 + 1 } ?? (name == nil ? 1 : rest.count)
        guard rest.indices.contains(at), let n = Int(rest[at]), list.indices.contains(n - 1) else { return nil }
        return list[n - 1]
    }

    private func edit(_ verb: String, _ rest: [String], on phone: Phone) -> Bool {
        guard let g = phone.open, phone.isSignedIn else { return false }
        switch rest.first {
        case "song": return song(verb, rest, on: phone, g)
        case "date": return date(verb, rest, on: phone, g)
        case "event": return event(verb, rest, on: phone, g)
        case "post", "announcement": return post(verb, rest, on: phone, g)
        default: return false
        }
    }

    /// Library, the song editor and the question about a song.
    private func song(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        let person = phone.person
        guard store.isLeader else { return false }
        let songs = store.state.customSongs.filter { $0.own != true && $0.archived != true }
        switch verb {
        case "adds":  // SongEditorScreen, a new song
            let title = nextWord(by: phone, in: g)
            let text = "{title: \(title)}\n{copyright: Public domain}\n{key: G}\n{tempo: \(40 + words)}\n[G]la [C]la"
            guard var song = SongImport.textCandidate(url: URL(fileURLWithPath: "/\(title).cho"), kind: .chordPro, text: text, emptyProblem: "").song else {
                return false
            }
            song.id = store.newSongID(ccli: nil, title: title)
            facts.made(.song, song.id, by: person, in: g)
            store.addTarget = .group(UUID(uuidString: Server.now.groups[g].id)!)
            store.saveEdited(song)
        case "opens":  // SongEditorScreen.seed
            guard phone.editor == nil, let song = pick(songs, rest) else { return false }
            phone.editor = (store.editorOpening(song), SongEditorDraft(song: song))
        case "saves", "renames":  // SongEditorScreen.save, of the editor left open or of one opened just now
            if verb == "renames" {
                guard phone.editor == nil, let song = pick(songs, rest) else { return false }
                phone.editor = (store.editorOpening(song), SongEditorDraft(song: song))
            }
            guard let opening = phone.editor?.opening, var draft = phone.editor?.draft else { return false }
            phone.editor = nil
            let id = store.currentSongID(opening.song.id)
            guard let now = store.song(id), now.archived != true else { return false }
            draft.title = nextWord(by: phone, in: g)
            facts.starts(id, from: opening.version, by: person, in: g)
            facts.changed(.song, id, ["title", "chordpro"], to: ["title": AnyHashable(draft.title)], by: person, in: g)
            store.saveFromEditor(draft.song(existing: now, id: id), openedOn: opening)
        case "corrects":  // SongEditorScreen, another name in the Key menu with the chords left as they are
            guard phone.editor == nil, let song = pick(songs, rest), let i = KeyNames.all.firstIndex(of: song.key) else { return false }
            var draft = SongEditorDraft(song: song)
            draft.key = KeyNames.all[(i + 1) % 12]
            let singers = song.singerKeys.map { "\($0.name) \(KeyNames.chordPro(KeyNames.all[(KeyNames.index(of: $0.key) + 1) % 12]))" }
            facts.starts(song.id, from: store.songVersion(song.id), by: person, in: g)
            facts.corrects(song.id)
            facts.changed(
                .song, song.id, ["key", "chordpro", "singers"], to: ["key": AnyHashable(draft.key), "singers": AnyHashable(singers)], by: person, in: g)
            store.saveFromEditor(draft.song(existing: song, id: song.id), openedOn: store.editorOpening(song))
        case "sings":  // SongEditorScreen, a singer's key
            guard phone.editor == nil, let song = pick(songs, rest) else { return false }
            var draft = SongEditorDraft(song: song)
            words += 1
            draft.setSingerKey("Eva", to: KeyNames.all[words % 12])
            facts.starts(song.id, from: store.songVersion(song.id), by: person, in: g)
            facts.changed(.song, song.id, ["chordpro", "singers"], to: ["singers": ["Eva \(KeyNames.chordPro(KeyNames.all[words % 12]))"]], by: person, in: g)
            store.saveFromEditor(draft.song(existing: song, id: song.id), openedOn: store.editorOpening(song))
        case "times":  // The song's page, Save for team. The song editor covers the only page that offers it.
            guard phone.editor == nil, let song = pick(songs, rest), store.tempoTarget(for: song.id, from: .library).isOffered else { return false }
            words += 1
            facts.starts(song.id, from: store.songVersion(song.id), by: person, in: g)
            facts.changed(.song, song.id, ["tempo", "chordpro"], to: ["tempo": AnyHashable(40 + words)], by: person, in: g)
            store.saveTeamTempo(40 + words, for: song.id, from: .library)
        case "removes":  // RemoveSong
            guard let song = pick(songs, rest), store.canRemove(song.id) else { return false }
            facts.starts(song.id, from: store.songVersion(song.id), by: person, in: g)
            facts.removed(.song, song.id, by: person, in: g)
            store.removeSong(song.id)
        case "keeps":  // "Your version or theirs"
            guard let asked = store.conflicts.first, let mine = rest.last.map({ $0 == "mine" }) else { return false }
            if asked.state == .songGone {
                facts.answered(asked.id, by: person, mineOn: nil, in: g)
                if let id = store.resolve(asked, choosing: mine ? .mine : .theirs) {
                    facts.made(.song, id, by: person, in: g)
                    facts.own.moved(to: id, in: g, on: phone)
                }
            } else {
                facts.answered(asked.id, by: person, mineOn: mine ? asked.theirsVersion : nil, in: g)
                store.resolve(asked, choosing: mine ? .mine : .theirs)
            }
        default: return false
        }
        return true
    }

    /// The Schedule, a date's page and the setlist editor.
    private func date(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        let person = phone.person
        let all = store.state.services ?? []
        if verb == "adds" {  // DateFormSheet
            guard store.isLeader else { return false }
            let place = nextWord(by: phone, in: g)
            let date = store.planDate(kind: .service, date: Self.date(words), place: place, sets: [], assignments: [:])
            facts.made(.date, date.id, by: person, in: g)
            facts.changed(.date, date.id, [], to: ["place": AnyHashable(place)], by: person, in: g)
            return true
        }
        if verb == "resends" || verb == "discards" {  // Save in a date marked Not sent, for a leader, and its Delete
            guard let marked = all.first(where: { store.refusal(ofDate: $0.id) != nil }), verb == "discards" || store.isLeader else { return false }
            if verb == "discards" {
                facts.removed(.date, marked.id, by: person, in: g)
                store.removeService(marked.id)
            } else {
                facts.made(.date, marked.id, by: person, in: g)
                store.updateDate(marked.id, kind: marked.kind, date: marked.date, place: marked.place, sets: marked.sets)
            }
            return true
        }
        guard let date = pick(all.filter { store.refusal(ofDate: $0.id) == nil }, rest) else { return false }
        var lineup = store.lineup(for: date.id)
        let song = pick(lineup.entries, rest, after: "song")
        // A drummer's tempo and everybody's ready marks; the rest is a leader's.
        switch verb {
        case "beats":  // The song's page from the date, Save for team
            guard let song, store.tempoTarget(for: song.songID, from: .date(date.id)).isOffered else { return false }
            words += 1
            facts.changed("tempo", of: song.songID, onDate: date.id, to: 40 + words, by: person, in: g)
            store.saveTeamTempo(40 + words, for: song.songID, from: .date(date.id))
            return true
        case "readies":  // SongChartPane, on the next date's songs
            guard let song, date.id == store.nextDate.id, lineup.contains(song.songID) else { return false }
            store.setReady(!store.isReady(song.songID, on: date.id), for: song.songID)
            return true
        default: guard store.isLeader else { return false }
        }
        // Every save and publish carries the whole setlist, and the last one wins (PRD 6.6 rule 21).
        let whole: Set<String> = ["setlist", "key ", "tempo ", "scriptNote", "notes", "published"]
        func save(to wanted: Words = [:]) {
            let songs = lineup.entries.map { Facts.Played(song: $0.songID, note: $0.note ?? "") }
            facts.changed(
                .date, date.id, whole, to: wanted, songs: songs, by: person, in: g)
            store.saveLineup(lineup, for: date.id)
        }
        switch verb {
        case "moves":  // DateFormSheet
            words += 1
            facts.changed(.date, date.id, ["serviceAt"], to: ["serviceAt": AnyHashable(Self.time(words))], by: person, in: g)
            store.updateDate(date.id, kind: date.kind, date: Self.date(words), place: date.place, sets: date.sets)
        case "places":
            let place = nextWord(by: phone, in: g)
            facts.changed(.date, date.id, ["place"], to: ["place": AnyHashable(place)], by: person, in: g)
            store.updateDate(date.id, kind: date.kind, date: date.date, place: place, sets: date.sets)
        case "removes":  // RemoveServiceDialog
            facts.removed(.date, date.id, by: person, in: g)
            store.removeService(date.id)
        case "assigns":  // AssignSheet
            guard let who = rest.last, let id = Server.people[who].flatMap(UUID.init(uuidString:)),
                store.account?.members.contains(where: { $0.userID == id }) == true,
                store.parts.contains("Keys"), date.assignments["Keys"] != .account(id)
            else { return false }
            facts.changed(.date, date.id, ["roles"], to: ["roles": ["Keys \(who)"]], by: person, in: g)
            store.assign(date.assignments.merging(["Keys": .account(id)]) { $1 }, to: date.id)
        case "plays":  // LineupEditorScreen, Add from library
            let songs = store.state.customSongs.filter { $0.own != true && $0.archived != true && !lineup.contains($0.id) }
            guard let added = pick(songs, rest, after: "song") else { return false }
            lineup.entries.append(LineupEntry(songID: added.id))
            save()
        case "drops":  // LineupEditorScreen, a song's sheet
            guard let song else { return false }
            lineup.entries.removeAll { $0.songID == song.songID }
            save()
        case "turns":  // LineupEditorScreen, a song dragged to the top
            guard let last = lineup.entries.last, lineup.entries.count > 1 else { return false }
            lineup.move(last.songID, toSet: 0, of: 1, before: lineup.entries[0].songID)
            save()
        case "notes":  // LineupEditorScreen, Save for this Sunday in a song's sheet
            guard let song, let i = lineup.entries.firstIndex(of: song) else { return false }
            lineup.entries[i].note = nextWord(by: phone, in: g)
            save()
        case "scripts":  // LineupEditorScreen, the script note
            lineup.scriptNote = nextWord(by: phone, in: g)
            save(to: ["scriptNote": AnyHashable(lineup.scriptNote!)])
        case "links":  // LineupEditorScreen, the reference link
            let link = "https://\(nextWord(by: phone, in: g)).example"
            facts.types(link, by: person, in: g)
            lineup.link = link
            save(to: ["notes": AnyHashable(lineup.link!)])
        case "keys":  // The song's page from the date, Key for the team
            guard let song, let now = store.lineupSong(song)?.key, let i = ["D", "E", "G", "A"].firstIndex(of: now) else { return false }
            let next = ["D", "E", "G", "A"][(i + 1) % 4]
            facts.changed("key", of: song.songID, onDate: date.id, to: AnyHashable(next), by: person, in: g)
            // The leader's own key makes way for the team's.
            if store.prefs(song.songID).key != nil { facts.own.changed(.setting("viewKey"), of: song.songID, to: nil, in: g, on: phone) }
            store.setLineupKey(next, for: song.songID, on: date.id)
        case "publishes":  // LineupEditorScreen, Publish, or Publish changes, which an edit that took every song out has too
            guard !lineup.entries.isEmpty || date.lineup == .editWaiting, date.lineup != .published else { return false }
            facts.changed(.date, date.id, whole, to: ["published": true], by: person, in: g)
            store.saveLineup(lineup, for: date.id, publish: true)
        default: return false
        }
        return true
    }

    private func event(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        let person = phone.person
        if verb == "adds" {  // GroupEventFormSheet
            guard store.canEditEvents else { return false }
            guard let event = store.addGroupEvent(title: nextWord(by: phone, in: g), startsAt: Self.date(words), endsAt: nil, place: "", note: "") else {
                return false
            }
            facts.made(.event, event.id, by: person, in: g)
            return true
        }
        guard let event = pick(store.churchEvents, rest) else { return false }
        switch verb {
        case "edits":
            guard store.canEditEvents else { return false }
            let title = nextWord(by: phone, in: g)
            if event.deliveryState.refusal != nil { facts.made(.event, event.id, by: person, in: g) }
            facts.changed(.event, event.id, ["title", "startsAt", "endsAt", "place", "note"], to: ["title": AnyHashable(title)], by: person, in: g)
            return store.updateGroupEvent(event.id, title: title, startsAt: event.startsAt, endsAt: event.endsAt, place: event.place, note: event.note)
        case "removes":
            guard store.canDeleteEvent(event.id) else { return false }
            facts.removed(.event, event.id, by: person, in: g)
            store.deleteGroupEvent(event.id)
        default: return false
        }
        return true
    }

    /// TeamScreen.
    private func post(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        let person = phone.person
        if verb == "writes" {
            let isAnnouncement = rest[0] == "announcement"
            guard store.isLeader || !isAnnouncement else { return false }
            let post = store.post(isAnnouncement ? .announcement : .post, body: nextWord(by: phone, in: g))
            facts.made(.post, post.id, isLeaders: isAnnouncement, by: person, in: g)
            return true
        }
        guard let post = pick(store.feed(), rest) else { return false }
        switch verb {
        case "removes":
            guard store.isMine(post) || store.isLeader else { return false }
            facts.removed(.post, post.id, by: person, in: g)
            store.remove(post.id)
        case "retries":
            guard post.deliveryState.refusal != nil else { return false }
            facts.made(.post, post.id, isLeaders: post.kind == .announcement, by: person, in: g)
            store.retry(post.id)
        default: return false
        }
        return true
    }
}
