import ChordKit
import Foundation
import XCTest
import os

@testable import Domain
@testable import PraiseLineup

extension SyncLiveTests {
    /// Intent (issue #1644, PRD 6.1 D): no chord moves on a planned date, or in a person's own key, when the owner corrects the name of a licensed catalog
    /// song's key, also when a phone's key was on its way at that moment. That rests on the real server moving the key by the `songVersion`
    /// the phone names, in each of the three requests that send one. Two phones of one leader, who is also the owner.
    /// (`CorrectedCatalogKeyTests` owns which version each request names, and proofs/cases/setlist.sh R6 every order of the phones.)
    func testACatalogKeyOnItsWayThroughACorrectionKeepsItsChordsOnTheServer() async throws {
        try await requireLocalServer()
        let ownerID = ProcessInfo.processInfo.environment["PL_OWNER_ID"] ?? ""
        try XCTSkipIf(ownerID.isEmpty, "PL_OWNER_ID is not set; run this through ios/Tools/with_local_server.sh with TEST_RUNNER_PL_OWNER_ID")
        let run = UUID().uuidString.prefix(8)
        let anna = person("anna")
        let ben = person("ben", session: CrossedSave.session)
        for phone in [anna, ben] { phone.engine.catalogSwitch = { _ in true } }
        await anna.account.signInForTest(id: ownerID, name: "Olive Owner")
        let created = await anna.account.createGroup(name: "Crossed key check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, anna.account.failure ?? "")
        addTeardownBlock { _ = await anna.account.deleteAccount() }
        let church = try XCTUnwrap(anna.store.state.account?.church?.id.uuidString)
        let api = anna.account.api
        let flag = "admin/flags/\(SongLicence.switchKey)"
        let _: AdminSwitchDTO = try await api.value(.put, flag, body: SwitchBody(enabled: false, minAppVersion: nil))
        addTeardownBlock { try await api.run(.delete, flag) }
        let _: AdminSwitchDTO = try await api.value(.put, "\(flag)/churches/\(church)", body: GroupSwitchBody(enabled: true))

        let chart = "{title: River of Mercy \(run)}\n{key: G}\n{copyright: © 2025 Example Music Publishing}\n\n[G]Mercy like a [D]river [Em]running [C]deep"
        var saved = try XCTUnwrap(
            CatalogSongBody(chart: chart, licensor: "Example Music Publishing", licenceReference: "EMP-2025-114", until: nil))
        let added: AdminCatalogSongDTO = try await api.value(.post, "admin/catalog/songs", body: saved)
        let song = added.id.uuidString
        addTeardownBlock { try await api.run(.delete, "admin/catalog/songs/\(song)") }
        func correct(to name: String) async {
            saved.key = name
            do {
                let answer: AdminCatalogSongDTO = try await api.value(.put, "admin/catalog/songs/\(song)", body: saved)
                XCTAssertEqual(answer.key, name)
            } catch { XCTFail("The owner could not correct the name to \(name): \(error)") }
        }

        await anna.engine.syncNow()
        anna.store.saveLineup(Lineup(entries: [LineupEntry(songID: song, key: "D")]), for: anna.store.nextDate.id, publish: true)
        await anna.engine.syncNow()
        XCTAssertEqual(anna.store.outbox, [], anna.store.lastRefusal ?? "")
        let date = anna.store.nextDate.id
        // The server deletes no song that a date holds, and teardown runs last to first.
        addTeardownBlock { try await api.run(.delete, "churches/\(church)/sundays/\(date)") }
        await ben.account.signInForTest(id: ownerID, name: "Olive Owner")
        await ben.engine.syncNow()

        /// The date's key and this person's own on the server, once both phones have read it, and what each phone then plays on the date. The key
        /// names are written with ♯, which the server takes and answers in either spelling.
        func assertPlays(_ chords: [String], date key: String, own: String?, _ order: String) async throws {
            for phone in [ben, anna, ben] { await phone.engine.syncNow() }
            let kept: DateDTO = try await api.value(.get, "churches/\(church)/sundays/\(date)")
            XCTAssertEqual(kept.songs.map { KeyNames.normalized($0.key) }, [key], "\(order): the date's key on the server")
            let prefs: PrefDTO = try await api.value(.get, "churches/\(church)/songs/\(song)/prefs")
            XCTAssertEqual(prefs.viewKey.map(KeyNames.normalized), own, "\(order): the person's own key on the server")
            for (who, store) in [("anna", anna.store), ("ben", ben.store)] {
                XCTAssertEqual(store.lineup.first.map(chordsPlayed), chords, "\(order): what \(who)'s phone plays")
                XCTAssertEqual(store.prefs(song).key.map(KeyNames.normalized), own, "\(order): the own key on \(who)'s phone")
                XCTAssertNil(store.lastRefusal)
            }
        }

        // Another leader's phone reads the crossed key and sends its copy of the setlist after the first phone's round.
        ben.store.setLineupKey("A", for: song, on: date)
        CrossedSave.next(
            to: "/key", before: { await correct(to: "Em") },
            after: {
                await anna.engine.syncNow()
                var lineup = anna.store.lineup(for: date)
                lineup.entries[0].note = "Softly"
                anna.store.saveLineup(lineup, for: date, publish: true)
            })
        try await assertPlays(["A", "E", "F#m", "D"], date: "F♯m", own: nil, "a setlist sent later")

        // The owner corrects the name again before the phone hears that its save was taken, for each request that sends a key.
        ben.store.setLineupKey("Bm", for: song, on: date)
        CrossedSave.next(to: "/key", before: { await correct(to: "D") }, after: { await correct(to: "G") })
        try await assertPlays(["D", "A", "Bm", "G"], date: "D", own: nil, "a date's key, corrected twice")

        var lineup = ben.store.lineup(for: date)
        lineup.entries[0].note = "Loudly"
        ben.store.saveLineup(lineup, for: date, publish: true)
        CrossedSave.next(to: "/songs", before: { await correct(to: "Em") }, after: { await correct(to: "D") })
        try await assertPlays(["D", "A", "Bm", "G"], date: "A", own: nil, "a setlist, corrected twice")

        ben.store.update(song) { $0.key = "E" }
        CrossedSave.next(to: "/prefs", before: { await correct(to: "G") }, after: { await correct(to: "Em") })
        try await assertPlays(["D", "A", "Bm", "G"], date: "Bm", own: "F♯m", "a person's own key, corrected twice")
        XCTAssertFalse(CrossedSave.isWaiting, "each crossed save went out")
    }

    /// The chords of a song as its date plays it.
    private func chordsPlayed(_ song: Song) -> [String] { song.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord) }
}

