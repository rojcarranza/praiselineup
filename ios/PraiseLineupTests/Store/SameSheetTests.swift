// two songs of one sheet on one phone, which would share an id until the server gives each its own: imported, shared or typed for two
// libraries, with either group open or the sign-in ended, and one brought by the person's other device; an edit saved after another group
// opened; and which library's songs make a sheet read In library, in the import review and the share panel (`SameSheetTests`)

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1573; docs/ARCHITECTURE.md rule R2, "The last words a leader saved stay on their phone"): saving a song for one library
/// never replaces a song another library holds from the same sheet, never lands in another library than the one picked, and never keeps the
/// other song from being sent. Anna leads Probe Church and Hope Church; their server is replaced by canned answers in the live server's shape.
@MainActor
final class SameSheetTests: SyncTestCase {
    private let hope = GroupDTO(
        id: UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!, name: "Hope Church", country: "NL", ccliLicenceNumber: nil, role: .leader, kind: .church)
    private var probe: UUID { UUID(uuidString: church)! }
    /// The charts each group's server took, by the group's id.
    private var sent: [UUID: [String]] = [:]
    /// The same songs as the server stores them, which every read of the group brings back.
    private var held: [UUID: [String]] = [:]
    private let first = "[D]Evening [G]comes", second = "[E]Evening [A]comes"

