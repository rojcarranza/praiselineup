import XCTest

/// One person's settings on one song as praiselineup-backend keeps them (`SongPrefRoutes.write`), for a group's song and for a starter song the
/// app carries. A save that names what it changes (`changed`) writes those settings alone, and one it names and leaves out takes its default. A
/// save that names nothing, as an app from before that field sends it, writes all of them, but keeps lyrics only, the progress mark and the two
/// chord lists it leaves out. The row says whether the person chose lyrics only on or off, as `lyricsOnly` is false also when they never did.
/// `/changes` carries the row to every phone that has not read it since it last changed.
@MainActor
final class SettingsServer {
    let song: String
    let isStarter: Bool
    /// The route a phone saves to.
    let path: String
    private(set) var row: [String: Any]?
    /// What each save carried, oldest first.
    private(set) var saves: [[String: Any]] = []
    /// The server's time, a second later after each save, and when the row was last written.
    private var now = ISO8601DateFormatter().date(from: "2026-10-30T10:55:54Z")!
    private var written: Date?
    /// The names in the server's own saved answer to a save.
    private let shape: Set<String>

    private static let defaults: [String: Any] = [
        "capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "showDiagrams": false, "chordMarks": [Any](),
        "addedChords": [Any](),
    ]
    private static let settings = Set(defaults.keys).union(["viewKey", "textSize", "practiceTempo", "scrollSpeed", "progress"])
    private static let keptWhenLeftOut: Set = ["lyricsOnly", "progress", "chordMarks", "addedChords"]

    /// Takes the song's save route and the group's `/changes`, which keeps answering the rest of what it answered before.
    init(song: String, isStarter: Bool, church: String) {
        self.song = song
        self.isStarter = isStarter
        path = isStarter ? "PUT me/starter-prefs/\(song)" : "PUT churches/\(church)/songs/\(song)/prefs"
        let saved = Bundle(for: Self.self).url(forResource: isStarter ? "starter-prefs-put" : "prefs-put", withExtension: "json")!
        shape = Set((try! JSONSerialization.jsonObject(with: Data(contentsOf: saved)) as! [String: Any]).keys)
        let changes = "GET churches/\(church)/changes"
        let before = SyncStub.routes[changes]
        SyncStub.routes[path] = { [self] body in (200, Self.text(take(body))) }
        SyncStub.routes[changes] = { [self] body in
            let (status, text) = before?(body) ?? (404, "{}")
            guard status == 200 else { return (status, text) }
            var json = try! JSONSerialization.jsonObject(with: Data(text.utf8)) as! [String: Any]
            let query = SyncStub.log.last { $0.key == changes }?.query
            let since = query.map { ISO8601DateFormatter().date(from: URLComponents(string: "?\($0)")!.queryItems!.first { $0.name == "since" }!.value!)! }
            json[isStarter ? "starterPrefs" : "prefs"] = written.map { $0 > since ?? .distantPast } == true ? [row!] : [Any]()
            json["serverTime"] = ISO8601DateFormatter().string(from: now)
            return (200, Self.text(json))
        }
    }

    private func take(_ body: Data) -> [String: Any] {
        let sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
        saves.append(sent)
        var kept = row ?? Self.defaults.merging(["songID": song, "lyricsOnlyChosen": false]) { $1 }
        let named = (sent["changed"] as? [String]).map(Set.init) ?? Self.settings.subtracting(Self.keptWhenLeftOut.subtracting(sent.keys))
        for name in named.intersection(Self.settings) { kept[name] = sent[name] ?? Self.defaults[name] }
        if named.contains("lyricsOnly") { kept["lyricsOnlyChosen"] = sent["lyricsOnly"] != nil }
        now += 1
        written = now
        kept["updatedAt"] = ISO8601DateFormatter().string(from: now)
        XCTAssertTrue(Set(kept.keys).isSubset(of: shape), "the stand-in answers only what the server's own answer holds: \(kept.keys.sorted())")
        row = kept
        return kept
    }

    private static func text(_ json: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self) }
}
