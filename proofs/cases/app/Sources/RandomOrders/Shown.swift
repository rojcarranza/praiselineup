import Domain
import Foundation
import PretendServer

@testable import PraiseLineup

/// What a phone shows of a group and what the server holds of it for the same person, each row in one line, so the two can be compared.
extension Phone {
    /// Before the dates here, so Home lists them all.
    private static let today = Date(timeIntervalSince1970: 1_793_000_000)
    // Both sides are read after every step, and making a formatter or matching a chart took a fifth of the program's time.
    private static let clock = ISO8601DateFormatter()
    private static var chordsRead: [String: String] = [:], singersRead: [String: String] = [:]
    private static func time(_ date: Date) -> String { clock.string(from: date) }

    /// The rows of a kind the phone shows for a group; nil when it has no screen for them. A row its screen marks Not sent is left out: the
    /// screen says the team has not seen it. The server may hold it all the same, when the answer to its first save was lost. A date's keys of
    /// the songs in `corrected` are left out on both sides (`OwnFacts.corrected`).
    func shown(_ kind: Kind, in g: Int, besidesKeysOf corrected: Set<String> = []) -> [String]? {
        let id = Server.now.groups[g].id
        guard let rows = rows(of: g) else { return nil }
        switch kind {
        case .song:
            return rows.songs.filter { $0.own != true && $0.archived != true && rows.sync?.refusedSongs[$0.id] == nil }.map { song in
                line(song.title, song.key, "\(song.bpm)", song.time, song.stageNote ?? "", chords(song.chordPro), singers(song.chordPro))
            }
        case .date where g == open:
            return (store.state.services ?? []).filter { store.refusal(ofDate: $0.id) == nil }.map { date in
                let lineup = store.lineup(for: date.id)
                let songs = lineup.entries.map { entry in
                    let song = store.lineupSong(entry)
                    return [
                        song?.title ?? "a missing song", corrected.contains(entry.songID) ? "" : song?.key ?? "", "\(song?.bpm ?? 0)", song?.time ?? "",
                        entry.note ?? "",
                    ].joined(separator: " ")
                }
                let parts = date.assignments.map { part, who in
                    switch who {
                    case .account(let id): "\(part) \(Server.name(of: id.uuidString) ?? "nobody")"
                    case .name(let name): "\(part) \(name)"
                    }
                }
                return line(
                    date.place, Self.time(date.date), parts.sorted().joined(separator: ", "), songs.joined(separator: ", "), lineup.scriptNote ?? "",
                    lineup.link ?? "", date.lineup.rawValue, store.cantMake(date) ? "cannot make it" : "")
            }
        case .date:
            return store.builtLineupDates(now: Self.today).filter { $0.group.id.uuidString == id && !$0.refused }.map {
                line(Self.time($0.date.date), $0.date.songs.map { "\($0) songs" } ?? "no songs shown")
            }
        case .event:
            return store.lineupEvents(now: Self.today).filter { $0.group.id.uuidString == id && $0.event.deliveryState.refusal == nil }.map {
                line($0.event.title, Self.time($0.event.startsAt), $0.event.place, $0.event.note)
            }
        // Only the open group has a feed on a screen.
        case .post: return g == open ? store.feed().filter { $0.deliveryState.refusal == nil }.map { line("\($0.kind)", $0.body) } : nil
        case .parts: return store.state.groups[id]?.church.parts
        case .mine: return nil
        }
    }

