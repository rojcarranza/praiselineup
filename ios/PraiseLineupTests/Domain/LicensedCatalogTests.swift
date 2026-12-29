// the licensed catalog behind its `licensed-catalog` switch (`LicensedCatalogTests`: a church with the switch on
// lists the catalog with its licence credit and nobody can change a catalog song, a band never asks for it, a switch
// that is off lists none, even a song the server still sends as offered, turning the switch off, a licence ending or
// the server no longer offering a song takes it out of Library while a date that plays it keeps it, a new phone of
// the church plays a date whose song's licence has ended or whose song the switch no longer offers, and a pasted
// chart becomes a catalog song only with a licensor and a copyright line)

import XCTest

@testable import PraiseLineup

/// Intent (PLS-310, the owner's choice "Build it now off, shape guessed before terms"): songs the owner licensed are offered to every
/// church as library layer 3, behind the `licensed-catalog` switch, off by default, with credits and the licence's end on each song. A
/// church reads the catalog on a full refresh; a band never does. Nobody in a group can change or delete a catalog song. A song leaves
/// Library when its licence ends or the switch goes off, and a date that already plays it keeps it. Intent (PLS-731, decided from that
/// rule): a date keeps its catalog song on every phone, so a new phone of the church asks for the catalog with the switch off too and
/// plays the songs the server says a date holds, while no list offers them.
@MainActor
final class LicensedCatalogTests: SyncTestCase {
    /// A catalog song no date plays. `song` is the one the date of `sundayJSON()` plays.
    let spare = "6B9E2F10-1C2D-4E3F-8A4B-5C6D7E8F9A01"
    var catalogRoute: String { "GET churches/\(church)/catalog-songs" }

    /// `/changes` with the one date, whose setlist plays `song`, and no church song: here `song` is a song of the catalog.
    var changesPlayingCatalogSong: String {
        #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sundayJSON())],"readyMarks":[],"songs":[]}"#
    }

    /// One catalog song as `GET churches/{id}/catalog-songs` answers it.
    /// `archived` is how the server sends a song a date of the church holds that the church is no longer offered.
    func catalogSong(_ id: String, title: String, until: String? = nil, archived: Bool = false) -> String {
        let end = until.map { #","licensedUntil":"\#($0)""# } ?? ""
        return
            #"{"publisher":"Probe Music Publishing","tempo":72,"timeSignature":"4\/4","id":"\#(id)","artist":"Probe Writers","stageNote":"","starter":false,"countIn":true,"key":"G","copyright":"© 2024 Probe Music","feel":"","version":1,"writers":"A. Writer, B. Writer","chordpro":"{title: \#(title)}\n[G]Holy [D]is the [Em]Lord","title":"\#(title)","archived":\#(archived),"licensor":"PraiseCharts"\#(end)}"#
    }

    func answer(_ songs: String...) { SyncStub.routes[catalogRoute] = { _ in (200, "[\(songs.joined(separator: ","))]") } }

    func signedInChurch(switchOn: Bool) async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(changes: changesPlayingCatalogSong)
        engine.catalogSwitch = { _ in switchOn }
        return (store, engine)
    }

    func catalogIDs(_ store: Store) -> Set<String> { Set(store.openLibrarySongs.filter { $0.owner == .catalog }.map(\.song.id)) }

    func testAChurchWithTheSwitchOnListsTheCatalogWithItsLicenceAndNobodyCanChangeIt() async throws {
        let (store, engine) = await signedInChurch(switchOn: true)
        answer(catalogSong(spare, title: "Probe Anthem", until: "2036-06-15T12:00:00Z"))
        await engine.syncNow()
        let entry = try XCTUnwrap(store.openLibrarySongs.first { $0.song.id == spare }, "Library lists the catalog song")
        XCTAssertEqual(entry.owner, .catalog, "as the catalog's, not the church's")
        XCTAssertNil(entry.groupID)
        XCTAssertEqual(entry.song.credits.dropLast(), ["A. Writer, B. Writer", "© 2024 Probe Music", "Probe Music Publishing"])
        let licence = try XCTUnwrap(entry.song.credits.last)
        XCTAssertTrue(
            licence.hasPrefix("Licensed from PraiseCharts for churches using PraiseLineup until ") && licence.contains("2036"),
            "the credits say who licensed it and until when: \(licence)")
        XCTAssertFalse(entry.song.starter, "it is no Songbook song")
        XCTAssertFalse(store.mayChangeGroupSong(entry.song), "a leader cannot change it for the group")
        XCTAssertFalse(store.canRemove(spare), "nor delete it")
        let light = await requests { await engine.syncLight() }
        XCTAssertFalse(light.contains(catalogRoute), "the half-minute round does not read the catalog")
    }

