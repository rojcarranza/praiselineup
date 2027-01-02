import ChordKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// A person's chord marks and the chords they added for themselves after a leader changes the team's chart: on each of the person's phones, in
/// every order of marking, adding, changing and syncing, and on a song that is not in the open group's library. Which chord or word each is on
/// after any change is `ChordsOnAChangedChartTests` in the Domain package.
///
/// Intent: "A person's chord marks are no longer dropped when their section moves or a section above is taken away, and chords they added for
/// themselves are no longer dropped when a line above is added or removed, their section moves, or a word in their line is rewritten."
@MainActor
final class ChordsFollowTheChartTests: SyncTestCase {
    private nonisolated static let bridge = "{start_of_bridge: Bridge}\n[Em]Swift to its [C]close\n{end_of_bridge}\n"
    private nonisolated static let chorus = "{start_of_chorus: Chorus}\n[Am]Help of the [D]helpless\n[D]Lord deepens [G]comforts\n{end_of_chorus}"
    private static let chart = """
        {title: Abide}
        {key: G}
        \(bridge){start_of_verse: Verse}
        [G]Abide with [D]me fast [Em]falls
        the [C]eventide [G]darkness
        {end_of_verse}
        \(chorus)
        """

    private enum Change: String, CaseIterable {
        case sectionMoved, sectionAboveTakenAway, lineAbovePutIn, lineAboveTakenOut, wordsRewritten

        /// The chart after it.
        func callAsFunction(_ chart: String) -> String {
            func replacing(_ old: String, _ new: String) -> String { chart.replacingOccurrences(of: old, with: new) }
            switch self {
            case .sectionMoved:
                return replacing(ChordsFollowTheChartTests.chorus, "").replacingOccurrences(
                    of: "{start_of_bridge: Bridge}", with: ChordsFollowTheChartTests.chorus + "\n{start_of_bridge: Bridge}")
            case .sectionAboveTakenAway: return replacing(ChordsFollowTheChartTests.bridge, "")
            case .lineAbovePutIn: return replacing("{start_of_chorus: Chorus}", "{start_of_chorus: Chorus}\n[C]Change and [G]decay")
            case .lineAboveTakenOut: return replacing("[Am]Help of the [D]helpless\n", "")
            case .wordsRewritten: return replacing("deepens", "gathers").replacingOccurrences(of: "comforts", with: "consoles")
            }
        }

        /// What a word of the first chart reads after it.
        func word(_ word: String) -> String { self == .wordsRewritten ? ["deepens": "gathers", "comforts": "consoles"][word] ?? word : word }
    }

    private var server: OneSongServer!

    override func setUp() async throws {
        try await super.setUp()
        server = OneSongServer(self)
        server.start(chart: Self.chart)
    }

    // MARK: The phones

    private struct Phone {
        let name: String, person: String
        let store: Store
        let engine: SyncEngine
    }

    private func phone(_ name: String, of person: String) async -> Phone {
        server.reader = person
        let (store, _, engine) = await device(at: dir.appendingPathComponent("\(name)-\(UUID().uuidString)"))
        await engine.syncNow()
        return Phone(name: name, person: person, store: store, engine: engine)
    }

    private func sync(_ phone: Phone) async {
        server.reader = phone.person
        await phone.engine.syncNow()
        XCTAssertNil(phone.store.lastRefusal)
    }

    /// Two rounds on each phone, so what the last one sent reaches the first.
    private func settle(_ phones: [Phone]) async {
        for phone in phones + phones { await sync(phone) }
    }

    /// The place of a word of the song on the chart a store shows.
    private func place(of word: String, in store: Store, _ id: String) -> (section: Int, line: Int, piece: ChartLinePiece)? {
        for (s, section) in store.song(id)!.chart.sections.enumerated() {
            for (l, line) in section.lines.enumerated() {
                for piece in line.pieces(showingChords: true) where piece.text.trimmingCharacters(in: .whitespaces) == word { return (s, l, piece) }
            }
        }
        return nil
    }

    /// The person plays another chord where the team's stands over `word`. The chord they play says which word.
    private func mark(_ word: String, as chord: String, in store: Store, _ id: String? = nil) throws {
        let id = id ?? song
        let at = try XCTUnwrap(place(of: word, in: store, id), "no \(word) to mark")
        let anchor = InkAnchor(section: at.section, line: at.line, segment: at.piece.segment)
        let segment = try XCTUnwrap(ChordMarks.segment(at: anchor, in: store.song(id)!.chart.sections))
        store.setMarks(store.marks(id) + [ChordMark(anchor: anchor, chord: segment.chord!, word: ChordMarks.word(of: segment), kind: .play(chord))], for: id)
    }