    /// `emptied` is how a leader reads a published setlist with every song taken out, while the team still reads the earlier one.
    func held(_ kind: Kind, in g: Int, emptied: String = "editWaiting", besidesKeysOf corrected: Set<String> = []) -> [String] {
        let server = Server.now
        let group = server.groups[g]
        func word(_ row: Row, _ name: String) -> String { row.words[name]?.base as? String ?? "" }
        if kind == .parts { return group.parts }
        func title(_ song: String) -> Row { group.rows.first { $0.id == song }! }
        return (kind == .post ? server.feed(in: g, for: person) : group.held(kind, by: person)).filter { $0.words["archived"] != AnyHashable(true) }.map {
            row in
            switch kind {
            case .song:
                line(
                    word(row, "title"), word(row, "key"), "\(row.words["tempo"] as? Int ?? 0)", word(row, "timeSignature"), word(row, "stageNote"),
                    chords(word(row, "chordpro")), singers(word(row, "chordpro")))
            case .date:
                {
                    let setlist = server.reads(row, g, person)
                    guard g == open else { return line(word(row, "serviceAt"), "\(setlist.songs.count) songs") }
                    let songs = setlist.songs.map {
                        [word(title($0.songID), "title"), corrected.contains($0.songID) ? "" : $0.key, "\($0.tempo ?? 0)", $0.time, $0.notes].joined(
                            separator: " ")
                    }
                    let phase =
                        row.seen && (row.copy == nil || !group.leads(person))
                        ? "published" : row.seen ? (setlist.songs.isEmpty ? emptied : "editWaiting") : setlist.songs.isEmpty ? "none" : "draft"
                    return line(
                        word(row, "place"), word(row, "serviceAt"),
                        row.roles.map { "\($0.part) \(server.groups[g].guest($0.person)?.name ?? $0.person)" }.sorted().joined(separator: ", "),
                        songs.joined(separator: ", "), setlist.scriptNote, setlist.link, phase, row.cantMake.contains(person) ? "cannot make it" : "")
                }()
            case .event: line(word(row, "title"), word(row, "startsAt"), word(row, "place"), word(row, "note"))
            case .post: line(word(row, "kind"), word(row, "body"))
            case .parts, .mine: ""
            }
        }
    }

    private func line(_ words: String...) -> String { words.filter { !$0.isEmpty }.joined(separator: " | ") }

    private func chords(_ chart: String) -> String {
        if let read = Self.chordsRead[chart] { return read }
        let read = chart.matches(of: /\[([^\]]+)\]/).map { String($0.1) }.joined(separator: ",")
        Self.chordsRead[chart] = read
        return read
    }
    private func singers(_ chart: String) -> String {
        if let read = Self.singersRead[chart] { return read }
        let read = chart.matches(of: /x_singer_key: ([^:]+: [^}]+)\}/).map { String($0.1) }.joined(separator: ",")
        Self.singersRead[chart] = read
        return read
    }

    /// The songs of the open group's dates this person marked ready, as "date song".
    func shownReady() -> [String] {
        (store.state.services ?? []).filter { store.refusal(ofDate: $0.id) == nil }.flatMap { date in
            store.lineup(for: date.id).entries.filter { store.isReady($0.songID, on: date.id) }.map { "\(date.place) \(store.song($0.songID)?.title ?? "")" }
        }
    }
    func heldReady(in g: Int) -> [String] {
        let server = Server.now
        let group = server.groups[g]
        return group.held(.date, by: person).flatMap { row in
            server.reads(row, g, person).songs.filter { song in
                (group.ready + group.kept.map(\.mark)).contains { $0.song == song.id && $0.person == person && $0.on }
            }.map { song in
                "\(row.words["place"]?.base as? String ?? "") \(group.rows.first { $0.id == song.songID }!.words["title"]?.base as? String ?? "")"
            }
        }
    }

    /// Every word somebody typed that this phone keeps of a group, hidden rows too.
    func typed(in g: Int) -> Set<String> {
        guard let rows = rows(of: g) else { return [] }
        var words = rows.songs.filter { $0.own != true }.map(\.title)
        words += (rows.services ?? []).map(\.place)
        words += (rows.lineups ?? [:]).values.flatMap { [$0.scriptNote ?? "", $0.link ?? ""] + $0.entries.compactMap(\.note) }
        words += (rows.sync?.events ?? []).map(\.title) + (rows.team?.posts ?? []).map(\.body)
        words += (rows.sync?.people ?? []).map(\.displayName) + (rows.sync?.reports ?? []).map(\.postBody)
        words += store.state.groups[Server.now.groups[g].id]?.church.parts ?? []
        return Set(words.filter { !$0.isEmpty })
    }
}