    func testWhileTheSwitchIsOffNoListOffersTheCatalogEvenASongTheServerStillOffers() async {
        let (store, engine) = await signedInChurch(switchOn: false)
        answer(catalogSong(spare, title: "Probe Anthem"))
        await engine.syncNow()
        XCTAssertTrue(catalogIDs(store).isEmpty)
        XCTAssertNil(store.song(spare), "a song no date plays is not kept")
    }

    func testTurningTheSwitchOffTakesTheCatalogAwayAndTheDateThatPlaysASongKeepsIt() async {
        let (store, engine) = await signedInChurch(switchOn: true)
        answer(catalogSong(song, title: "Probe Anthem"), catalogSong(spare, title: "Probe Hymn"))
        await engine.syncNow()
        XCTAssertEqual(catalogIDs(store), [song, spare])
        engine.catalogSwitch = { _ in false }
        answer(catalogSong(song, title: "Probe Anthem", archived: true))
        await engine.syncNow()
        XCTAssertTrue(catalogIDs(store).isEmpty, "no list offers a catalog song")
        XCTAssertNil(store.song(spare), "a song no date plays is gone")
        XCTAssertEqual(store.song(song)?.title, "Probe Anthem", "the date's setlist keeps playing the song it holds")
    }

    func testANewPhoneOfAChurchPlaysADateWhoseCatalogSongTheSwitchNoLongerOffers() async {
        let (store, engine) = await signedInChurch(switchOn: false)
        answer(catalogSong(song, title: "Probe Anthem", archived: true))
        let keys = await requests { await engine.syncNow() }
        XCTAssertTrue(keys.contains(catalogRoute), "with the switch off the phone still asks")
        XCTAssertEqual(store.song(song)?.title, "Probe Anthem", "the date's song plays on a phone that never held it")
        XCTAssertEqual(store.song(song)?.archived, true)
        XCTAssertTrue(catalogIDs(store).isEmpty, "and no list offers it")
    }

    func testASongTheServerNoLongerOffersLeavesLibraryThoughThisPhoneStillReadsTheSwitchAsOn() async {
        let (store, engine) = await signedInChurch(switchOn: true)
        answer(catalogSong(song, title: "Probe Anthem", archived: true), catalogSong(spare, title: "Probe Hymn", archived: true))
        await engine.syncNow()
        XCTAssertTrue(catalogIDs(store).isEmpty, "Library lists neither")
        XCTAssertEqual(store.song(song)?.title, "Probe Anthem", "the date keeps the song it holds")
        XCTAssertNil(store.song(spare), "a song no date plays is not kept")
    }

    func testASongWhoseLicenceEndedLeavesLibraryAndTheDateThatPlaysItKeepsIt() async {
        let (store, engine) = await signedInChurch(switchOn: true)
        answer(catalogSong(song, title: "Probe Anthem"), catalogSong(spare, title: "Probe Hymn"))
        await engine.syncNow()
        // The server leaves out a song whose licence ended, or sends one a date plays with its end, so a phone that never held it plays it.
        answer(catalogSong(song, title: "Probe Anthem", until: "2026-01-01T12:00:00Z"))
        await engine.syncNow()
        XCTAssertTrue(catalogIDs(store).isEmpty, "Library lists neither")
        XCTAssertNil(store.song(spare))
        XCTAssertEqual(store.song(song)?.archived, true, "the date keeps the song, hidden from every list")
    }