    private func add(_ chord: String, over word: String, in store: Store, _ id: String? = nil) throws {
        let id = id ?? song
        let at = try XCTUnwrap(place(of: word, in: store, id), "no \(word) to add a chord over")
        let added = AddedChord(sectionIndex: at.section, lineIndex: at.line, offset: at.piece.offset, chord: chord, word: word)
        store.setAddedChords(store.addedChords(id) + [added], for: id)
    }

    /// The person's own chords as the song page draws them, each with the word it is over.
    private func shown(in store: Store, _ id: String? = nil) -> [String: String] {
        let song = store.song(id ?? song)!
        let sections = AddedChords.apply(
            store.shownAddedChords(for: song), to: ChordMarks.apply(store.shownMarks(for: song), to: song.chart.sections, editing: true))
        var shown: [String: String] = [:]
        for piece in sections.flatMap(\.lines).flatMap({ $0.pieces(showingChords: true) }) where piece.mark != nil {
            shown[piece.chord!] = piece.text.trimmingCharacters(in: .whitespaces)
        }
        return shown
    }

    private func change(_ leader: Phone, _ change: Change) {
        let opened = leader.store.song(song)!
        var draft = opened
        draft.chordPro = change(opened.chordPro)
        XCTAssertNotEqual(draft.chordPro, opened.chordPro)
        leader.store.saveFromEditor(draft, openedOn: leader.store.editorOpening(opened))
    }

    /// A saved version of the song put back, which can change all of the chart at once.
    private func changeInEditChart(_ leader: Phone, _ change: Change) {
        let opened = leader.store.song(song)!
        var session = ChartEditSession(
            song: opened, marks: leader.store.marks(song), added: leader.store.addedChords(song), scope: .all, base: leader.store.songVersion(song))
        var version = opened
        version.chordPro = change(opened.chordPro)
        session.restore(version)
        XCTAssertEqual(leader.store.saveChart(&session), .saved(version: 1))
    }

    // MARK: The rule

    /// Every order of five things: Anna marks a chord on her phone, it syncs, she adds a chord on her iPad, it syncs, and the leader changes the
    /// chart. She had one of each before. After every step no phone shows one over another word, and once every phone has synced each of hers
    /// shows all four, a phone she signs in on later too.
    func testAPersonsChordsStayInEveryOrderOfMarkingAddingChangingAndSyncing() async throws {
        let orders = ["phone syncs", "iPad syncs", "leader changes"].orders.flatMap { met in
            [["phone marks", "phone syncs"], ["phone syncs", "phone marks"]].flatMap { phone in
                [["iPad adds", "iPad syncs"], ["iPad syncs", "iPad adds"]].map { iPad in
                    met.flatMap { $0 == "phone syncs" ? phone : $0 == "iPad syncs" ? iPad : [$0] }
                }
            }
        }
        XCTAssertEqual(Set(orders).count, 24)
        var faults: [String] = []
        for made in Change.allCases {
            for order in orders {
                server.start(chart: Self.chart)
                let iPhone = await phone("Anna's phone", of: me)
                try mark("comforts", as: "Gsus4", in: iPhone.store)
                try add("F", over: "deepens", in: iPhone.store)
                await sync(iPhone)
                let iPad = await phone("Anna's iPad", of: me)
                let leader = await phone("the leader's phone", of: other)
                let words = ["Gsus4": "comforts", "F": "deepens", "Cadd9": "eventide", "Bm7": "fast"]
                let all = words.mapValues(made.word)
                for step in order {
                    switch step {
                    case "phone marks": try mark("eventide", as: "Cadd9", in: iPhone.store)
                    case "phone syncs": await sync(iPhone)
                    case "iPad adds": try add("Bm7", over: "fast", in: iPad.store)
                    case "iPad syncs": await sync(iPad)
                    default:
                        change(leader, made)
                        await sync(leader)
                    }
                    for phone in [iPhone, iPad] {
                        let wrong = shown(in: phone.store).filter { all[$0.key] != $0.value && words[$0.key] != $0.value }
                        if !wrong.isEmpty { faults.append("\(made), \(order), after \(step): \(phone.name) shows \(wrong)") }
                    }
                }
                await settle([leader, iPhone, iPad])
                for phone in [iPhone, iPad, await phone("a new phone", of: me)] where shown(in: phone.store) != all {
                    faults.append("\(made), \(order), all synced: \(phone.name) shows \(shown(in: phone.store))")
                }
                XCTAssertEqual(shown(in: leader.store), [:], "a person's chords are theirs alone")
            }
        }
        XCTAssertEqual(faults.prefix(5), [], "\(faults.count) faults in \(Change.allCases.count * orders.count) orders")
    }

