import PencilKit
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Drawings after a leader corrects the name of a song's key: in every order of drawing, correcting and syncing on three phones, in a key of
/// the person's own, on a date in another key, from an app before drawings named their chart, also in a group that is not open, while a
/// drawing is on its way to the server, for a new song whose first save is answered late, for a song of the licensed catalog, and for a song of
/// the person's own. The rule for the key's name alone is `KeyedChartTests` in the Domain package, and the one for a person's own key
/// `CorrectedKeyTests`.
///
/// Intent (the bug: "Drawings hide when a song's key name is corrected"): "When a leader corrects only the name of a song's key and no chord
/// moves, every drawing on that chart, private or shared, still shows on it, in the library and on the song's dates, on every phone."
@MainActor
final class CorrectedKeyNameTests: SyncTestCase {
    /// The chords each drawing was made over, as the reader saw them then.
    private var drawnOver: [InkGroup: [String]] = [:]
    private var server: OneSongServer!

    override func setUp() async throws {
        try await super.setUp()
        drawnOver = [:]
        server = OneSongServer(self)
    }

    // MARK: The phones

    private struct Phone {
        let name: String, person: String
        let store: Store
        let account: AccountModel
        let engine: SyncEngine
    }

    private func phone(_ name: String, of person: String) async -> Phone {
        server.reader = person
        let (store, account, engine) = await device(at: dir.appendingPathComponent("\(name)-\(UUID().uuidString)"))
        await engine.syncNow()
        return Phone(name: name, person: person, store: store, account: account, engine: engine)
    }

    private func sync(_ phone: Phone) async {
        server.reader = phone.person
        await phone.engine.syncNow()
        XCTAssertNil(phone.store.lastRefusal)
    }

    private func chords(_ song: Song, in key: String) -> [String] {
        let display = ChordDisplay(writtenKey: song.key, key: key)
        return song.chart.chords.map { KeyNames.name(pitchClass: KeyNames.index(of: display.name(for: $0))) }
    }

