import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (the owner's words: a leader's phone that holds an unsent change to a date from before the correction still sends the old key name;
/// and a person's own key for a catalog song goes with every save of their settings, so it has the same gap): when the owner corrects the name
/// of a licensed catalog song's key, what waits on a phone goes out under the new name and plays the chords it played. The server cannot put
/// it right: it takes an old name for a key somebody chose. The orders of two leaders, a member and the correction are played by
/// proofs/cases/setlist.sh R6; here are a closed app, a catalog that cannot be read and a person in two churches.
@MainActor
final class CorrectedCatalogKeyTests: SyncTestCase {
    private let secondChurch = "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A"
    /// What the server names the song's key. The server moves the date's key and the person's own key in the save that corrects it.
    private var corrected = false
    private var catalogStatus = 200

    private var catalogJSON: String {
        #"[{"publisher":"Probe Music Publishing","tempo":72,"timeSignature":"4\/4","id":"\#(song)","artist":"Probe Writers","stageNote":"","starter":false,"countIn":true,"key":"\#(corrected ? "Em" : "G")","copyright":"© 2024 Probe Music","feel":"","version":\#(corrected ? 2 : 1),"writers":"A. Writer","chordpro":"{title: Probe Anthem}\n[G]Holy [D]is the [Em]Lord","title":"Probe Anthem","archived":false,"licensor":"PraiseCharts"}]"#
    }
    private var ownKeyJSON: String {
        #"{"songID":"\#(song)","viewKey":"\#(corrected ? "C♯m" : "E")","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#
    }
    private func changes(dates: [String]) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T11:00:00Z","prefs":[\#(ownKeyJSON)],"sundays":[\#(dates.joined(separator: ","))],"readyMarks":[],"songs":[]}"#
    }

    /// A leader's phone that has read the church: the song in G, the coming date playing it in D, and this person's own key E.
    private func phone() async -> (Store, AccountModel, SyncEngine) {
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
        for id in [church, secondChurch] { SyncStub.routes["PUT churches/\(id)/songs/\(song)/prefs"] = { _ in (200, self.ownKeyJSON) } }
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

    /// Each key the phone sent, in order.
    private var keysSent: [String] {
        SyncStub.log.compactMap { call in
            let json = (try? JSONSerialization.jsonObject(with: call.body)) as? [String: Any]
            if call.key.hasSuffix("/songs/\(lineupSong)/key") { return "date \(json?["key"] ?? "none")" }
            return call.key.hasSuffix("/prefs") ? "own \(json?["viewKey"] ?? "none")" : nil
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
        corrected = true

        let (next, _, engine) = await device(at: dir)
        engine.catalogSwitch = { _ in true }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent.sorted(), ["date F#m", "own C♯m"])
        XCTAssertEqual(ownChart(next), "C♯m plays E")
        XCTAssertEqual(next.outbox, [])
    }

    /// Without the name the phone cannot tell whether the key is still right, so it keeps the change rather than send it.
    func testAKeyWaitsWhileTheCatalogCannotBeRead() async {
        let (store, _, engine) = await phone()
        store.setLineupKey("A", for: song, on: sunday)
        corrected = true
        catalogStatus = 500
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent, ["own none"], "a key set for the date clears the leader's own, which counts from no name; the date's key stays")
        XCTAssertTrue(store.outbox.contains(.key(sunday, song)))
        catalogStatus = 200
        await engine.syncNow()
        XCTAssertEqual(keysSent.first { $0.hasPrefix("date") }, "date F#m")
        XCTAssertEqual(store.outbox, [])
    }

    /// Each church's catalog is read on its own, and the person's key is one for both: the second church to bring the name leaves it as it is.
    func testAnOwnKeyInTwoChurchesIsCorrectedOnce() async {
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

        store.update(song) { $0.capo = 2 }
        corrected = true
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(ownChart(store), "C♯m plays E")
        await account.open(group: UUID(uuidString: church)!)
        store.update(song) { $0.capo = 3 }
        await engine.syncNow()
        XCTAssertEqual(ownChart(store), "C♯m plays E", "the other church's copy is corrected now")
        XCTAssertEqual(Set(keysSent), ["own C♯m"])
    }
}
