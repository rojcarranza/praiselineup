import Foundation

@testable import Domain
@testable import PraiseLineup

/// A church's server with one song, one published date that plays it, its notes and each reader's own settings. It follows the backend's rules:
/// a song saved on an older version is refused, only its author changes a note, a note that is not shared is its author's alone, and `/changes`
/// answers what changed since the phone's last read.
@MainActor
final class OneSongServer {
    /// Who is asking: the phones here sync one after another.
    var reader: String
    private let test: SyncTestCase
    private(set) var song: [String: Any] = [:]
    private var songAt = 0, dateAt = 0, clock = 0
    private var holdsTheSong = true
    private var isCatalogSong = false
    var dateKey = "G" { didSet { dateAt = tick() } }
    private var notes: [(row: [String: Any], at: Int, gone: Bool)] = []
    private var prefs: [String: (row: [String: Any], at: Int)] = [:]

    init(_ test: SyncTestCase) {
        self.test = test
        reader = test.me
        start()
    }

    private func tick() -> Int {
        clock += 1
        return clock
    }
    private func iso(_ at: Int) -> String { APIClient.iso(Date(timeIntervalSince1970: 1_793_357_760 + Double(at))) }
    private func text(_ value: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: value), as: UTF8.self) }
    private func read(_ body: Data) -> [String: Any] { try! JSONSerialization.jsonObject(with: body) as! [String: Any] }

    /// Every note as the server holds it.
    var held: [[String: Any]] { notes.filter { !$0.gone }.map(\.row) }

    private func seen(_ note: (row: [String: Any], at: Int, gone: Bool)) -> [String: Any] {
        if !note.gone, note.row["authorID"] as? String == reader || note.row["shared"] as? Bool == true { return note.row }
        return [
            "id": note.row["id"]!, "songID": test.song, "sectionIndex": 0, "lineIndex": 0, "body": "", "shared": false, "deletedAt": iso(note.at),
        ]
    }

    private var date: [String: Any] {
        var date = read(Data(test.sundayJSON().utf8))
        var row = (date["songs"] as! [[String: Any]])[0]
        row["key"] = dateKey
        date["songs"] = [row]
        return date
    }

    /// Reads as a member who may lead, so one reader can correct what another drew on and share it. A server that does not hold the song yet
    /// gets it with a phone's first save.
    func start(
        holdingTheSong: Bool = true, inTheCatalog: Bool = false, chart: String = "{title: Holy}\n{key: G}\n[D]Holy [G]holy [A]holy"
    ) {
        holdsTheSong = holdingTheSong
        isCatalogSong = inTheCatalog
        clock = 0
        notes = []
        prefs = [:]
        song = read(Data(test.songJSON.utf8))
        song["key"] = "G"
        song["chordpro"] = chart
        songAt = tick()
        dateKey = "G"
        SyncStub.reset()
        test.stubChurch()
        let church = "churches/\(test.church)"
        let path = "\(church)/songs/\(test.song)"
        func user() -> String { #"{"ageConfirmed16":true,"displayName":"\#(reader == test.me ? "Anna Probe" : "Daniel Bakker")","id":"\#(reader)"}"# }
        SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(user()),"token":"tok"}"#) }
        SyncStub.routes["GET me"] = { _ in (200, user()) }
        SyncStub.routes["GET \(church)/changes"] = { [self] _ in
            let query = SyncStub.log.last { $0.key == "GET \(church)/changes" }?.query ?? ""
            let since = URLComponents(string: "?\(query)")?.queryItems?.first { $0.name == "since" }?.value
            @MainActor func changed(_ at: Int) -> Bool { since.map { iso(at) > $0 } ?? true }
            let mine = prefs[reader].flatMap { changed($0.at) ? $0.row : nil }
            return (
                200,
                text(
                    [
                        "serverTime": iso(clock), "songs": holdsTheSong && !isCatalogSong && changed(songAt) ? [song] : [],
                        "sundays": holdsTheSong && changed(dateAt) ? [date] : [],
                        "prefs": mine.map { [$0] } ?? [], "notes": notes.filter { changed($0.at) }.map(seen), "readyMarks": [Any](),
                    ] as [String: Any])
            )
        }
        if inTheCatalog {
            song["licensor"] = "PraiseCharts"
            SyncStub.routes["GET \(church)/catalog-songs"] = { [self] _ in (200, text([song])) }
        }
        SyncStub.routes["POST \(church)/songs"] = { [self] _ in
            if !holdsTheSong {
                holdsTheSong = true
                songAt = tick()
                dateAt = tick()
            }
            return (200, text(song))
        }
        SyncStub.routes["PUT \(path)"] = { [self] body in
            let sent = read(body)
            guard sent["baseVersion"] as? Int == song["version"] as? Int else { return (409, text(["message": "The song changed", "server": song])) }
            song.merge(sent.filter { $0.key != "baseVersion" }) { $1 }
            song["version"] = song["version"] as! Int + 1
            songAt = tick()
            return (200, text(song))
        }
        SyncStub.routes["PUT \(path)/prefs"] = { [self] body in
            // A save writes the settings it names and leaves the rest (`SettingsServer`).
            let sent = read(body)
            var row =
                prefs[reader]?.row
                ?? ["capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "songID": test.song]
            for name in sent["changed"] as! [String] { row[name] = sent[name] }
            prefs[reader] = (row, tick())
            return (200, text(row))
        }
        SyncStub.routes["PUT \(church)/sundays/\(test.sunday)/songs/\(test.lineupSong)/key"] = { [self] body in
            dateKey = read(body)["key"] as! String
            return (200, text((date["songs"] as! [[String: Any]])[0]))
        }
        SyncStub.routes["GET \(path)/notes"] = { [self] _ in (200, text(notes.map(seen).filter { $0["deletedAt"] == nil })) }
        SyncStub.routes["POST \(path)/notes"] = { [self] body in
            let id = UUID().uuidString
            let sent = read(body)
            var row: [String: Any] = [
                "id": id, "songID": test.song, "authorID": reader, "sectionIndex": 0, "lineIndex": 0, "body": sent["body"]!,
                "shared": sent["shared"] as? Bool ?? false,
            ]
            row["lineupSongID"] = sent["lineupSongID"]
            notes.append((row, tick(), false))
            let place = notes.count - 1
            SyncStub.routes["PATCH \(church)/notes/\(id)"] = { [self] body in
                guard notes.indices.contains(place), !notes[place].gone, notes[place].row["authorID"] as? String == reader else { return (404, "{}") }
                notes[place] = (notes[place].row.merging(read(body)) { $1 }, tick(), false)
                return (200, text(notes[place].row))
            }
            SyncStub.routes["DELETE \(church)/notes/\(id)"] = { [self] _ in
                guard notes.indices.contains(place), !notes[place].gone, notes[place].row["authorID"] as? String == reader else { return (404, "{}") }
                notes[place] = (notes[place].row, tick(), true)
                return (204, "")
            }
            return (200, text(row))
        }
    }

    /// The owner's correction of a catalog song, which moves the date's key with it.
    func ownerCorrects(to key: String) {
        song["key"] = key
        song["chordpro"] = "{title: Holy}\n{key: \(key)}\n[D]Holy [G]holy [A]holy"
        song["version"] = song["version"] as! Int + 1
        songAt = tick()
        dateKey = key
    }

    /// What an app says about the chart a drawing was made on: one from before drawings named it nothing, and one from before its text was kept
    /// its key and how many chords stand on each note.
    enum OlderApp: CaseIterable { case namesNoChart, namesNoText }

    /// Every note as an older app sends it.
    func forgetCharts(_ app: OlderApp = .namesNoChart) { sendFromOlderApp(app) { $0 } }

    /// One more stroke on every drawing, by such an app.
    func olderAppAdds(_ group: InkGroup, _ app: OlderApp = .namesNoChart) { sendFromOlderApp(app) { $0 + [group] } }

    private func sendFromOlderApp(_ app: OlderApp, _ change: ([InkGroup]) -> [InkGroup]) {
        for i in notes.indices {
            let ink = InkLayer.note(in: notes[i].row["body"] as! String)!
            var chart = app == .namesNoChart ? nil : ink.chart
            chart?.chordPro = nil
            notes[i].row["body"] = InkLayer(key: ink.key, capo: ink.capo, lyricsOnly: ink.lyricsOnly, groups: change(ink.groups), chart: chart).noteBody!
            notes[i].at = tick()
        }
    }

    /// A drawing such an app makes as a note of its own.
    func olderAppPosts(_ layer: InkLayer, by author: String) {
        reader = author
        _ = SyncStub.routes["POST churches/\(test.church)/songs/\(test.song)/notes"]!(Data(text(["body": layer.noteBody!]).utf8))
    }
}

extension Array {
    /// Every order of the elements.
    var orders: [[Element]] {
        guard count > 1 else { return [self] }
        return indices.flatMap { i -> [[Element]] in
            var rest = self
            let first = rest.remove(at: i)
            return rest.orders.map { [first] + $0 }
        }
    }
}