    /// A stroke like no other here, over these chords.
    private func stroke(over chords: [String]) -> InkGroup {
        let x = CGFloat(drawnOver.count * 7)
        let points = [CGPoint(x: x, y: 1), CGPoint(x: x + 2, y: 3)].enumerated().map { i, p in
            PKStrokePoint(location: p, timeOffset: Double(i) / 10, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let stroke = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
        let group = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: PKDrawing(strokes: [stroke]).dataRepresentation())
        drawnOver[group] = chords
        return group
    }

    /// One more stroke by this phone's reader in the view its chart is in, or in another key.
    private func draw(_ phone: Phone, in key: String? = nil, lyricsOnly: Bool = false, on date: String? = nil) {
        let shown = date.flatMap { phone.store.lineupSong(song, on: $0) } ?? phone.store.song(song)!
        let key = key ?? shown.chartKey(phone.store.prefs(song))
        let group = stroke(over: chords(shown, in: key))
        let held = phone.store.ink(song, key: key, capo: 0, lyricsOnly: lyricsOnly)?.groups ?? []
        phone.store.setInk(held + [group], for: song, key: key, capo: 0, lyricsOnly: lyricsOnly)
    }

    /// The song editor's Save after its Key menu alone was used.
    private func correct(_ phone: Phone, to key: String) {
        let opened = phone.store.song(song)!
        var draft = SongEditorDraft(song: opened)
        draft.key = key
        phone.store.saveFromEditor(draft.song(existing: opened, id: song), openedOn: phone.store.editorOpening(opened))
    }

    /// The person's drawings a phone holds go by the notes the server has, one each.
    private func assertOneNoteEach(on phone: Phone, _ when: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(
            Set(phone.store.inkLayers(song).map { $0.noteID ?? "none" }), Set(server.held.map { $0["id"] as! String }), when, file: file, line: line)
    }

    /// The drawings a phone shows, each checked to stand over the chords it was made on, whichever of the 12 keys the reader looks in.
    @discardableResult
    private func shown(on phone: Phone, _ when: String, file: StaticString = #filePath, line: UInt = #line) -> Set<InkGroup> {
        let library = phone.store.song(song)!
        var all: Set<InkGroup> = []
        for key in KeyNames.names(like: library.key) {
            for lyricsOnly in [false, true] {
                let groups =
                    (phone.store.ink(song, key: key, capo: 0, lyricsOnly: lyricsOnly)?.groups ?? [])
                    + phone.store.sharedInk(song, key: key, capo: 0, lyricsOnly: lyricsOnly).flatMap(\.groups)
                for group in groups {
                    XCTAssertEqual(
                        drawnOver[group], chords(library, in: key), "\(when): \(phone.name) shows a drawing over other chords", file: file, line: line)
                }
                all.formUnion(groups)
            }
        }
        return all
    }

    /// Two rounds on each phone, so what the last one sent reaches the first.
    private func settle(_ phones: [Phone]) async {
        for phone in phones + phones { await sync(phone) }
    }

    // MARK: The rule

    /// Every order of five things: Anna draws on her phone, it syncs, she draws on her iPad, it syncs, and the leader corrects G to D. The
    /// leader corrects D to Em after that. Anna's drawing with chords is shared with the team and the one on her lyrics is private. After
    /// each step no phone shows a drawing over other chords, and once every phone has synced each shows every drawing its reader may see.
    ///
    /// The 120 orders are 24 that differ: phones meet only at the server, so a drawing counts as before or after its own phone's sync, and
    /// where it falls among the other phones' steps changes nothing.
    func testADrawingStaysOnItsChordsInEveryOrderOfDrawingCorrectingAndSyncing() async {
        let orders = ["phone syncs", "iPad syncs", "leader corrects"].orders.flatMap { met in
            [["phone draws", "phone syncs"], ["phone syncs", "phone draws"]].flatMap { phone in
                [["iPad draws", "iPad syncs"], ["iPad syncs", "iPad draws"]].map { iPad in
                    met.flatMap { $0 == "phone syncs" ? phone : $0 == "iPad syncs" ? iPad : [$0] }
                }
            }
        }
        XCTAssertEqual(Set(orders).count, 24)
        for order in orders {
            server.start()
            let iPhone = await phone("Anna's phone", of: me)
            draw(iPhone)
            draw(iPhone, lyricsOnly: true)
            iPhone.store.setInkShared(true, for: song, key: "G", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
            let hidden = Set(iPhone.store.inkLayers(song).filter(\.lyricsOnly).flatMap(\.groups))
            await sync(iPhone)
            let iPad = await phone("Anna's iPad", of: me)
            let leader = await phone("the leader's phone", of: other)
            for step in order {
                switch step {
                case "phone draws": draw(iPhone)
                case "phone syncs": await sync(iPhone)
                case "iPad draws": draw(iPad)
                case "iPad syncs": await sync(iPad)
                default:
                    correct(leader, to: "D")
                    await sync(leader)
                }
                for phone in [iPhone, iPad, leader] { shown(on: phone, "\(order), after \(step)") }
            }
            for name in ["D", "Em"] {
                if name == "Em" { correct(leader, to: name) }
                await settle([leader, iPhone, iPad])
                let mine = shown(on: iPhone, "\(order), all synced in \(name)")
                XCTAssertTrue(mine.isSuperset(of: hidden) && mine.count > hidden.count, "\(order): a drawing is hidden on Anna's phone in \(name)")
                XCTAssertEqual(shown(on: iPad, "\(order), all synced in \(name)"), mine, "\(order): Anna's iPad shows other drawings in \(name)")
                XCTAssertEqual(
                    shown(on: leader, "\(order), all synced in \(name)"), mine.subtracting(hidden), "\(order): the leader sees other drawings in \(name)")
                let new = await phone("a new phone", of: me)
                XCTAssertEqual(
                    shown(on: new, "\(order), all synced in \(name)"), mine, "\(order): a phone Anna signs in on later shows other drawings in \(name)")
            }
        }
    }

    // MARK: Where the name counts for something else

    /// A drawing belongs to the chords it was made on (PRD 6.6): where a leader moves the chords with the key, it waits in its own key as before.
    func testADrawingStillHidesWhenTheChordsMoveWithTheKey() async throws {
        let anna = await phone("Anna's phone", of: me)
        draw(anna)
        await sync(anna)
        let leader = await phone("the leader's phone", of: other)
        let opened = leader.store.song(song)!
        var draft = SongEditorDraft(song: opened)
        draft.key = "D"
        var moved = draft.song(existing: opened, id: song)
        moved.chordPro = moved.chordPro.replacingOccurrences(of: "[D]Holy [G]holy [A]holy", with: "[A]Holy [D]holy [E]holy")
        leader.store.saveFromEditor(moved, openedOn: leader.store.editorOpening(opened))
        await settle([leader, anna])
        XCTAssertEqual(chords(anna.store.song(song)!, in: "D"), ["A", "D", "E"])
        XCTAssertNil(anna.store.ink(song, key: "D", capo: 0, lyricsOnly: false), "a drawing made over D G A shows over A D E")
        XCTAssertEqual(anna.store.otherInk(song, key: "D", capo: 0, lyricsOnly: false)?.key, "G")
        XCTAssertEqual(shown(on: anna, "the chords moved").count, 1)
    }

    /// Anna plays the song in A, so she reads E A B where the library has D G A. The correction moves no chord for her either.
    func testAReadersOwnKeyKeepsItsChordsAndItsDrawing() async throws {
        let anna = await phone("Anna's phone", of: me)
        anna.store.update(song) { $0.choose("A", on: anna.store.song(song)!) }
        draw(anna)
        await sync(anna)
        let iPad = await phone("Anna's iPad", of: me)
        let leader = await phone("the leader's phone", of: other)
        correct(leader, to: "D")
        await settle([leader, iPad, anna])
        let new = await phone("a new phone", of: me)
        for phone in [anna, iPad, new] {
            let library = phone.store.song(song)!
            let key = library.chartKey(phone.store.prefs(song))
            XCTAssertEqual(key, "E", phone.name)
            XCTAssertEqual(chords(library, in: key), ["E", "A", "B"], phone.name)
            XCTAssertEqual(phone.store.ink(song, key: key, capo: 0, lyricsOnly: false)?.groups.count, 1, "the drawing is hidden on \(phone.name)")
            shown(on: phone, "played in Anna's own key")
        }
    }

    /// The date is played in A, a step up from the library's G: E A B. Corrected with the song, its key is E and its chords are the same.
    func testADrawingOnADatePlayedInAnotherKeyStaysOnItsChords() async throws {
        server.dateKey = "A"
        let anna = await phone("Anna's phone", of: me)
        draw(anna, on: sunday)
        await sync(anna)
        let leader = await phone("the leader's phone", of: other)
        correct(leader, to: "D")
        await sync(leader)
        XCTAssertEqual(server.dateKey, "E")
        await sync(anna)
        let played = try XCTUnwrap(anna.store.lineupSong(song, on: sunday))
        XCTAssertEqual(chords(played, in: played.key), ["E", "A", "B"])
        let drawing = try XCTUnwrap(anna.store.ink(song, key: played.key, capo: 0, lyricsOnly: false)?.groups.first, "the drawing is hidden on the date")
        XCTAssertEqual(drawnOver[drawing], ["E", "A", "B"])
    }

    /// Anna also drew in D when the song was called G, over A D E. The name D then goes to the library's own view, and the drawing she adds
    /// there on her iPad must not push the other one out, also when the server refused that one, as it does one that is too large.
    func testADrawingInAnotherKeyStaysWhenTheSongTakesThatKeysName() async throws {
        for refused in [false, true] {
            server.start()
            let anna = await phone("Anna's phone", of: me)
            draw(anna)
            await sync(anna)
            let path = "POST churches/\(church)/songs/\(song)/notes"
            let post = SyncStub.routes[path]
            if refused { SyncStub.routes[path] = { _ in (413, #"{"error":true,"reason":"Payload Too Large"}"#) } }
            draw(anna, in: "D")
            await anna.engine.syncNow()
            XCTAssertEqual(anna.store.lastRefusal != nil, refused)
            SyncStub.routes[path] = post
            let iPad = await phone("Anna's iPad", of: me)
            let leader = await phone("the leader's phone", of: other)
            correct(leader, to: "D")
            await settle([leader, iPad])
            draw(iPad)
            await sync(iPad)
            await anna.engine.syncNow()
            XCTAssertEqual(anna.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 2)
            XCTAssertEqual(anna.store.ink(song, key: "A", capo: 0, lyricsOnly: false)?.groups.count, 1, "refused: \(refused)")
            XCTAssertEqual(shown(on: anna, "the name D went to another view").count, 3)
        }
    }

    /// The first save of a song Anna typed loses its answer, and a leader corrects the name of the stored song. Sent again, the save is answered
    /// with the server's id and the corrected name at once, and her key and drawing go by both, also when she drew it in an older app.
    func testANewSongsFirstSaveIsAnsweredWithTheCorrectedName() async throws {
        for older in [false, true] {
            server.start(holdingTheSong: false)
            let anna = await phone("Anna's phone", of: me)
            let typed = Song(id: "typed-holy", title: "Holy", artist: "", key: "G", time: "4/4", bpm: 92, chordPro: server.song["chordpro"] as! String)
            anna.store.add(typed)
            anna.store.update(typed.id) { $0.choose("A", on: typed) }
            anna.store.setInk([stroke(over: chords(typed, in: "A"))], for: typed.id, key: "A", capo: 0, lyricsOnly: false)
            if older { anna.store.mutate { state in state.ink[typed.id] = state.ink[typed.id]?.map { InkLayer(old: $0) } } }
            SyncStub.lostAnswers = ["POST churches/\(church)/songs"]
            await anna.engine.syncNow()
            XCTAssertEqual(SyncStub.lostAnswers, [], "the song was not sent")
            XCTAssertNotNil(anna.store.song(typed.id), "the answer came")
            let leader = await phone("the leader's phone", of: other)
            correct(leader, to: "D")
            await settle([leader, anna])
            XCTAssertEqual(anna.store.song(song)?.key, "D")
            XCTAssertEqual(anna.store.prefs(song).key, "E")
            XCTAssertEqual(anna.store.ink(song, key: "E", capo: 0, lyricsOnly: false)?.groups.count, 1, "older app: \(older)")
            shown(on: anna, "answered with the corrected song, older app: \(older)")
        }
    }

    // MARK: Apps from before drawings named their chart

    /// A phone that held the drawing before the correction knows which chart it was on, a teammate's that only reads it included. Anna's
    /// tells the server, so a phone signed in on later shows it too.
    func testADrawingFromAnOlderAppStaysOnItsChordsAndItsNoteSaysWhichChart() async throws {
        let anna = await phone("Anna's phone", of: me)
        draw(anna)
        anna.store.setInkShared(true, for: song, key: "G", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        await sync(anna)
        server.forgetCharts()
        anna.store.mutate { state in state.ink[song] = state.ink[song]?.map { InkLayer(old: $0) } }
        await sync(anna)
        XCTAssertNil(try XCTUnwrap(InkLayer.note(in: try XCTUnwrap(server.held.first?["body"] as? String))).chart)
        let teammate = await phone("a teammate's phone", of: other)
        let leader = await phone("the leader's phone", of: other)
        correct(leader, to: "D")
        await settle([leader, teammate])
        XCTAssertEqual(teammate.store.sharedInk(song, key: "D", capo: 0, lyricsOnly: false).flatMap(\.groups).count, 1)
        shown(on: teammate, "drawn by an older app")
        await settle([anna])
        XCTAssertEqual(anna.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 1)
        let new = await phone("a new phone", of: me)
        XCTAssertEqual(new.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 1)
        shown(on: new, "drawn by an older app")
    }

    /// Anna's iPad still has an older app and adds to the drawing: its note says G and nothing about the chart. The change reaches her phone
    /// after the corrected song, or along with it on a phone that has just been updated.
    func testAnOlderAppsChangeKeepsTheNameItsNoteGoesBy() async throws {
        for justUpdated in [false, true] {
            server.start()
            let anna = await phone("Anna's phone", of: me)
            draw(anna)
            await sync(anna)
            if justUpdated { anna.store.mutate { state in state.ink[song] = state.ink[song]?.map { InkLayer(old: $0) } } }
            let leader = await phone("the leader's phone", of: other)
            correct(leader, to: "D")
            await sync(leader)
            if !justUpdated { await sync(anna) }
            server.olderAppAdds(stroke(over: ["D", "G", "A"]))
            await sync(anna)
            XCTAssertEqual(
                anna.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 2, "an older app's change hid the drawing, updated: \(justUpdated)")
            shown(on: anna, "changed by an older app")
        }
    }

    /// Anna has her band open when the corrected name is read, so the church's song is replaced while the church is not open. Her drawing and
    /// the one a teammate shared are both from an older app: only the song held until then says which chart they were made on.
    func testDrawingsFromAnOlderAppStayOnTheirChordsWhileAnotherGroupIsOpen() async throws {
        let iPad = await phone("Anna's iPad", of: me)
        draw(iPad)
        await sync(iPad)
        let leader = await phone("the leader's phone", of: other)
        draw(leader)
        leader.store.setInkShared(true, for: song, key: "G", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        await sync(leader)
        server.forgetCharts()
        let anna = await phone("Anna's phone", of: me)
        XCTAssertEqual(shown(on: anna, "before the correction").count, 2)
        correct(leader, to: "D")
        await sync(leader)
        try await openABand(anna.store, anna.account)
        await sync(anna)
        let hers = try XCTUnwrap(server.held.first { $0["authorID"] as? String == me }?["body"] as? String)
        XCTAssertNotNil(InkLayer.note(in: hers)?.chart, "her drawing's note says which chart, for her other devices")
        SyncStub.offline = true
        anna.store.open(group: try XCTUnwrap(UUID(uuidString: church)))
        XCTAssertEqual(anna.store.song(song)?.key, "D", "read while the band was open")
        XCTAssertEqual(anna.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 1)
        XCTAssertEqual(anna.store.sharedInk(song, key: "D", capo: 0, lyricsOnly: false).flatMap(\.groups).count, 1)
        shown(on: anna, "corrected while another group was open")
    }

    /// The leader's song editor stays open while another group opens under it, so Save corrects the song in the church that is not open.
    func testALeadersOlderDrawingStaysWhenTheEditorSavesAfterAnotherGroupOpened() async throws {
        let iPad = await phone("the leader's iPad", of: me)
        draw(iPad)
        await sync(iPad)
        server.forgetCharts()
        let leader = await phone("the leader's phone", of: me)
        let opened = leader.store.editorOpening(leader.store.song(song)!)
        try await openABand(leader.store, leader.account)
        var draft = SongEditorDraft(song: opened.song)
        draft.key = "D"
        leader.store.saveFromEditor(draft.song(existing: opened.song, id: song), openedOn: opened)
        SyncStub.offline = true
        leader.store.open(group: try XCTUnwrap(UUID(uuidString: church)))
        XCTAssertEqual(leader.store.song(song)?.key, "D")
        XCTAssertEqual(leader.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 1)
        shown(on: leader, "saved while another group was open")
    }

    /// The licensed catalog's songs come apart from the church's own, and the app's owner corrects them for every church.
    func testADrawingOnACatalogSongStaysOnItsChords() async throws {
        for older in [false, true] {
            server.start(inTheCatalog: true)
            let anna = await phone("Anna's phone", of: me)
            draw(anna)
            await sync(anna)
            if older {
                server.forgetCharts()
                anna.store.mutate { state in state.ink[song] = state.ink[song]?.map { InkLayer(old: $0) } }
                await sync(anna)
            }
            server.ownerCorrects(to: "D")
            await settle([anna])
            XCTAssertEqual(anna.store.song(song)?.key, "D")
            let new = await phone("a new phone", of: me)
            for phone in [anna, new] {
                XCTAssertEqual(
                    phone.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 1, "\(phone.name), drawn by an older app: \(older)")
                shown(on: phone, "a catalog song corrected")
            }
        }
    }

    /// An older app hides the drawing after the correction, as before, so Anna draws again there, which makes a second note for the same view.
    /// Her phone shows both, and her next stroke folds them into one. Before that both are sent again, with a drawing on her lyrics, and the
    /// connection drops before she reads them back: each answer must go to its own drawing, or folding deletes the one that was kept.
    func testADrawingMadeAgainInAnOlderAppShowsWithTheFirstAndFoldsIntoIt() async throws {
        for firstByOlderApp in [false, true] {
            server.start()
            let anna = await phone("Anna's phone", of: me)
            draw(anna)
            await sync(anna)
            if firstByOlderApp {
                server.forgetCharts()
                anna.store.mutate { state in state.ink[song] = state.ink[song]?.map { InkLayer(old: $0) } }
            }
            let leader = await phone("the leader's phone", of: other)
            correct(leader, to: "D")
            await settle([leader, anna])
            server.olderAppPosts(InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [stroke(over: ["D", "G", "A"])]), by: me)
            await sync(anna)
            XCTAssertEqual(shown(on: anna, "drawn again").count, 2, "first by an older app: \(firstByOlderApp)")
            draw(anna, lyricsOnly: true)
            let read = "GET churches/\(church)/changes"
            let changes = SyncStub.routes[read]
            SyncStub.routes[read] = { _ in (503, #"{"error":true,"reason":"Service Unavailable"}"#) }
            await sync(anna)
            SyncStub.routes[read] = changes
            XCTAssertEqual(server.held.count, 3)
            draw(anna)
            await sync(anna)
            XCTAssertEqual(server.held.count, 2)
            assertOneNoteEach(on: anna, "folded, first by an older app: \(firstByOlderApp)")
            XCTAssertEqual(shown(on: anna, "folded").count, 4, "first by an older app: \(firstByOlderApp)")
            let new = await phone("a new phone", of: me)
            XCTAssertEqual(shown(on: new, "folded").count, 4)
        }
    }

    // MARK: A correction while something is on its way

    /// The leader draws in G and in C, and corrects the name while the first is being sent, so C is called G then: the name the first went
    /// out under. The connection drops before the phone reads the notes back, so only the server's answers say whose note is whose. The next
    /// stroke must go to its own note, or it writes over the other drawing.
    func testACorrectionWhileADrawingIsBeingSentLeavesEachItsOwnNote() async throws {
        let leader = await phone("the leader's phone", of: me)
        draw(leader)
        draw(leader, in: "C")
        let path = "POST churches/\(church)/songs/\(song)/notes"
        let post = try XCTUnwrap(SyncStub.routes[path])
        SyncStub.routes[path] = { [self] body in
            SyncStub.routes[path] = post
            correct(leader, to: "D")
            return post(body)
        }
        let read = "GET churches/\(church)/changes"
        let changes = SyncStub.routes[read]
        SyncStub.routes[read] = { _ in (503, #"{"error":true,"reason":"Service Unavailable"}"#) }
        await sync(leader)
        SyncStub.routes[read] = changes
        XCTAssertEqual(server.held.count, 2)
        assertOneNoteEach(on: leader, "corrected during the send")
        draw(leader, in: "G")
        await settle([leader])
        XCTAssertEqual(server.held.count, 2)
        assertOneNoteEach(on: leader, "drawn again")
        XCTAssertEqual(leader.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 1, "the drawing in the song's key is gone")
        XCTAssertEqual(leader.store.ink(song, key: "G", capo: 0, lyricsOnly: false)?.groups.count, 2)
        shown(on: leader, "drawn again")
    }

    /// The server took the drawing but its answer was lost, and the leader corrects the name before the phone sends it again. The phone finds
    /// the note it made, which still says G, rather than making a second one.
    func testADrawingSentAgainAfterACorrectionFindsTheNoteItMade() async throws {
        let leader = await phone("the leader's phone", of: me)
        draw(leader)
        SyncStub.lostAnswers = ["POST churches/\(church)/songs/\(song)/notes"]
        await leader.engine.syncNow()
        XCTAssertEqual(SyncStub.lostAnswers, [], "the drawing was not sent")
        XCTAssertEqual(leader.store.inkLayers(song).map(\.noteID), [nil], "the answer came")
        correct(leader, to: "D")
        await settle([leader])
        XCTAssertEqual(server.held.count, 1)
        assertOneNoteEach(on: leader, "sent again")
        XCTAssertEqual(leader.store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.count, 1)
        shown(on: leader, "sent again")
    }

    /// A teammate changed the tempo while the leader corrected the name. The team's copy, still in G, is the library's until the leader picks.
    func testADrawingStaysOnItsChordsThroughAConflictAndEitherPick() async throws {
        for choice in [SongConflict.Choice.mine, .theirs] {
            server.start()
            let leader = await phone("the leader's phone", of: me)
            leader.store.update(song) { $0.choose("A", on: leader.store.song(song)!) }
            draw(leader)
            await sync(leader)
            let teammate = await phone("another leader's phone", of: other)
            var slower = teammate.store.song(song)!
            slower.bpm = 70
            teammate.store.saveEdited(slower)
            await sync(teammate)
            correct(leader, to: "D")
            await sync(leader)
            let conflict = try XCTUnwrap(leader.store.conflicts.first)
            XCTAssertEqual(leader.store.song(song)?.key, "G")
            XCTAssertEqual(leader.store.prefs(song).key, "A")
            XCTAssertEqual(shown(on: leader, "asked whose words stay").count, 1)
            leader.store.resolve(conflict, choosing: choice)
            await settle([leader])
            XCTAssertEqual(leader.store.song(song)?.key, choice == .mine ? "D" : "G")
            XCTAssertEqual(leader.store.prefs(song).key, choice == .mine ? "E" : "A")
            XCTAssertEqual(shown(on: leader, "picked \(choice)").count, 1)
        }
    }

    // MARK: A song of the person's own

    /// With Plus a person's own song comes corrected from their other device, and their drawing here never left this one.
    func testADrawingOnAnOwnSongStaysOnItsChords() throws {
        let store = Store(directory: nil)
        store.startJustMe()
        store.grantPlus()
        let mine = Song(id: song, title: "Holy", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "{title: Holy}\n{key: G}\n[D]Holy [G]holy [A]holy")
        store.add(mine)
        store.update(song) { $0.choose("A", on: mine) }
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil))
        let phone = Phone(
            name: "Anna's phone", person: me, store: store, account: account, engine: SyncEngine(store: store, account: account, clock: clock))
        draw(phone)
        var corrected = mine
        corrected.key = "D"
        corrected.chordPro = corrected.chordPro.replacingOccurrences(of: "{key: G}", with: "{key: D}")
        let body = String(decoding: try JSONEncoder().encode(corrected), as: UTF8.self)
        store.mergeOwnSongs([OwnSongDTO(id: song, body: body, updatedAt: Date().addingTimeInterval(60), deleted: false)])
        XCTAssertEqual(store.song(song)?.key, "D")
        XCTAssertEqual(store.prefs(song).key, "E")
        XCTAssertEqual(store.ink(song, key: "E", capo: 0, lyricsOnly: false)?.groups.count, 1)
        shown(on: phone, "an own song corrected elsewhere")
    }
}

extension InkLayer {
    /// The layer as an app from before drawings named their chart keeps it.
    fileprivate init(old layer: InkLayer) {
        self = layer
        chart = nil
    }
}

extension Array {
    /// Every order of the elements.
    fileprivate var orders: [[Element]] {
        guard count > 1 else { return [self] }
        return indices.flatMap { i -> [[Element]] in
            var rest = self
            let first = rest.remove(at: i)
            return rest.orders.map { [first] + $0 }
        }
    }
}

/// A church's server with one song, one published date that plays it, its notes and each reader's own settings. It follows the backend's rules:
/// a song saved on an older version is refused, only its author changes a note, a note that is not shared is its author's alone, and `/changes`
/// answers what changed since the phone's last read.
@MainActor
private final class OneSongServer {
    /// Who is asking: the phones here sync one after another.
    var reader: String
    private let test: SyncTestCase
    private(set) var song: [String: Any] = [:]
    private var songAt = 0, dateAt = 0, clock = 0
    private var holdsTheSong = true
    private var isCatalogSong = false
    var dateKey = "G" { didSet { dateAt = tick() } }
    private var notes: [(row: [String: Any], at: Int, gone: Bool)] = []
    private var prefs: [String: (row: [String: Any], at: Int)] = [:]

    init(_ test: SyncTestCase) {
        self.test = test
        reader = test.me
        start()
    }

    private func tick() -> Int {
        clock += 1
        return clock
    }
    private func iso(_ at: Int) -> String { APIClient.iso(Date(timeIntervalSince1970: 1_793_357_760 + Double(at))) }
    private func text(_ value: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: value), as: UTF8.self) }
    private func read(_ body: Data) -> [String: Any] { try! JSONSerialization.jsonObject(with: body) as! [String: Any] }

    /// Every note as the server holds it.
    var held: [[String: Any]] { notes.filter { !$0.gone }.map(\.row) }

    private func seen(_ note: (row: [String: Any], at: Int, gone: Bool)) -> [String: Any] {
        if !note.gone, note.row["authorID"] as? String == reader || note.row["shared"] as? Bool == true { return note.row }
        return [
            "id": note.row["id"]!, "songID": test.song, "sectionIndex": 0, "lineIndex": 0, "body": "", "shared": false, "deletedAt": iso(note.at),
        ]
    }

    private var date: [String: Any] {
        var date = read(Data(test.sundayJSON().utf8))
        var row = (date["songs"] as! [[String: Any]])[0]
        row["key"] = dateKey
        date["songs"] = [row]
        return date
    }

    /// Reads as a member who may lead, so one reader can correct what another drew on and share it. A server that does not hold the song yet
    /// gets it with a phone's first save.
    func start(holdingTheSong: Bool = true, inTheCatalog: Bool = false) {
        holdsTheSong = holdingTheSong
        isCatalogSong = inTheCatalog
        clock = 0
        notes = []
        prefs = [:]
        song = read(Data(test.songJSON.utf8))
        song["key"] = "G"
        song["chordpro"] = "{title: Holy}\n{key: G}\n[D]Holy [G]holy [A]holy"
        songAt = tick()
        dateKey = "G"
        SyncStub.reset()
        test.stubChurch()
        let church = "churches/\(test.church)"
        let path = "\(church)/songs/\(test.song)"
        func user() -> String { #"{"ageConfirmed16":true,"displayName":"\#(reader == test.me ? "Anna Probe" : "Daniel Bakker")","id":"\#(reader)"}"# }
        SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(user()),"token":"tok"}"#) }
        SyncStub.routes["GET me"] = { _ in (200, user()) }
        SyncStub.routes["GET \(church)/changes"] = { [self] _ in
            let query = SyncStub.log.last { $0.key == "GET \(church)/changes" }?.query ?? ""
            let since = URLComponents(string: "?\(query)")?.queryItems?.first { $0.name == "since" }?.value
            @MainActor func changed(_ at: Int) -> Bool { since.map { iso(at) > $0 } ?? true }
            let mine = prefs[reader].flatMap { changed($0.at) ? $0.row : nil }
            return (
                200,
                text(
                    [
                        "serverTime": iso(clock), "songs": holdsTheSong && !isCatalogSong && changed(songAt) ? [song] : [],
                        "sundays": holdsTheSong && changed(dateAt) ? [date] : [],
                        "prefs": mine.map { [$0] } ?? [], "notes": notes.filter { changed($0.at) }.map(seen), "readyMarks": [Any](),
                    ] as [String: Any])
            )
        }
        if inTheCatalog {
            song["licensor"] = "PraiseCharts"
            SyncStub.routes["GET \(church)/catalog-songs"] = { [self] _ in (200, text([song])) }
        }
        SyncStub.routes["POST \(church)/songs"] = { [self] _ in
            if !holdsTheSong {
                holdsTheSong = true
                songAt = tick()
                dateAt = tick()
            }
            return (200, text(song))
        }
        SyncStub.routes["PUT \(path)"] = { [self] body in
            let sent = read(body)
            guard sent["baseVersion"] as? Int == song["version"] as? Int else { return (409, text(["message": "The song changed", "server": song])) }
            song.merge(sent.filter { $0.key != "baseVersion" }) { $1 }
            song["version"] = song["version"] as! Int + 1
            songAt = tick()
            return (200, text(song))
        }
        SyncStub.routes["PUT \(path)/prefs"] = { [self] body in
            var row: [String: Any] = ["capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "songID": test.song]
            row.merge(read(body)) { $1 }
            prefs[reader] = (row, tick())
            return (200, text(row))
        }
        SyncStub.routes["PUT \(church)/sundays/\(test.sunday)/songs/\(test.lineupSong)/key"] = { [self] body in
            dateKey = read(body)["key"] as! String
            return (200, text((date["songs"] as! [[String: Any]])[0]))
        }
        SyncStub.routes["GET \(path)/notes"] = { [self] _ in (200, text(notes.map(seen).filter { $0["deletedAt"] == nil })) }
        SyncStub.routes["POST \(path)/notes"] = { [self] body in
            let id = UUID().uuidString
            let sent = read(body)
            var row: [String: Any] = [
                "id": id, "songID": test.song, "authorID": reader, "sectionIndex": 0, "lineIndex": 0, "body": sent["body"]!,
                "shared": sent["shared"] as? Bool ?? false,
            ]
            row["lineupSongID"] = sent["lineupSongID"]
            notes.append((row, tick(), false))
            let place = notes.count - 1
            SyncStub.routes["PATCH \(church)/notes/\(id)"] = { [self] body in
                guard notes.indices.contains(place), !notes[place].gone, notes[place].row["authorID"] as? String == reader else { return (404, "{}") }
                notes[place] = (notes[place].row.merging(read(body)) { $1 }, tick(), false)
                return (200, text(notes[place].row))
            }
            SyncStub.routes["DELETE \(church)/notes/\(id)"] = { [self] _ in
                guard notes.indices.contains(place), !notes[place].gone, notes[place].row["authorID"] as? String == reader else { return (404, "{}") }
                notes[place] = (notes[place].row, tick(), true)
                return (204, "")
            }
            return (200, text(row))
        }
    }

    /// The owner's correction of a catalog song, which moves the date's key with it.
    func ownerCorrects(to key: String) {
        song["key"] = key
        song["chordpro"] = "{title: Holy}\n{key: \(key)}\n[D]Holy [G]holy [A]holy"
        song["version"] = song["version"] as! Int + 1
        songAt = tick()
        dateKey = key
    }

    /// Every note as an app from before drawings named their chart sends it.
    func forgetCharts() { sendFromOlderApp { $0 } }

    /// One more stroke on every drawing, by such an app.
    func olderAppAdds(_ group: InkGroup) { sendFromOlderApp { $0 + [group] } }

    private func sendFromOlderApp(_ change: ([InkGroup]) -> [InkGroup]) {
        for i in notes.indices {
            let ink = InkLayer.note(in: notes[i].row["body"] as! String)!
            notes[i].row["body"] = InkLayer(key: ink.key, capo: ink.capo, lyricsOnly: ink.lyricsOnly, groups: change(ink.groups)).noteBody!
            notes[i].at = tick()
        }
    }

    /// A drawing such an app makes as a note of its own.
    func olderAppPosts(_ layer: InkLayer, by author: String) {
        reader = author
        _ = SyncStub.routes["POST churches/\(test.church)/songs/\(test.song)/notes"]!(Data(text(["body": layer.noteBody!]).utf8))
    }
}