    /// A device that had none of the person's chords on the song hears of them and of the change in one answer. It had the old chart, so it knows
    /// which word was written over.
    func testChordsThatComeTogetherWithTheChangedChartAreOnIt() async throws {
        for made in Change.allCases {
            server.start(chart: Self.chart)
            let (iPhone, iPad) = (await phone("Anna's phone", of: me), await phone("Anna's iPad", of: me))
            let leader = await phone("the leader's phone", of: other)
            try mark("comforts", as: "Gsus4", in: iPhone.store)
            try add("F", over: "deepens", in: iPhone.store)
            await sync(iPhone)
            change(leader, made)
            await sync(leader)
            await sync(iPad)
            XCTAssertEqual(shown(in: iPad.store), ["Gsus4": made.word("comforts"), "F": made.word("deepens")], "\(made)")
        }
    }

    /// A leader adds a chord on their iPad. Their phone, which has not heard of it, changes the chart: what the change does to their chords there
    /// never goes over the iPad's newer list, and the phone shows it although the iPad stays closed from then on.
    func testAChangeToTheChartNeverTakesAwayAChordAddedOnAnotherDevice() async throws {
        for made in Change.allCases {
            for inEditChart in [false, true] {
                server.start(chart: Self.chart)
                let (iPhone, iPad) = (await phone("the leader's phone", of: other), await phone("the leader's iPad", of: other))
                try mark("comforts", as: "Gsus4", in: iPhone.store)
                try add("F", over: "deepens", in: iPhone.store)
                for phone in [iPhone, iPad] { await sync(phone) }
                try add("Bm7", over: "fast", in: iPad.store)
                await sync(iPad)
                if inEditChart { changeInEditChart(iPhone, made) } else { change(iPhone, made) }
                await settle([iPhone])
                let all = ["Gsus4": made.word("comforts"), "F": made.word("deepens"), "Bm7": "fast"]
                let name = "\(made), \(inEditChart ? "Edit chart" : "the song editor")"
                XCTAssertEqual(shown(in: iPhone.store), all, name)
                let later = await phone("a new phone", of: other)
                XCTAssertEqual(shown(in: later.store), all, "\(name), on a phone of theirs that comes later")
            }
        }
    }

    /// The leader's own, on the phone that makes the change: in the song editor, and in Edit chart by a saved version put back.
    func testALeadersOwnChordsStayWhereverTheChangeIsMade() async throws {
        for made in Change.allCases {
            for inEditChart in [false, true] {
                server.start(chart: Self.chart)
                let leader = await phone("the leader's phone", of: other)
                try mark("comforts", as: "Gsus4", in: leader.store)
                try add("F", over: "deepens", in: leader.store)
                if inEditChart { changeInEditChart(leader, made) } else { change(leader, made) }
                let all = ["Gsus4": made.word("comforts"), "F": made.word("deepens")]
                XCTAssertEqual(shown(in: leader.store), all, "\(made), \(inEditChart ? "Edit chart" : "the song editor")")
                await settle([leader])
                let later = await phone("a new phone", of: other)
                XCTAssertEqual(shown(in: later.store), all, "\(made), on a phone of theirs that comes later")
            }
        }
    }

    /// A song of the person's own, changed on their other device: nothing matches its chords when it arrives, so what a page or stage mode reads
    /// has to be right by itself.
    func testTheChordsOnMyOwnSongStayWhenMyOtherDeviceChangesIt() throws {
        let own = Song(id: "typed-own", title: "Own", artist: "Ruth", key: "G", time: "4/4", bpm: 92, chordPro: Self.chart)
        for made in Change.allCases {
            let store = Store(directory: nil)
            store.startJustMe()
            store.add(own)
            try mark("comforts", as: "Gsus4", in: store, own.id)
            try add("F", over: "deepens", in: store, own.id)
            var changed = own
            changed.chordPro = made(own.chordPro)
            let body = String(decoding: try JSONEncoder().encode(changed), as: UTF8.self)
            store.mergeOwnSongs([OwnSongDTO(id: own.id, body: body, updatedAt: Store.now().addingTimeInterval(60), deleted: false)])
            let all = ["Gsus4": made.word("comforts"), "F": made.word("deepens")]
            XCTAssertEqual(shown(in: store, own.id), all, "\(made), before its page opens")
            store.reconcileMarks(own.id)
            XCTAssertEqual(shown(in: store, own.id), all, "\(made), once its page opened")
            XCTAssertNil(store.prefs(own.id).markNotice, "\(made)")
        }
    }
}
