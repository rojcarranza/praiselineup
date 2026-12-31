import ChordKit
import Domain
import Foundation
import PretendServer
import StarterSongs

@testable import PraiseLineup

/// The steps that change what a person keeps for themselves: on a song of the open group, on one of the Songbook's, on a song of their own,
/// and the Starter songs switch.
extension Order {
    /// The first songs of the Songbook the app carries.
    static let starters = Array(SampleGroup.bundled.filter { $0.archived != true }.prefix(3))

    /// Settings' Starter songs switch, which a phone shows to whoever is signed in or plays alone.
    func turnSongbook(_ on: Bool, on phone: Phone) async -> Bool {
        guard phone.isSignedIn || phone.store.isJustMe, phone.store.showStarterSongs != on else { return false }
        facts.own.changed(.songbook, of: "", to: on, in: nil, on: phone)
        await phone.account.setStarterSongs(on)
        return true
    }

    /// The song a step names, and the group it is of. A Songbook song has a page while the switch shows it.
    private func song(_ rest: [String], on phone: Phone) -> (song: Song, group: Int?, isMine: Bool)? {
        let store = phone.store
        guard phone.isSignedIn || store.isJustMe, phone.editor == nil else { return nil }
        switch rest.first {
        case "song":
            guard let g = phone.open, let song = pick(store.state.customSongs.filter { $0.own != true && $0.archived != true }, rest) else { return nil }
            return (song, g, false)
        case "starter": return store.showStarterSongs ? pick(Self.starters, rest).map { ($0, nil, false) } : nil
        case "mine": return pick(store.state.customSongs.filter { $0.own == true }, rest).map { ($0, nil, true) }
        default: return nil
        }
    }

    /// Does a step of these; nil when it is none of them.
    func keep(_ verb: String, _ rest: [String], on phone: Phone) -> Bool? {
        let store = phone.store
        if verb == "adds", rest == ["mine"] {
            guard phone.isSignedIn || store.isJustMe else { return false }
            let title = nextWord(by: phone, in: nil)
            // A song of the person's own has an id like the server's when it came from a file another phone shared or an older app saved.
            var song = Song(id: UUID().uuidString, title: title, artist: "", key: "G", time: "4/4", bpm: 60, starter: false, chordPro: "[G]la [C]la")
            song.own = true
            return store.add(song, to: .mine)
        }
        guard ["picks", "capos", "sizes", "marks", "jots", "unjots", "draws", "erases"].contains(verb) else { return nil }
        guard let (song, g, isMine) = song(rest, on: phone) else { return false }
        let id = song.id
        let prefs = store.prefs(id)
        func changes(_ setting: String, to value: AnyHashable?) {
            if !isMine { facts.own.changed(.setting(setting), of: id, to: value, in: g, on: phone) }
        }
        let n = words
        switch verb {
        case "picks":  // KeySheet
            let key = KeyNames.all[(KeyNames.index(of: song.chartKey(prefs)) + 1 + n % 11) % 12]
            changes("viewKey", to: key == song.key ? nil : key)
            store.update(id) { $0.choose(key, on: song) }
        case "capos":  // KeySheet, the capo
            let capo = (prefs.capo + 1 + n % 7) % 8
            changes("capo", to: capo)
            store.update(id) { $0.capo = capo }
        case "sizes":  // SongDisplaySheet, A+
            let size = 14 + ((prefs.size ?? 14) - 14 + 1 + n % 9) % 10
            changes("textSize", to: size)
            changes("fitOn", to: false)
            store.update(id) { ($0.fit, $0.size) = (false, size) }
        case "marks":  // The song's page and its row in Library, the next mark after the one it has
            let next: [SongProgress?] = [.learning, .canPlay, .byHeart, nil]
            let mark = next[(next.firstIndex(of: prefs.progress)! + 1) % 4]
            changes("progress", to: mark?.rawValue ?? "")
            store.setProgress(mark, for: id)
        case "jots", "unjots":  // LineNoteSheet, on the first line or on its section's heading
            guard rest.first != "starter", let at = pick([0, LineNote.heading], rest, after: "line") else { return false }
            if verb == "unjots" {
                guard let note = store.lineNote(id, section: 0, line: at) else { return false }
                if !isMine { facts.own.changed(.note(section: 0, line: at), of: id, to: nil, removing: note.noteID, in: g, on: phone) }
                store.removeLineNote(for: id, section: 0, line: at)
            } else {
                let word = nextWord(by: phone, in: g)
                if !isMine { facts.own.changed(.note(section: 0, line: at), of: id, to: word, in: g, on: phone) }
                store.setLineNote(word, for: id, section: 0, line: at)
            }
        default:  // DrawOnChart, on the first word
            guard rest.first != "starter" else { return false }
            let key = song.chartKey(prefs)
            let drawn = store.ink(id, key: key, capo: prefs.capo, lyricsOnly: false)
            if verb == "erases", drawn?.groups.isEmpty != false { return false }
            let word = verb == "erases" ? nil : nextWord(by: phone, in: g)
            if !isMine {
                let erased = verb == "erases" ? drawn?.noteID : nil
                facts.own.changed(.drawing(key: drawn?.key ?? key, capo: prefs.capo), of: id, to: word, removing: erased, in: g, on: phone)
            }
            let ink = word.map { InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data($0.utf8)) }
            store.setInk(ink.map { [$0] } ?? [], for: id, key: key, capo: prefs.capo, lyricsOnly: false)
        }
        return true
    }
}