    /// A leader's phone with both groups on it, Probe Church open and nothing waiting to be sent.
    private func leader(at folder: String) async -> (Store, AccountModel, SyncEngine) {
        sent = [:]
        held = [:]
        stubChurch(role: "leader")
        SyncStub.routes["GET churches"] = { [church, hope] _ in
            (
                200,
                #"[{"name":"Probe Church","id":"\#(church)","role":"leader","country":"NL"},{"name":"Hope Church","id":"\#(hope.id)","role":"leader","country":"NL"}]"#
            )
        }
        for part in ["members", "teams"] { SyncStub.routes["GET churches/\(hope.id)/\(part)"] = SyncStub.routes["GET churches/\(church)/\(part)"] }
        for group in [probe, hope.id] {
            SyncStub.routes["GET churches/\(group)/changes"] = { [unowned self] _ in
                let songs = held[group, default: []].joined(separator: ",")
                return (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songs)]}"#)
            }
            SyncStub.routes["POST churches/\(group)/songs"] = { [unowned self] body in
                let row = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
                sent[group, default: []].append(row["chordpro"] as! String)
                let stored = storedSong(from: body, id: UUID().uuidString)
                held[group, default: []].append(stored)
                return (200, stored)
            }
        }
        let (store, account, engine) = await device(at: dir.appendingPathComponent(folder))
        store.mutate { $0.parked[hope.id.uuidString] = ParkedGroup(church: hope, owner: UUID(uuidString: me)) }
        XCTAssertEqual(Set(store.groups.map(\.id)), [probe, hope.id])
        return (store, account, engine)
    }

    private func sheet(_ id: String, _ chart: String) -> Song {
        Song(id: id, title: "Evening Song", artist: "Anna", key: "D", time: "4/4", bpm: 80, chordPro: chart)
    }

    /// The words of the charts a library holds on the phone, below the credits the app writes into a chart; nil is the person's own songs.
    private func charts(_ store: Store, in group: UUID?) -> [String] {
        let songs = group.map { store.state.groups[$0.uuidString]?.rows.songs ?? [] } ?? store.state.ownSongs
        return songs.compactMap { $0.chordPro.split(separator: "\n").last.map(String.init) }
    }

    private func sendAll(_ store: Store, _ engine: SyncEngine) async {
        for group in [probe, hope.id] {
            store.open(group: group)
            await engine.syncNow()
        }
    }

    /// The fault: while the import for Hope Church was being read, Probe Church opened again, and Save wrote over its song of the same sheet.
    func testASheetImportedForASecondLibraryLeavesTheFirstOnesUnsentSong() async throws {
        for id in ["cho-eveningsong", "ccli-22025"] {
            for target in [AddTarget.group(hope.id), .mine] {
                for open in [probe, hope.id] {
                    let order = "\(id) for \(target), saved with \(open == probe ? "Probe" : "Hope") Church open"
                    let (store, _, engine) = await leader(at: order)
                    XCTAssertTrue(store.add(sheet(id, first), to: .group(probe)))
                    store.open(group: open)
                    XCTAssertTrue(store.add(sheet(id, second), to: target))
                    let other = target == .mine ? nil : hope.id
                    XCTAssertEqual(charts(store, in: probe), [first], order)
                    XCTAssertEqual(charts(store, in: other), [second], order)
                    await sendAll(store, engine)
                    XCTAssertEqual(sent, other.map { [probe: [first], $0: [second]] } ?? [probe: [first]], order)
                    XCTAssertEqual(charts(store, in: other), [second], order)
                }
            }
        }
    }

    /// The review's marks stand from when the read ended, so its Save can bring a sheet whose song reached the library since: both songs stay.
    func testASheetImportedAgainForAClosedGroupKeepsBothSongs() async throws {
        let (store, _, engine) = await leader(at: "again")
        XCTAssertTrue(store.add(sheet("cho-eveningsong", first), to: .group(probe)))
        store.open(group: hope.id)
        XCTAssertTrue(store.add(sheet("cho-eveningsong", second), to: .group(probe)))
        XCTAssertEqual(charts(store, in: probe), [first, second])
        await sendAll(store, engine)
        XCTAssertEqual(sent, [probe: [first, second]])
    }

    func testAPageSharedToMineLeavesAClosedGroupsUnsentSong() async throws {
        let (store, _, engine) = await leader(at: "share")
        XCTAssertTrue(store.add(sheet("cho-eveningsong", first), to: .group(probe)))
        store.open(group: hope.id)
        let folder = dir.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try ShareHandOff.write(
            SharedSongFile(song: sheet("cho-eveningsong", second), target: .mine, savedAt: Date(timeIntervalSince1970: 1)), in: folder)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1)
        await sendAll(store, engine)
        XCTAssertEqual(sent, [probe: [first]])
        XCTAssertEqual(charts(store, in: nil), [second])
    }

    /// While the server has ended the sign-in the groups are hidden, not gone: the id of a song in one is still taken.
    func testASongTypedWhileTheSignInIsEndedLeavesTheHiddenGroupsUnsentSong() async throws {
        let (store, account, engine) = await leader(at: "ended")
        store.addTarget = .group(probe)
        store.saveEdited(sheet(store.newSongID(ccli: nil, title: "Evening Song"), first))
        account.signOut()
        XCTAssertEqual(store.state.session, .ended(user: UUID(uuidString: me)!))
        store.addTarget = .mine
        store.saveEdited(sheet(store.newSongID(ccli: nil, title: "Evening Song"), second))
        await account.signInForTest(id: "anna", name: "Anna Probe")
        await sendAll(store, engine)
        XCTAssertEqual(sent, [probe: [first]])
        XCTAssertEqual(charts(store, in: nil), [second])
    }

    /// Edit chart and the song editor can stay open while a push opens another group. The save was taken for a new song and went to the group,
    /// or to Mine, that the plus had last picked.
    func testAnEditSavedAfterAnotherGroupOpenedStaysInItsGroup() async throws {
        for picked in [AddTarget.mine, .group(hope.id)] {
            let (store, _, engine) = await leader(at: "late \(picked)")
            XCTAssertTrue(store.add(sheet("cho-eveningsong", first), to: .group(probe)))
            await sendAll(store, engine)
            store.open(group: probe)
            var song = try XCTUnwrap(store.state.customSongs.first)
            let opening = store.editorOpening(song)
            store.addTarget = picked
            store.open(group: hope.id)
            song.chordPro = second
            store.saveFromEditor(song, openedOn: opening)
            XCTAssertEqual(charts(store, in: probe), [second], "\(picked)")
            XCTAssertEqual(charts(store, in: hope.id) + charts(store, in: nil), [], "\(picked)")
            XCTAssertEqual(store.state.groups[church]?.rows.sync?.outbox.contains(.song(song.id)), true, "\(picked): it waits in its own group")
            XCTAssertEqual(store.churchName, "Hope Church", "\(picked): the open group stays open")
        }
    }

    /// Edit chart can still be open on a song of the person's own that they deleted on their other device, and its id is then free for a group's
    /// song of the same sheet. Saving it again was taken for an edit of the group's song.
    func testADeletedOwnSongSavedAgainLeavesAClosedGroupsSongOfItsID() async throws {
        let (store, _, engine) = await leader(at: "again own")
        XCTAssertTrue(store.add(sheet("cho-eveningsong", second), to: .mine))
        let mine = try XCTUnwrap(store.state.ownSongs.first)
        store.removeSong(mine.id)
        XCTAssertTrue(store.add(sheet("cho-eveningsong", first), to: .group(probe)))
        store.open(group: hope.id)
        store.addTarget = .mine
        XCTAssertTrue(store.add(mine))
        XCTAssertEqual(charts(store, in: probe), [first])
        XCTAssertEqual(charts(store, in: nil), [second])
        await sendAll(store, engine)
        XCTAssertEqual(sent, [probe: [first]])
    }

    /// The person's other device imported the same sheet for Mine. Beside it, the group's song was taken for the person's own and never sent.
    func testAnOwnSongFromAnotherDeviceWaitsUntilTheGroupsSongOfItsIDIsSent() async throws {
        let (store, _, engine) = await leader(at: "device")
        XCTAssertTrue(store.add(sheet("cho-eveningsong", first), to: .group(probe)))
        store.open(group: hope.id)
        let body = String(decoding: try JSONEncoder().encode(sheet("cho-eveningsong", second)), as: UTF8.self)
        let remote = [OwnSongDTO(id: "cho-eveningsong", body: body, updatedAt: Date(timeIntervalSince1970: 1_800_000_000), deleted: false)]
        store.mergeOwnSongs(remote)
        await sendAll(store, engine)
        XCTAssertEqual(sent, [probe: [first]])
        store.mergeOwnSongs(remote)
        XCTAssertEqual(charts(store, in: nil), [second], "the next round brings it")
    }

    // MARK: Which library holds a sheet

    /// Where one song sits on Anna's phone: a library she can pick under Add to, or one nobody adds to.
    private enum Holder: CaseIterable { case mine, probe, hope, songbook, catalog }

    private struct Pick {
        let holder: Holder
        let group: UUID?
        var add: AddTarget { group.map { .group($0) } ?? .mine }
        var share: ShareTarget { group.map { .group($0) } ?? .mine }
    }
    private var picks: [Pick] { [Pick(holder: .mine, group: nil), Pick(holder: .probe, group: probe), Pick(holder: .hope, group: hope.id)] }

    /// The song as the server keeps it, with its CCLI number, or as a sheet left it that the server has not taken yet.
    private func heldSong(numbered: Bool, archived: Bool = false) -> Song {
        var song = sheet(numbered ? "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03" : "cho-eveningsong", first)
        if numbered { song.chordPro = "{ccli: 22025}\n" + song.chordPro }
        if archived { song.archived = true }
        return song
    }

    private func incoming(numbered: Bool) -> Song {
        var song = sheet(numbered ? "ccli-22025" : "cho-eveningsong", second)
        if numbered { song.chordPro = "{ccli: 22025}\n" + song.chordPro }
        return song
    }

    private func put(_ held: Song, in holder: Holder, of store: Store) {
        store.mutate { state in
            var song = held
            switch holder {
            case .mine:
                song.own = true
                state.ownSongs.append(song)
            case .probe: state.groups[church]?.rows.songs.append(song)
            case .hope: state.groups[hope.id.uuidString]?.rows.songs.append(song)
            case .songbook:
                song.starter = true
                state.showStarterSongs = true
                for id in [probe, hope.id] {
                    var sync = state.groups[id.uuidString]?.rows.sync ?? SyncState(churchID: id)
                    sync.starters.append(song)
                    state.groups[id.uuidString]?.rows.sync = sync
                }
            case .catalog:
                song.licence = SongLicence(licensor: "PraiseCharts")
                for id in [probe, hope.id] {
                    var sync = state.groups[id.uuidString]?.rows.sync ?? SyncState(churchID: id)
                    sync.catalog.append(song)
                    state.groups[id.uuidString]?.rows.sync = sync
                }
            }
        }
    }

    /// Whether the import review marks the sheet In library, the run started as Library starts it, with the library picked under Add to.
    private func reviewMarks(_ sheet: Song, for target: AddTarget, in store: Store, during read: @escaping @MainActor () -> Void = {}) async -> Bool {
        let host = ImportRunHost()
        let review = await withCheckedContinuation { shown in
            host.show = { review, _ in shown.resume(returning: review) }
            host.start(ImportProgress(total: 1), target: target, existing: store.songs(in:)) { _, _ in
                await read()
                return [ImportCandidate(url: URL(fileURLWithPath: "/evening.cho"), kind: .chordPro, song: sheet)]
            }
        }
        return review.songs[0].alreadyInLibrary
    }

    /// What the import review, the share panel and the app's pickup of a page saved there each say of a sheet, for one library picked.
    private struct Answers: Equatable {
        var reviewMarks: Bool, panelMarks: Bool, pickupAdds: Bool
        static let held = Answers(reviewMarks: true, panelMarks: true, pickupAdds: false)
        static let new = Answers(reviewMarks: false, panelMarks: false, pickupAdds: true)
    }

    private func answers(_ sheet: Song, for pick: Pick, in store: Store) async throws -> Answers {
        let marked = await reviewMarks(sheet, for: pick.add, in: store)
        let panel = SharedSongsSnapshot.make(from: store).libraries(holding: sheet).contains(pick.share)
        let folder = dir.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try ShareHandOff.write(SharedSongFile(song: sheet, target: pick.share, savedAt: Date(timeIntervalSince1970: 1)), in: folder)
        return Answers(reviewMarks: marked, panelMarks: panel, pickupAdds: store.pickUpSharedSongs(in: folder) == 1)
    }

    /// Intent (issue #1580; docs/PRD.md 6.1, "marks songs already in the library they are saved to"): only the library picked under Add to decides
    /// whether a sheet is In library. The faults: with Probe Church open, a sheet only it held could not be saved for Hope Church or Mine, one
    /// Hope Church held read as new for Hope Church, so Save added it twice, and a page from the share panel was dropped with no word.
    /// Every library that can hold the song, by every library that can be picked, with either group open, matched by id and by CCLI number.
    func testASheetIsHeldOnlyByTheLibraryPicked() async throws {
        let (store, _, _) = await leader(at: "held")
        let empty = store.state
        for holder in Holder.allCases {
            for numbered in [false, true] {
                for open in [probe, hope.id] {
                    for pick in picks {
                        store.mutate { $0 = empty }
                        put(heldSong(numbered: numbered), in: holder, of: store)
                        store.open(group: open)
                        let order =
                            "held by \(holder), found by \(numbered ? "number" : "id"), \(open == probe ? "Probe" : "Hope") Church open, for \(pick.holder)"
                        let isHeld = holder == pick.holder
                        let got = try await answers(incoming(numbered: numbered), for: pick, in: store)
                        XCTAssertEqual(got, isHeld ? .held : .new, order)
                        XCTAssertEqual(charts(store, in: pick.group), [isHeld ? first : second], order)
                    }
                }
            }
        }
    }

    /// Intent (docs/TECH-SPEC.md, "Delete or archive a song": an archived song leaves the library): the sheet of a song a library archived is new
    /// there, and the archived song keeps its chart for the dates and setlists that play it.
    func testAnArchivedSongLeavesItsSheetNew() async throws {
        let (store, _, _) = await leader(at: "archived")
        let empty = store.state
        for pick in picks {
            for numbered in [false, true] {
                store.mutate { $0 = empty }
                put(heldSong(numbered: numbered, archived: true), in: pick.holder, of: store)
                let got = try await answers(incoming(numbered: numbered), for: pick, in: store)
                XCTAssertEqual(got, .new, "\(pick.holder)")
                XCTAssertEqual(charts(store, in: pick.group), [first, second], "\(pick.holder)")
            }
        }
    }

    /// Intent (docs/ARCHITECTURE.md rule R30): a song picked for a group the person has left is saved as their own, so their own songs decide.
    func testASheetForAGroupLeftDuringTheReadIsCheckedAgainstTheirOwnSongs() async throws {
        for holder in [Holder.mine, .hope] {
            let (store, _, _) = await leader(at: "left \(holder)")
            put(heldSong(numbered: false), in: holder, of: store)
            let marked = await reviewMarks(incoming(numbered: false), for: .group(hope.id), in: store) { store.removeGroup(self.hope.id) }
            XCTAssertEqual(marked, holder == .mine, "held by \(holder)")
        }
    }
}
