import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Drawings after a leader changes the team's chart, on the phones that did not make the change: in every order of drawing, changing and
/// syncing, for a chord taken away, a line added, a word rewritten and a section moved; private and shared; and with a device of the
/// person's whose app is from before a drawing carried its chart. Where a word goes is `ChartWordMapTests` in the ChordKit package.
///
/// Intent: "When a leader changes the team chart, drawings on other people's devices stay with their words, not only those on the editing
/// device."
@MainActor
final class DrawingsFollowTheChartTests: SyncTestCase {
    private static let chart = """
        {title: Abide}
        {key: G}
        {start_of_verse: Verse}
        [G]Abide with [D]me fast [Em]falls
        the [C]eventide [G]darkness
        {end_of_verse}
        {start_of_chorus: Chorus}
        [D]Lord deepens [G]comforts
        {end_of_chorus}
        """

    private enum Change: String, CaseIterable {
        case chordTakenAway, wordRewritten, lineAdded, sectionMoved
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

    /// One more drawing by this phone's reader under a word of the chart the phone shows. The drawing says which word.
    private func draw(_ phone: Phone, under word: String) {
        for (s, section) in phone.store.song(song)!.chart.sections.enumerated() {
            for (l, line) in section.lines.enumerated() {
                for piece in line.pieces(showingChords: true) where piece.text.trimmingCharacters(in: .whitespaces) == word {
                    let group = InkGroup(
                        anchor: InkAnchor(section: s, line: l, segment: piece.segment), drawing: Data(word.utf8),
                        word: InkWord(index: piece.word, x: 0, y: 0, letters: 1))
                    let held = phone.store.ink(song, key: "G", capo: 0, lyricsOnly: false)?.groups ?? []
                    return phone.store.setInk(held + [group], for: song, key: "G", capo: 0, lyricsOnly: false)
                }
            }
        }
        XCTFail("\(phone.name) shows no \(word)")
    }