/// One phone's way to the server on which something else happens around its next save: `before` the save gets there, and `after` the server
/// took it, before the phone hears so. Every other request goes out as it is.
private final class CrossedSave: URLProtocol {
    private struct Crossing: Sendable {
        var path: String
        var before: @MainActor () async -> Void
        var after: @MainActor () async -> Void
    }
    // Set by the test on the main actor and read by a loading thread.
    private static let crossing = OSAllocatedUnfairLock<Crossing?>(initialState: nil)

    static var session: URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CrossedSave.self]
        return URLSession(configuration: config)
    }
    static var isWaiting: Bool { crossing.withLock { $0 != nil } }
    /// `path` is how the save's path ends.
    static func next(to path: String, before: @escaping @MainActor () async -> Void, after: @escaping @MainActor () async -> Void) {
        crossing.withLock { $0 = Crossing(path: path, before: before, after: after) }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        crossing.withLock { crossing in request.httpMethod == "PUT" && crossing.map { request.url?.path.hasSuffix($0.path) == true } == true }
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let crossing = Self.crossing.withLock { waiting in
            defer { waiting = nil }
            return waiting
        }
        // URLProtocol is not Sendable; from here on only this task uses it.
        nonisolated(unsafe) let link = self
        Task {
            await crossing?.before()
            do {
                let (data, response) = try await URLSession.shared.data(for: link.request)
                await crossing?.after()
                link.client?.urlProtocol(link, didReceive: response, cacheStoragePolicy: .notAllowed)
                link.client?.urlProtocol(link, didLoad: data)
                link.client?.urlProtocolDidFinishLoading(link)
            } catch { link.client?.urlProtocol(link, didFailWithError: error) }
        }
    }
    override func stopLoading() {}
}