/// What a phone keeps for its person on a song, and what the server holds of it, each in one line.
extension Phone {
    func shownOwn(_ song: String, besidesKey: Bool) -> String {
        let prefs = store.prefs(song)
        let notes = store.lineNotes(song).map { "\($0.section).\($0.line) \($0.text)" }
        let ink = store.inkLayers(song).filter { !$0.groups.isEmpty }.map { "capo \($0.capo) \(Self.drawn($0.groups))" }
        return Self.own(
            besidesKey ? "" : prefs.key ?? "", capo: prefs.capo, size: prefs.fit ? nil : prefs.size, mark: prefs.progress?.rawValue ?? "", notes: notes,
            ink: ink)
    }

    func heldOwn(_ song: String, besidesKey: Bool) -> String {
        let row = Server.now.settings[person]?[song]?.values ?? [:]
        let notes = Server.now.notes.filter { $0.author == person && $0.song == song && !$0.gone }.map { ($0, InkLayer.note(in: $0.body)) }
        return Self.own(
            besidesKey ? "" : row["viewKey"] as? String ?? "", capo: row["capo"] as? Int ?? 0,
            size: row["fitOn"] as? Bool == false ? row["textSize"] as? Int : nil, mark: row["progress"] as? String ?? "",
            notes: notes.filter { $0.1 == nil }.map { "\($0.0.section).\($0.0.line) \($0.0.body)" },
            ink: notes.compactMap(\.1).map { "capo \($0.capo) \(Self.drawn($0.groups))" })
    }

    private static func own(_ key: String, capo: Int, size: Int?, mark: String, notes: [String], ink: [String]) -> String {
        let all = [
            key.isEmpty ? nil : "key \(key)", capo == 0 ? nil : "capo \(capo)", size.map { "size \($0)" }, mark.isEmpty ? nil : mark,
            notes.isEmpty ? nil : "notes \(notes.sorted().joined(separator: ", "))",
            ink.isEmpty ? nil : "drawings \(ink.sorted().joined(separator: ", "))",
        ]
        let words = all.compactMap(\.self)
        return words.isEmpty ? "untouched" : words.joined(separator: " | ")
    }

    /// The word each drawing stands for in an order.
    static func drawn(_ groups: [InkGroup]) -> String { groups.map { String(decoding: $0.drawing, as: UTF8.self) }.joined(separator: " ") }

    /// Every word of a note or drawing this phone keeps on songs that are not its person's own.
    func keptWords() -> [String] {
        let mine = Set(store.state.customSongs.filter { $0.own == true }.map(\.id))
        let state = store.state
        return state.lineNotes.filter { !mine.contains($0.key) }.values.flatMap { $0.map(\.text) }
            + state.ink.filter { !mine.contains($0.key) }.values.flatMap { $0.flatMap(\.groups).map { String(decoding: $0.drawing, as: UTF8.self) } }
            + (state.sharedLineNotes.values.flatMap { $0.map(\.text) } + state.sharedInk.values.flatMap { $0.flatMap(\.groups).map { _ in "a shared drawing" } })
    }
}
