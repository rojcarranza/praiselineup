// `BroughtBackPageTests` (the song page left open under "was removed": Bring mine back turns it to the song that came back, from the Library
// and from Home, on both layouts and under every id the page can know the song by, and it stays there once the server renames that song; a page
// on another song stays where it is)

import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent: "After Bring mine back on a song a teammate archived, the open song page shows the person's version that came back, not the removed
/// song." The archived song stays on the phone for the dates that played it, so nothing else takes the page off it. The place is read as each
/// layout reads it, over a real store that hears of the archiving from the server.
@MainActor
final class BroughtBackPageTests: SyncTestCase {
    private let created = "BBBBBBBB-0000-4000-8000-000000000001"
    private let otherSong = "CCCCCCCC-0000-4000-8000-000000000001"

    private func changes(_ songs: String...) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songs.joined(separator: ","))]}"#
    }

    /// Where a song that no date plays can be open: nothing on a date's setlist is asked about as removed.
    private enum Page: String, CaseIterable {
        case library, home

        @MainActor func open(_ id: String, in nav: AppNav) {
            switch self {
            case .library: nav.send(.libraryOpened(.song(id), onTop: true))
            case .home: nav.send(.opened(.song(id, from: nil)))
            }
        }

        @MainActor func move(to id: String, in nav: AppNav) { nav.send(self == .library ? .libraryMoved(id) : .moved(id)) }

        /// The song the page shows, by the id it goes by now; nil when no page is open. Home is read as the iPhone's stack and as the iPad's
        /// column, which have to agree.
        @MainActor func shown(in nav: AppNav, _ store: Store) -> String? {
            switch self {
            case .library:
                guard case .song(let opened)? = nav.libraryStack.last else { return nil }
                return store.currentSongID(nav.library.moved ?? opened)
            case .home:
                guard let song = nav.padColumns.song else { return nil }
                XCTAssertEqual(nav.phonePath, [.lineup(.song(song.opened, from: nil))])
                return store.currentSongID(song.shown)
            }
        }
    }

    /// A leader's phone whose song page is open while Edit chart's Save waits on the question a teammate's archiving asks.
    private func askedOnAnOpenPage(_ page: Page, opened: (AppNav, Store) -> Void) async throws -> (Store, SyncEngine, AppNav, SongConflict) {
        let other = songJSON.replacingOccurrences(of: song, with: otherSong).replacingOccurrences(of: "Holy", with: "Evening Hymn")
        let (store, _, engine) = await signedIn(changes: changes(songJSON, other))
        await engine.syncNow()
        let nav = AppNav(facts: NavFacts(store: store, gate: LeaveGate()))
        opened(nav, store)
        var session = ChartEditSession(song: store.song(song)!, marks: [], scope: .all, base: store.state.sync?.songVersions[song])
        session.changeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", mark: nil, offset: 0), to: "A")
        let archived = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
            .replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(archived)) }
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes()) }
        SyncStub.routes["POST churches/\(church)/songs"] = { body in (200, storedSong(from: body, id: self.created)) }
        XCTAssertEqual(store.saveChart(&session), .asked)
        let question = try XCTUnwrap(store.conflicts.first)
        XCTAssertEqual(question.state, .songGone)
        return (store, engine, nav, question)
    }

    func testBringMineBackTurnsTheOpenPageToTheSongThatCameBack() async throws {
        /// The ways a page comes to show the song: opened as it, reached with Next from another, and opened before the first save was answered.
        let ways: [(String, (Page, AppNav, Store) -> Void)] = [
            ("opened", { page, nav, _ in page.open(self.song, in: nav) }),
            (
                "Next",
                { page, nav, _ in
                    page.open(self.otherSong, in: nav)
                    page.move(to: self.song, in: nav)
                }
            ),
            (
                "opened under the phone's own id",
                { page, nav, store in
                    store.mutate { $0.sync?.renamedSongs = ["typed-first-title": self.song] }
                    page.open("typed-first-title", in: nav)
                }
            ),
        ]
        for page in Page.allCases {
            for (way, open) in ways {
                let what = "\(page), \(way)"
                let (store, engine, nav, question) = try await askedOnAnOpenPage(page) { open(page, $0, $1) }
                XCTAssertEqual(page.shown(in: nav, store), song, what)

                nav.answer(question, with: .mine, in: store)

                let shown = try XCTUnwrap(page.shown(in: nav, store), what)
                XCTAssertNotEqual(shown, song, "not the removed song, \(what)")
                XCTAssertEqual(store.song(shown)?.chordPro.contains("[A]Holy"), true, "the chord just saved, \(what)")
                XCTAssertEqual(store.librarySongs.map(\.id).contains(shown), true, "the song the Library lists, \(what)")

                await engine.syncNow()
                XCTAssertEqual(page.shown(in: nav, store), created, "by the server's id once it has the song, \(what)")
                XCTAssertEqual(store.song(created)?.chordPro.contains("[A]Holy"), true, what)
                try FileManager.default.removeItem(at: dir)
            }
        }
    }

    func testBringMineBackLeavesAPageOnAnotherSong() async throws {
        for page in Page.allCases {
            let (store, _, nav, question) = try await askedOnAnOpenPage(page) { nav, _ in page.open(self.otherSong, in: nav) }
            nav.answer(question, with: .mine, in: store)
            XCTAssertEqual(page.shown(in: nav, store), otherSong, "\(page)")
            try FileManager.default.removeItem(at: dir)
        }
    }
}
