import Domain
import Foundation
import PretendServer

@testable import PraiseLineup

/// The facts of main.swift for what a person keeps for themselves. One person may do that on two phones at once, so what somebody changed is
/// written down by phone. The last save to arrive wins (R20 in proofs/RULES.md).
@MainActor
final class OwnFacts {
    typealias Thing = OwnSave.Thing
    private struct Place: Hashable { var phone: String, song: String, thing: Thing }
    /// What a person set one thing to on a phone, oldest first, from the first the server has not answered for.
    private struct Values {
        /// Nil until somebody signs in, when it was set with nobody known on the phone.
        var person: String?
        let group: Int?
        var values: [AnyHashable?]
        /// How many of them came before the server's last answer, and how many the server has taken.
        var answered = 0, taken = 0
        var mustArrive = true
        /// The note a removal is of, by its id on the server. One made in its place on the other phone is another note, and stays.
        var removed: String?
    }
    private var set: [Place: Values] = [:]
    /// Whose changes a phone keeps: the last who signed in, until they erase it.
    private var owner: [String: String] = [:]
    /// The phones whose person signed out by choice.
    private var isLeft: Set<String> = []
    private var writers: [String: String] = [:]
    private var savesRead = 0
    /// The saves read whose answer their phone has not heard, each with how many values it brings the answer for.
    private var unheard: [(save: Int, place: Place, count: Int)] = []
    /// The songs whose key name somebody corrected. Every key on one follows, on each phone as it hears of the name
    /// (proofs/tla/KeyNameCorrection.tla), so only the singers' keys, which the song itself holds, are held to a fact here.
    var corrected: Set<String> = []
    /// The kinds of change the server took.
    private(set) var sent: Set<PlayedKind> = []

    // MARK: What people do

    func changed(_ thing: Thing, of song: String, to value: AnyHashable?, removing note: String? = nil, in g: Int?, on phone: Phone) {
        let place = Place(phone: phone.name, song: song, thing: thing)
        // The switch turned after a sign-out by choice is the next person's; a setting is still the last one's.
        let person = isLeft.contains(phone.name) && thing == .songbook ? nil : owner[phone.name]
        if case .setting = thing {} else if let word = value as? String { writers[word] = person }
        if set[place] == nil || set[place]?.person != person { set[place] = Values(person: person, group: g, values: []) }
        set[place]!.values.append(value)
        // The phone may not have heard yet that the person is out of the group.
        let isOut = g.map { g in person.map { Server.now.groups[g].member($0) == nil } ?? false } ?? false
        (set[place]!.mustArrive, set[place]!.removed) = (!isOut, note)
    }
    /// A song kept after a teammate removed it is a new one, and takes along what its person made of it.
    func moved(to song: String, in g: Int, on phone: Phone) {
        let prefs = phone.store.prefs(song)
        func set(_ setting: String, _ value: AnyHashable?) { if let value { changed(.setting(setting), of: song, to: value, in: g, on: phone) } }
        set("viewKey", prefs.key)
        set("capo", prefs.capo == 0 ? nil : prefs.capo)
        set("textSize", prefs.size)
        set("fitOn", prefs.fit ? nil : false)
        set("progress", prefs.progress?.rawValue)
        for note in phone.store.lineNotes(song) { changed(.note(section: note.section, line: note.line), of: song, to: note.text, in: g, on: phone) }
        for layer in phone.store.inkLayers(song) where !layer.groups.isEmpty {
            changed(.drawing(key: layer.key, capo: layer.capo), of: song, to: Phone.drawn(layer.groups), in: g, on: phone)
        }
    }