    private func change(_ leader: Phone, _ change: Change) {
        let opened = leader.store.song(song)!
        func typed(_ edit: (String) -> String) {
            var draft = opened
            draft.chordPro = edit(opened.chordPro)
            XCTAssertNotEqual(draft.chordPro, opened.chordPro)
            leader.store.saveFromEditor(draft, openedOn: leader.store.editorOpening(opened))
        }
        var session = ChartEditSession(song: opened, marks: [], scope: .all)
        switch change {
        case .chordTakenAway:
            XCTAssertTrue(session.removeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 1), chord: "D", offset: 11)))
            _ = leader.store.saveChart(&session)
        case .wordRewritten:
            XCTAssertTrue(session.editWord(ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), offset: 0, text: "Abide "), to: "Remaining"))
            session.addChord("Am", at: ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), offset: 10, text: "with "))
            _ = leader.store.saveChart(&session)
        case .lineAdded:
            typed { $0.replacingOccurrences(of: "{start_of_verse: Verse}", with: "{start_of_verse: Verse}\n[C]Swift to its [G]close") }
        case .sectionMoved:
            typed {
                let chorus = "{start_of_chorus: Chorus}\n[D]Lord deepens [G]comforts\n{end_of_chorus}"
                let rest = $0.replacingOccurrences(of: chorus, with: "")
                return rest.replacingOccurrences(of: "{start_of_verse: Verse}", with: chorus + "\n{start_of_verse: Verse}")
            }
        }
    }

    /// The word at a drawing's place on the chart a phone has; nil when there is none there.
    private func word(at group: InkGroup, on phone: Phone) -> String? {
        let (at, sections) = (group.anchor, phone.store.song(song)!.chart.sections)
        guard sections.indices.contains(at.section), sections[at.section].lines.indices.contains(at.line) else { return nil }
        return sections[at.section].lines[at.line].pieces(showingChords: true).first { $0.segment == at.segment && $0.word == group.word?.index }?
            .text.trimmingCharacters(in: .whitespaces)
    }

    /// The words a phone shows drawings by, each checked to be the word that was drawn under.
    @discardableResult
    private func shown(on phone: Phone, _ when: String, file: StaticString = #filePath, line: UInt = #line) -> [String] {
        let groups =
            (phone.store.ink(song, key: "G", capo: 0, lyricsOnly: false)?.groups ?? [])
            + phone.store.sharedInk(song, key: "G", capo: 0, lyricsOnly: false).flatMap(\.groups)
        return groups.map { group in
            let drawn = String(decoding: group.drawing, as: UTF8.self)
            XCTAssertEqual(word(at: group, on: phone), drawn, "\(when): \(phone.name) shows a drawing by another word", file: file, line: line)
            return drawn
        }.sorted()
    }

    // MARK: The rule

    /// Every order of five things: Anna draws on her phone, it syncs, she draws on her iPad, it syncs, and the leader changes the chart. Her
    /// drawing is shared with the team. After each step no phone shows a drawing by another word, and once every phone has synced each shows
    /// every drawing, a phone she signs in on later too.
    ///
    /// The 120 orders are 24 that differ: phones meet only at the server, so a drawing counts as before or after its own phone's sync, and
    /// where it falls among the other phones' steps changes nothing.
    func testADrawingStaysByItsWordInEveryOrderOfDrawingChangingAndSyncing() async {
        let orders = ["phone syncs", "iPad syncs", "leader changes"].orders.flatMap { met in
            [["phone draws", "phone syncs"], ["phone syncs", "phone draws"]].flatMap { phone in
                [["iPad draws", "iPad syncs"], ["iPad syncs", "iPad draws"]].map { iPad in
                    met.flatMap { $0 == "phone syncs" ? phone : $0 == "iPad syncs" ? iPad : [$0] }
                }
            }
        }
        XCTAssertEqual(Set(orders).count, 24)
        for made in Change.allCases {
            for order in orders {
                server.start(chart: Self.chart)
                let iPhone = await phone("Anna's phone", of: me)
                draw(iPhone, under: "falls")
                iPhone.store.setInkShared(true, for: song, key: "G", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
                await sync(iPhone)
                let iPad = await phone("Anna's iPad", of: me)
                let leader = await phone("the leader's phone", of: other)
                for step in order {
                    switch step {
                    case "phone draws": draw(iPhone, under: "me")
                    case "phone syncs": await sync(iPhone)
                    case "iPad draws": draw(iPad, under: "eventide")
                    case "iPad syncs": await sync(iPad)
                    default:
                        change(leader, made)
                        await sync(leader)
                    }
                    for phone in [iPhone, iPad, leader] { shown(on: phone, "\(made), \(order), after \(step)") }
                }
                await settle([leader, iPhone, iPad])
                let mine = shown(on: iPhone, "\(made), \(order), all synced")
                XCTAssertTrue(mine.contains("falls"), "\(made), \(order): a drawing is gone")
                for phone in [iPad, leader, await phone("a new phone", of: me)] {
                    XCTAssertEqual(shown(on: phone, "\(made), \(order), all synced"), mine, "\(made), \(order): \(phone.name) shows other drawings")
                }
            }
        }
    }

    /// A line a leader took away and put back has the drawings on it again, on the phone of a person who drew elsewhere on the song meanwhile
    /// too: what nobody touched is kept as it was drawn. While it is gone they stand at the start of its section, and with the section gone
    /// nowhere.
    func testALinePutBackHasItsDrawingsAgain() async {
        let line = "[G]Abide with [D]me fast [Em]falls\n"
        let gone = [line, "{start_of_verse: Verse}\n" + line + "the [C]eventide [G]darkness\n{end_of_verse}\n"]
        for (gone, at) in zip(gone, [InkAnchor(section: 0, line: 0, segment: 0), .gone]) {
            server.start(chart: Self.chart)
            let anna = await phone("Anna's phone", of: me)
            draw(anna, under: "falls")
            await sync(anna)
            let leader = await phone("the leader's phone", of: other)
            func type(_ chart: String) async {
                var draft = leader.store.song(song)!
                let opening = leader.store.editorOpening(draft)
                draft.chordPro = chart
                leader.store.saveFromEditor(draft, openedOn: opening)
                await settle([leader, anna])
            }
            await type(Self.chart.replacingOccurrences(of: gone, with: ""))
            XCTAssertEqual(anna.store.ink(song, key: "G", capo: 0, lyricsOnly: false)?.groups.map(\.anchor), [at])
            anna.store.setInk(
                [InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data("words".utf8))], for: song, key: "G", capo: 0, lyricsOnly: true)
            await type(Self.chart)
            for phone in [anna, await phone("a new phone", of: me)] { XCTAssertEqual(shown(on: phone, "put back"), ["falls"]) }
        }
    }

    /// Undo and Redo put a drawing back by its word on the chart as it is when they are pressed.
    func testUndoAfterAChangePutsADrawingBackByItsWord() async {
        for made in Change.allCases {
            server.start(chart: Self.chart)
            let anna = await phone("Anna's phone", of: me)
            let leader = await phone("the leader's phone", of: other)
            draw(anna, under: "falls")
            let held = anna.store.ink(song, key: "G", capo: 0, lyricsOnly: false)!.groups
            anna.store.clearInk(for: song, key: "G", capo: 0, lyricsOnly: false)
            change(leader, made)
            await settle([leader, anna])
            XCTAssertEqual(held.count, 1)
            XCTAssertTrue(anna.store.undoInk(for: song, key: "G", capo: 0, lyricsOnly: false), "\(made)")
            XCTAssertEqual(shown(on: anna, "\(made), undone"), ["falls"])
            XCTAssertTrue(anna.store.redoInk(for: song, key: "G", capo: 0, lyricsOnly: false), "\(made)")
            XCTAssertEqual(shown(on: anna, "\(made), done again"), [])
        }
    }

    // MARK: A phone with an older app

    /// A drawing an older app sent says no chart a word can be found on. The phones that hold it when the chart changes still know the one it
    /// was on, and its author's tells the server, so that a phone that comes later shows it right too.
    func testADrawingFromAnOlderAppStaysByItsWord() async {
        for app in OneSongServer.OlderApp.allCases {
            for made in Change.allCases {
                server.start(chart: Self.chart)
                let first = await phone("Anna's older phone", of: me)
                draw(first, under: "falls")
                first.store.setInkShared(true, for: song, key: "G", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
                await sync(first)
                server.forgetCharts(app)
                let (anna, leader) = (await phone("Anna's phone", of: me), await phone("the leader's phone", of: other))
                let teammate = await phone("a teammate's phone", of: other)
                change(leader, made)
                await settle([leader, teammate])
                for phone in [leader, teammate] { XCTAssertEqual(shown(on: phone, "\(app), \(made), before Anna's phone synced"), ["falls"]) }
                await settle([anna, teammate, leader])
                for phone in [anna, leader, teammate, await phone("a new phone", of: me)] { XCTAssertEqual(shown(on: phone, "\(app), \(made)"), ["falls"]) }
            }
        }
    }

    /// Such an app shows a drawing at the place its note says, so a leader's own go to the server again where they are on the chart they saved.
    func testALeadersOwnDrawingsAreSentWhereTheyAreNow() async throws {
        for made in Change.allCases {
            server.start(chart: Self.chart)
            let leader = await phone("the leader's phone", of: other)
            draw(leader, under: "falls")
            await sync(leader)
            change(leader, made)
            await sync(leader)
            let note = try XCTUnwrap(server.held.first.flatMap { InkLayer.note(in: $0["body"] as! String) })
            XCTAssertEqual(note.groups.map { word(at: $0, on: leader) }, ["falls"], "\(made)")
        }
    }

    /// An older app on Anna's iPad leaves her drawings where they were first made and sends them all with her next one. Her phone, whose
    /// copies say their chart, keeps each by its word.
    func testWhatAnOlderAppSendsAfterTheChangeKeepsEachDrawingByItsWord() async {
        for app in OneSongServer.OlderApp.allCases {
            for made in Change.allCases {
                server.start(chart: Self.chart)
                let anna = await phone("Anna's phone", of: me)
                draw(anna, under: "falls")
                await sync(anna)
                let leader = await phone("the leader's phone", of: other)
                change(leader, made)
                await settle([leader, anna])
                let chart = anna.store.song(song)!.chart.sections
                let verse = chart.firstIndex { $0.label == "Verse" }!
                let line = chart[verse].lines.count - 1
                let darkness = chart[verse].lines[line].pieces(showingChords: true).last!
                server.olderAppAdds(
                    InkGroup(
                        anchor: InkAnchor(section: verse, line: line, segment: darkness.segment), drawing: Data("darkness".utf8),
                        word: InkWord(index: darkness.word, x: 0, y: 0, letters: 1)), app)
                await sync(anna)
                XCTAssertEqual(shown(on: anna, "\(app), \(made)"), ["darkness", "falls"])
            }
        }
    }
}
