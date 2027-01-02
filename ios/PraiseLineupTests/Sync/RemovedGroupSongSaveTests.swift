import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (docs/PRD.md, section 6.6, rule 2): "When a group's song is removed while a leader of several groups edits it, saving it again as a
/// new song never puts the group's words in Mine or another group", in the song editor and in Edit chart, and the same after sign-out for a
/// song the server never had. A song of the person's own, saved the same way, is still theirs (rule R30).
@MainActor
final class RemovedGroupSongSaveTests: SyncTestCase {
    private let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
    private var churchID: UUID { UUID(uuidString: church)! }
    private let onWords = ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", offset: 0)

    private enum Person: CaseIterable { case leadsBoth, leadsTheChurchOnly, inTheChurchOnly }
    private enum Which: CaseIterable { case sent, neverSent, own }
    /// What happened to the person's groups by the time they pick Save as a new song.
    private enum Change: CaseIterable { case nothing, demoted, leftTheChurch, openedTheBand, leftTheBand, signedOut, signInEnded }
    private enum Page: CaseIterable { case songEditor, editChart }

    /// A phone with the church open, and the band beside it for a person in both.
    private func phone(_ person: Person) async -> (Store, AccountModel) {
        let (store, account, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        guard person != .inTheChurchOnly else { return (store, account) }
        let wanderers = GroupDTO(
            id: band, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: person == .leadsBoth ? .leader : .member, kind: .band)
        let parked = ParkedGroup(church: wanderers, sync: SyncState(churchID: band), owner: UUID(uuidString: me))
        store.mutate { $0.parked[wanderers.id.uuidString] = parked }
        XCTAssertEqual(store.groups.count, 2)
        return (store, account)
    }

    private func typed() -> Song {
        Song(id: "typed-evening", title: "Evening", artist: "Trad", key: "D", time: "4/4", bpm: 72, credits: ["Public domain"], chordPro: "[D]Evening words")
    }

    /// The library each song with these words is in, over everything the phone holds, a hidden group's rows included.
    private func libraries(of words: String, _ store: Store) -> [String] {
        let holds = { (songs: [Song]) in songs.contains { $0.archived != true && $0.chordPro.contains(words) } }
        let state = store.state
        return (holds(state.ownSongs) ? ["Mine"] : []) + (holds(state.looseRows.songs) ? ["no group"] : [])
            + state.groups.values.filter { holds($0.rows.songs) }.map(\.church.name).sorted()
    }

    private func make(_ change: Change, _ store: Store, _ account: AccountModel) async {
        switch change {
        case .nothing: break
        case .demoted: store.mutate { $0.account?.church?.role = .member }
        case .leftTheChurch:
            SyncStub.routes["POST churches/\(church)/leave"] = { _ in (204, "") }
            let left = await account.leaveChurch(churchID)
            XCTAssertTrue(left)
        case .openedTheBand: store.open(group: band)
        case .leftTheBand: store.removeGroup(band)
        case .signedOut: await account.signOut(.keepSongs)
        case .signInEnded: account.signOut()
        }
    }

    /// Every person, song, change and page, with Add to left on each library by a plus tap in between: 3 x 3 x 7 x 2 x 3, less what cannot be.
    func testARemovedSongSavedAsNewGoesToItsOwnLibraryOrNowhere() async throws {
        var tried = 0
        var wrong: [String] = []
        for person in Person.allCases {
            for which in Which.allCases {
                for change in Change.allCases where person != .inTheChurchOnly || (change != .openedTheBand && change != .leftTheBand) {
                    for page in Page.allCases {
                        for picked in [AddTarget.mine, .group(churchID), .group(band)] {
                            let way = "\(page), \(which), \(person), \(change), Add to on \(picked)"
                            let (store, account) = await phone(person)
                            defer { try? FileManager.default.removeItem(at: dir) }
                            if which != .sent { XCTAssertTrue(store.add(typed(), to: which == .own ? .mine : .group(churchID)), way) }
                            let id = which == .sent ? song : "typed-evening"
                            let opened = try XCTUnwrap(store.song(id), way)
                            let words = which == .sent ? "Holy" : "Evening words"
                            XCTAssertEqual(libraries(of: words, store), [which == .own ? "Mine" : "Probe Church"], way)

                            let save = open(page, on: opened, store)
                            // A teammate removed the song the server has; the others go by a delete beside the open page, as on an iPad.
                            if which == .sent { store.mutate { $0.customSongs.removeAll { $0.id == id } } } else { store.removeSong(id) }
                            await make(change, store, account)
                            store.addTarget = picked
                            let saved = save(change == .signInEnded)

                            // Edit chart asks whose chart to keep about a song the server had, so it never saves that one as new.
                            let church = ![.demoted, .leftTheChurch, .signedOut].contains(change) && !(page == .editChart && which == .sent)
                            let home = which == .own ? ["Mine"] : church ? ["Probe Church"] : []
                            let found = libraries(of: words, store)
                            if found != home { wrong.append("\(way): in \(found), not \(home)") }
                            if saved != !home.isEmpty { wrong.append("\(way): said \(saved ? "saved" : "not saved")") }
                            tried += 1
                        }
                    }
                }
            }
        }
        XCTAssertEqual(tried, 342)
        XCTAssertEqual(wrong.count, 0, "\(wrong.count) of \(tried) went wrong:\n" + wrong.joined(separator: "\n"))
    }

    /// A drawing from an older app says nothing of its chart. It was on the chart the page opened with, so it stays by its word on the new song.
    func testADrawingFromAnOlderAppStaysByItsWordOnTheSongSavedAgain() async throws {
        let (store, _) = await phone(.inTheChurchOnly)
        XCTAssertTrue(store.add(typed(), to: .group(churchID)))
        let opened = try XCTUnwrap(store.song("typed-evening"))
        let underWords = InkWord(index: 1, x: 0, y: 0, letters: 1)
        let drawing = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data([1]), word: underWords)
        store.mutate { $0.ink[opened.id] = [InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [drawing])] }
        let page = SongPageModel()
        var session = ChartEditSession(song: opened, marks: [], scope: .all, base: store.songVersion(opened.id))
        XCTAssertTrue(session.addChord("G", at: ChartWordTarget(anchor: drawing.anchor, offset: 8, text: "words")))
        page.beginEdit(session, in: churchID)
        store.removeSong(opened.id)
        XCTAssertTrue(page.saveAsNew(in: store))
        let new = try XCTUnwrap(store.state.customSongs.first { $0.chordPro.contains("[G]words") && $0.archived != true })
        XCTAssertEqual(store.inkLayers(new.id).flatMap(\.groups).map(\.anchor.segment), [1])
    }

    /// Opens a page on the song with one chord changed; the answer is its Save as a new song, true when the page says it saved. Once the server
    /// ended the sign-in the song editor is gone, so its Save is the one of the question asked about what it held.
    private func open(_ page: Page, on opened: Song, _ store: Store) -> (_ signInEnded: Bool) -> Bool {
        switch page {
        case .songEditor:
            let opening = store.editorOpening(opened)
            var draft = SongEditorDraft(song: opened)
            draft.text = draft.text.replacingOccurrences(of: "[D]", with: "[Bm]")
            draft.textChanged()
            return { signInEnded in
                guard !signInEnded else {
                    let saves = store.savesAsNew(opening)
                    store.saveHeld(draft, openedOn: opening)
                    return saves
                }
                return store.saveAgain(draft, as: store.newSongID(ccli: draft.ccli, title: draft.title), openedOn: opening) != nil
            }
        case .editChart:
            let model = SongPageModel()
            var session = ChartEditSession(song: opened, marks: [], scope: .all, base: store.songVersion(opened.id))
            session.changeChord(onWords, to: "Bm")
            model.beginEdit(session, in: store.account?.church?.id)
            return { _ in model.saveAsNew(in: store) }
        }
    }
}