    func testLibraryLeavesOutASongOnceItsLicenceEndsWithNoEditBetween() async throws {
        let (store, engine) = await signedInChurch(switchOn: true)
        let end = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 + 2).rounded(.up))
        answer(catalogSong(spare, title: "Probe Hymn", until: ISO8601DateFormatter().string(from: end)))
        await engine.syncNow()
        XCTAssertTrue(store.library.songs(in: "All").contains { $0.song.id == spare }, "Library lists the song while its licence runs")
        try await Task.sleep(for: .seconds(end.timeIntervalSinceNow + 0.5))
        XCTAssertFalse(store.library.songs(in: "All").contains { $0.song.id == spare }, "once it ends Library leaves it out, though nothing was written")
    }

    func testANewPhoneOfAChurchPlaysADateWhoseCatalogSongsLicenceHasEnded() async {
        let (store, engine) = await signedInChurch(switchOn: true)
        answer(catalogSong(song, title: "Probe Anthem", until: "2026-01-01T12:00:00Z"), catalogSong(spare, title: "Probe Hymn", until: "2026-01-01T12:00:00Z"))
        await engine.syncNow()
        XCTAssertEqual(store.song(song)?.title, "Probe Anthem", "the date's song plays")
        XCTAssertNil(store.song(spare), "an ended song no date plays is not kept")
        XCTAssertTrue(catalogIDs(store).isEmpty)
    }

    func testABandNeverAsksForTheCatalog() async {
        stubChurch(changes: changesPlayingCatalogSong)
        SyncStub.routes["GET churches"] = { _ in (200, #"[{"name":"Probe Band","id":"\#(self.church)","role":"church_admin","country":"NL","kind":"band"}]"#) }
        answer(catalogSong(spare, title: "Probe Anthem"))
        let (store, _, engine) = await device(at: dir)
        engine.catalogSwitch = { _ in true }
        let keys = await requests { await engine.syncNow() }
        XCTAssertEqual(store.state.account?.church?.kind, .band)
        XCTAssertFalse(keys.contains(catalogRoute))
        XCTAssertTrue(catalogIDs(store).isEmpty)
    }

    // MARK: The owner fills the catalog

    func testAPastedChartBecomesACatalogSongThatNeedsALicensorAndACopyrightLine() throws {
        let chart =
            "{title: Probe Anthem}\n{artist: Probe Writers}\n{key: G}\n{tempo: 72}\n{copyright: © 2024 Probe Music}\n{ccli: 1234567}\n\n[G]Holy [D]is the [Em]Lord"
        let body = try XCTUnwrap(CatalogSongBody(chart: chart, licensor: " PraiseCharts ", licenceReference: "INV-2026-01", until: nil))
        XCTAssertEqual(body.title, "Probe Anthem")
        XCTAssertEqual(body.artist, "Probe Writers")
        XCTAssertEqual(body.writers, "Probe Writers", "the churches' copy prints this field, so it names the writer too (PRD section 8, rule 2)")
        XCTAssertEqual(body.key, "G")
        XCTAssertEqual(body.tempo, 72)
        XCTAssertEqual(body.copyright, "© 2024 Probe Music")
        XCTAssertEqual(body.ccliSongNumber, "1234567")
        XCTAssertEqual(body.licensor, "PraiseCharts")
        XCTAssertTrue(body.missing.isEmpty, "it is ready to send")
        XCTAssertEqual(
            try XCTUnwrap(CatalogSongBody(chart: chart, licensor: "", licenceReference: "", until: nil)).missing.count, 1, "without a licensor it waits")
        let noCopyright = chart.replacingOccurrences(of: "{copyright: © 2024 Probe Music}\n", with: "")
        XCTAssertEqual(
            try XCTUnwrap(CatalogSongBody(chart: noCopyright, licensor: "PraiseCharts", licenceReference: "", until: nil)).missing.count, 1,
            "without a copyright line it waits")
        XCTAssertNil(
            CatalogSongBody(chart: "Probe Anthem\nWords without chords", licensor: "PraiseCharts", licenceReference: "", until: nil),
            "a chart without chords is no song")
    }
}