    /// What somebody else left unsent on the phone may not be sent any more; what was set with nobody known is this person's.
    func signedIn(_ person: String, on phone: String) {
        for (place, values) in set where place.phone == phone {
            if values.person == nil { set[place]!.person = person } else if values.person != person { set[place] = nil }
        }
        for (word, writer) in writers where writer.isEmpty { writers[word] = person }
        owner[phone] = person
        isLeft.remove(phone)
    }
    /// What waited for a group is gone. What is not of a group waits for the same person, unless they erased it.
    func signedOut(_ phone: String, erasing: Bool) {
        set = set.filter { $0.key.phone != phone || !erasing && $0.value.group == nil }
        if erasing { owner[phone] = nil }
        isLeft.insert(phone)
    }
    func left(_ person: String, in g: Int, on phone: String) {
        set = set.filter { $0.key.phone != phone || $0.value.group != g }
        outOfGroup(person, in: g)
    }
    /// The person is out of the group, and their phone may not have heard.
    func outOfGroup(_ person: String, in g: Int) {
        for (place, values) in set where values.person == person && values.group == g { set[place]!.mustArrive = false }
    }

    // MARK: The facts

    func begin() { savesRead = Server.now.ownTaken.count }

    func broken(on phones: [Phone], id: (String) -> String) -> Broken? {
        let server = Server.now
        for (place, values) in set where id(place.song) != place.song {
            set[place] = nil
            set[Place(phone: place.phone, song: id(place.song), thing: place.thing)] = values
        }
        corrected = Set(corrected.map(id))
        for (place, values) in set {
            guard let g = values.group, let row = server.groups[g].rows.first(where: { $0.id == place.song }) else { continue }
            if row.gone || row.words["archived"] == AnyHashable(true) { set[place]!.mustArrive = false }
        }
        if let undone = readSaves() { return undone }
        if let stray = server.strays.first { return Broken(.leaked, "a phone sent \(stray), about a song that is not the group's") }
        for phone in phones where phone.isSignedIn { if let broken = broken(on: phone) { return broken } }
        return nil
    }

    private func isKey(_ place: Place) -> Bool {
        guard corrected.contains(place.song) else { return false }
        if case .drawing = place.thing { return true }
        return place.thing == .setting("viewKey")
    }

    private func readSaves() -> Broken? {
        let saves = Server.now.ownTaken
        defer { savesRead = saves.count }
        for (i, save) in saves.enumerated().dropFirst(savesRead) {
            sent.formUnion(Self.kinds(of: save))
            let place = Place(phone: save.phone, song: save.song, thing: save.thing)
            if isKey(place) { continue }
            let value = save.after.map { drawnWord($0) }
            let known = set[place].flatMap { $0.person == save.person ? $0 : nil }
            guard let known, let at = known.values.lastIndex(of: value), at >= known.answered else {
                if save.before == save.after { continue }
                let (was, now) = (save.before.map { drawnWord($0).base } ?? "nothing", value?.base ?? "nothing")
                return Broken(
                    .undone,
                    "\(save.person)'s phone \(save.phone) changed \(Self.plain(save.thing, of: save.song)) from \(was) to \(now), which they did not ask there now"
                )
            }
            set[place]!.taken = max(known.taken, at + 1)
            unheard.append((i, place, at + 1))
        }
        for (_, place, count) in unheard.filter({ saves[$0.save].isHeard }) {
            if let values = set[place], values.answered < count { set[place]!.answered = count }
        }
        unheard.removeAll { saves[$0.save].isHeard }
        return nil
    }

    private func drawnWord(_ value: AnyHashable) -> AnyHashable {
        guard let body = value.base as? String, let ink = InkLayer.note(in: body) else { return value }
        return Phone.drawn(ink.groups)
    }

    private static func plain(_ thing: Thing, of song: String) -> String {
        let title = Server.now.groups.flatMap(\.rows).first { $0.id == song }?.words["title"]?.base as? String ?? song
        switch thing {
        case .setting(let name): return "the \(name) of \(title)"
        case .note(_, let line): return "the note at line \(line) of \(title)"
        case .drawing(let key, let capo): return "the drawing in \(key) with capo \(capo) of \(title)"
        case .songbook: return "the Starter songs switch"
        }
    }

