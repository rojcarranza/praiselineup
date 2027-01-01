import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (the owner's words: a leader's phone that holds an unsent change to a date from before the correction still sends the old key name;
/// and a person's own key for a catalog song goes with every save of their settings, so it has the same gap): when the owner corrects the name
/// of a licensed catalog song's key, what waits on a phone goes out under the new name and plays the chords it played. A key already on its way
/// says which version of the song it counts from, so the server can put it right. The orders of two leaders, a member and the correction are
/// played by proofs/cases/setlist.sh R6; here are the version each request names, a closed app, a catalog that cannot be read, a phone's
/// first read and a person in two churches.
@MainActor
final class CorrectedCatalogKeyTests: SyncTestCase {
    private let secondChurch = "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A"
    /// A song the church wrote down itself.
    private let ownSong = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F04"
    /// The owner's saves of the song: G, corrected to Em, and corrected back to G. The server moves the date's key and the person's own key in
    /// the save that corrects it.
    private var version = 1
    private var corrected: Bool { version == 2 }
    private var catalogStatus = 200

    private var catalogJSON: String {
        #"[{"publisher":"Probe Music Publishing","tempo":72,"timeSignature":"4\/4","id":"\#(song)","artist":"Probe Writers","stageNote":"","starter":false,"countIn":true,"key":"\#(corrected ? "Em" : "G")","copyright":"© 2024 Probe Music","feel":"","version":\#(version),"writers":"A. Writer","chordpro":"{title: Probe Anthem}\n[G]Holy [D]is the [Em]Lord","title":"Probe Anthem","archived":false,"licensor":"PraiseCharts"}]"#
    }
    private var ownKeyJSON: String {
        #"{"songID":"\#(song)","viewKey":"\#(corrected ? "C♯m" : "E")","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#
    }
    private var ownSongJSON: String { songJSON.replacingOccurrences(of: song, with: ownSong) }
    private func changes(dates: [String]) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T11:00:00Z","prefs":[\#(ownKeyJSON)],"sundays":[\#(dates.joined(separator: ","))],"readyMarks":[],"songs":[\#(ownSongJSON)]}"#
    }

    private func stubPhone() {
        stubChurch()
        SyncStub.routes["GET churches/\(church)/catalog-songs"] = { _ in (self.catalogStatus, self.catalogStatus == 200 ? self.catalogJSON : "{}") }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.changes(dates: [self.sundayJSON().replacingOccurrences(of: #""key":"D""#, with: #""key":"\#(self.corrected ? "Bm" : "D")""#)]))
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/key"] = { [song, lineupSong] body in
            let key = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["key"] as! String
            return (
                200,
                #"{"notes":"","tempo":80,"songID":"\#(song)","id":"\#(lineupSong)","links":[],"key":"\#(key)","arrangement":[],"position":0,"timeSignature":"4\/4"}"#
            )
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, self.sundayJSON()) }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.sundayJSON()) }
        for id in [church, secondChurch] { SyncStub.routes["PUT churches/\(id)/songs/\(song)/prefs"] = { _ in (200, self.ownKeyJSON) } }
    }

    /// A leader's phone that has read the church: the song in G, the coming date playing it in D, and this person's own key E.
    private func phone() async -> (Store, AccountModel, SyncEngine) {
        stubPhone()
        let (store, account, engine) = await device(at: dir)
        engine.catalogSwitch = { _ in true }
        await engine.syncNow()
        XCTAssertEqual(ownChart(store), "E plays E", "before the correction")
        return (store, account, engine)
    }

    /// The person's own key and the chord the chart's G becomes in it.
    private func ownChart(_ store: Store) -> String {
        let library = store.song(song)!
        let own = library.chartKey(store.prefs(song))
        return "\(own) plays \(ChordDisplay(writtenKey: library.key, key: own, capo: 0, nashville: false).name(for: "G"))"
    }

    /// Each key the phone sent, in order, with the version of the song it says the key counts from.
    private var keysSent: [String] {
        SyncStub.log.flatMap { call -> [String] in
            let json = (try? JSONSerialization.jsonObject(with: call.body)) as? [String: Any]
            func sent(_ name: String, _ key: String, _ body: [String: Any]?) -> String {
                "\(name) \(body?[key] ?? "none") from \(body?["songVersion"].map { "\($0)" } ?? "no version")"
            }
            if call.key.hasSuffix("/songs/\(lineupSong)/key") { return [sent("date", "key", json)] }
            if call.key.hasSuffix("/sundays/\(sunday)/songs") { return (json?["songs"] as? [[String: Any]] ?? []).map { sent("setlist", "key", $0) } }
            return call.key.hasSuffix("/prefs") ? [sent("own", "viewKey", json)] : []
        }
    }

    /// The leader picks A for the date and then moves their capo, which sends their whole settings, and closes the app before either is sent.
    func testWhatWaitedInAClosedAppGoesOutUnderTheCorrectedName() async {
        let (store, _, _) = await phone()
        store.setLineupKey("A", for: song, on: sunday)
        store.update(song) {
            $0.key = "E"
            $0.capo = 2
        }
        store.save()
        version = 2

        let (next, _, engine) = await device(at: dir)
        engine.catalogSwitch = { _ in true }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent.sorted(), ["date F#m from 2", "own C♯m from 2"])
        XCTAssertEqual(ownChart(next), "C♯m plays E")
        XCTAssertEqual(next.outbox, [])
    }

    /// Without the name the phone cannot tell whether the key is still right, so it keeps the change rather than send it.
    func testAKeyWaitsWhileTheCatalogCannotBeRead() async {
        let (store, _, engine) = await phone()
        store.setLineupKey("A", for: song, on: sunday)
        version = 2
        catalogStatus = 500
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(
            keysSent, ["own none from no version"], "a key set for the date clears the leader's own, which counts from no name; the date's key stays")
        XCTAssertTrue(store.outbox.contains(.key(sunday, song)))
        catalogStatus = 200
        await engine.syncNow()
        XCTAssertEqual(keysSent.first { $0.hasPrefix("date") }, "date F#m from 2")
        XCTAssertEqual(store.outbox, [])
    }

    /// Intent (found by the random orders of proofs/cases/R28.sh): a leader taken out of the group while such a change waits loses the group at
    /// the next full round. The phone reads the group before it sends the change, and the server has none for them any more.
    private func loseTheGroup(while change: (Store) -> Void) async {
        let (store, _, engine) = await phone()
        change(store)
        XCTAssertFalse(store.outbox.isEmpty)
        SyncStub.routes["GET churches"] = { _ in (200, "[]") }
        for route in ["", "/changes", "/catalog-songs", "/members", "/teams", "/invites"] {
            SyncStub.routes["GET churches/\(church)\(route)"] = { _ in (404, #"{"error":true,"reason":"Not Found"}"#) }
        }
        await engine.syncNow()
        XCTAssertEqual(store.groups.map(\.church.name), [])
    }

    func testAGroupTheLeaderWasTakenOutOfGoesWhileAKeyWaits() async {
        await loseTheGroup { $0.setLineupKey("A", for: song, on: sunday) }
    }

    func testAGroupTheLeaderWasTakenOutOfGoesWhileACorrectedNameWaits() async {
        await loseTheGroup { store in
            let opened = store.song(ownSong)!
            var draft = SongEditorDraft(song: opened)
            draft.key = "Em"
            store.saveFromEditor(draft.song(existing: opened, id: ownSong), openedOn: store.editorOpening(opened))
        }
    }

    /// The same phone, with the second church open. Each church's catalog is read on its own, and the person's key is one for both.
    private func phoneInTwoChurches() async -> (Store, AccountModel, SyncEngine) {
        let (_, _, first) = await phone()
        let role = #""role":"church_admin","country":"NL""#
        SyncStub.routes["GET churches"] = { _ in
            (200, #"[{"name":"Probe Church","id":"\#(self.church)",\#(role)},{"name":"Second Church","id":"\#(self.secondChurch)",\#(role)}]"#)
        }
        for route in ["members", "teams", "invites", "catalog-songs"] {
            SyncStub.routes["GET churches/\(secondChurch)/\(route)"] = SyncStub.routes["GET churches/\(church)/\(route)"]
        }
        SyncStub.routes["GET churches/\(secondChurch)/changes"] = { _ in (200, self.changes(dates: [])) }
        SyncStub.routes["GET churches/\(secondChurch)/teams/\(team)/posts"] = { _ in (200, "[]") }
        await first.syncNow()
        let (store, account, engine) = await device(at: dir)
        engine.catalogSwitch = { _ in true }
        await account.open(group: UUID(uuidString: secondChurch)!)
        await engine.syncNow()
        XCTAssertEqual(ownChart(store), "E plays E", "both churches hold the song in G")
        XCTAssertEqual(store.state.visibleParked[church]?.sync?.catalog.map(\.key), ["G"])
        return (store, account, engine)
    }

    /// The second church to bring the name leaves the person's key as it is.
    func testAnOwnKeyInTwoChurchesIsCorrectedOnce() async {
        let (store, account, engine) = await phoneInTwoChurches()
        store.update(song) { $0.capo = 2 }
        version = 2
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(ownChart(store), "C♯m plays E")
        await account.open(group: UUID(uuidString: church)!)
        store.update(song) { $0.capo = 3 }
        await engine.syncNow()
        XCTAssertEqual(ownChart(store), "C♯m plays E", "the other church's copy is corrected now")
        XCTAssertEqual(Set(keysSent), ["own C♯m from 2"])
    }

    /// The owner takes a correction back. The first church has not read the song since before both, so its copy has the name the song has again.
    /// Light rounds, because a full one reads the church that is not open too.
    func testAnOwnKeyInTwoChurchesFollowsACorrectionTakenBack() async {
        let (store, _, engine) = await phoneInTwoChurches()
        store.update(song) { $0.capo = 2 }
        version = 2
        await engine.syncLight()
        XCTAssertEqual(ownChart(store), "C♯m plays E")
        XCTAssertEqual(store.state.visibleParked[church]?.sync?.catalog.map(\.key), ["G"], "the first church has not read the correction")
        store.update(song) { $0.capo = 3 }
        version = 3
        SyncStub.log.removeAll()
        await engine.syncLight()
        XCTAssertEqual(ownChart(store), "E plays E")
        XCTAssertEqual(keysSent, ["own E from 3"])
    }

    /// A song that is not the catalog's has no such version: only the phone and its own group correct its name.
    func testOnlyACatalogSongsKeyNamesItsVersion() async {
        let (store, _, engine) = await phone()
        var lineup = store.lineup(for: sunday)
        lineup.entries[0].note = "Softly"
        lineup.entries.append(LineupEntry(songID: ownSong, key: "A"))
        store.saveLineup(lineup, for: sunday, publish: false)
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent, ["setlist D from 1", "setlist A from no version"])
    }

    /// A phone's first read brings the date before the correction and the song after it. The phone holds no older copy to tell by.
    func testAFirstReadTakesTheDateAndTheNameTogether() async {
        stubPhone()
        let changes = SyncStub.routes["GET churches/\(church)/changes"]!
        SyncStub.routes["GET churches/\(church)/changes"] = { body in
            defer { self.version = 2 }
            return changes(body)
        }
        let (store, _, engine) = await device(at: dir)
        engine.catalogSwitch = { _ in true }
        await engine.syncNow()
        XCTAssertEqual(store.song(song)?.key, "Em")
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.key), ["Bm"])
        XCTAssertEqual(ownChart(store), "C♯m plays E")
    }
}