    private static func kinds(of save: OwnSave) -> [PlayedKind] {
        guard case .setting(let name) = save.thing else { return save.thing == .songbook ? [.starterSongs] : [] }
        let kind: PlayedKind? =
            switch name {
            case "viewKey": .ownKey
            case "capo": .capo
            case "textSize": .textSize
            case "progress": .progress
            default: nil
            }
        return [kind, UUID(uuidString: save.song) == nil ? .starterPrefs : nil].compactMap(\.self)
    }

    private func broken(on phone: Phone) -> Broken? {
        let server = Server.now
        let (name, person) = (phone.name, phone.person)
        for word in phone.keptWords().sorted() where writers[word] != person {
            return Broken(.leaked, "phone \(name) shows \(person) \(word), a note or drawing of \(writers[word] ?? "nobody")")
        }
        let shows = phone.store.showStarterSongs
        let held = server.showsSongbook[person]?.on ?? false
        if !phone.store.starterSongsUnsent, server.isSwitchHeard(on: name, of: person), shows != held {
            return Broken(.shown, "phone \(name) has \(person)'s Starter songs switch \(shows ? "on" : "off"), the server \(held ? "on" : "off")")
        }
        guard let g = phone.open, server.groups[g].member(person) != nil, server.isOwnRead(in: g, on: name, of: person) else { return nil }
        var songs = phone.waits(in: g) ? [] : server.groups[g].held(.song, by: person).filter { $0.words["archived"] != AnyHashable(true) }.map(\.id)
        if !server.isRead(.song, in: g, on: name) { songs = [] }
        if phone.store.starterPrefsToSend().isEmpty { songs += Order.starters.map(\.id) }
        for song in songs {
            let besidesKey = corrected.contains(song)
            let (shown, held) = (phone.shownOwn(song, besidesKey: besidesKey), phone.heldOwn(song, besidesKey: besidesKey))
            if shown != held {
                let title = phone.store.song(song)?.title ?? song
                return Broken(.shown, "phone \(name) shows \(person)'s own things on \(title) as \(shown), the server holds \(held)")
            }
        }
        return nil
    }

    func brokenAtTheEnd(on phones: [Phone]) -> Broken? {
        let server = Server.now
        for phone in phones {
            for (place, values) in set.sorted(by: { "\($0.key)" < "\($1.key)" }) where place.phone == phone.name && values.person == phone.person {
                guard values.mustArrive, values.taken < values.values.count, !isKey(place) else { continue }
                // With no group open, the settings of a Songbook song wait for one.
                if place.thing != .songbook, phone.open == nil { continue }
                if let g = values.group, server.groups[g].member(phone.person) == nil { continue }
                // What was made of a new song waits with it while the phone marks the song Not sent. Whether the server was right to refuse the song is
                // held by the facts of songs.
                if let g = values.group, phone.rows(of: g)?.sync?.refusedSongs[place.song] != nil { continue }
                if values.values.last! == nil, !holdsNote(place, of: values) { continue }
                let value = values.values.last!.map { "\($0.base)" } ?? "nothing"
                return Broken(
                    .lost, "\(phone.person)'s change of \(Self.plain(place.thing, of: place.song)) to \(value) on phone \(phone.name) never reached the server")
            }
        }
        return nil
    }

    /// Whether the server still holds the note or drawing somebody took away. One that never reached it has no removal to send, also when their
    /// other phone made one in its place since. The phone knows no id of one the server took while its answer was lost.
    private func holdsNote(_ place: Place, of removal: Values) -> Bool {
        if case .setting = place.thing { return true }
        let isAnswerLost = removal.taken > removal.answered && removal.values[removal.taken - 1] != nil
        return Server.now.notes.contains { note in
            !note.gone && note.author == removal.person && note.song == place.song && note.thing == place.thing
                && (removal.removed.map { $0 == note.id } ?? isAnswerLost)
        }
    }
}
