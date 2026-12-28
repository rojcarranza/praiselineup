import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent: "An unsaved change in Edit chart on a person's own song is still there, or asked about, when that song is deleted on their other
/// device while Edit chart is open." A delete in this device's Library, beside the open chart on an iPad, takes the song the same way.
@MainActor
final class DeletedSongEditTests: SyncTestCase {
    private static let id = "typed-holy-holy-holy"
    private let onHoly = ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), offset: 6, text: "holy, ")
    private let onGod = ChartWordTarget(anchor: InkAnchor(section: 0, line: 1, segment: 0), offset: 5, text: "God ")
    private let drawing = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 1), drawing: Data([1]))

    private func typed() -> Song {
        Song(
            id: Self.id, title: "Holy, Holy, Holy", artist: "Reginald Heber", key: "D", time: "4/4", bpm: 76, credits: ["Public domain"],
            chordPro: "[D]Holy, holy, [A]holy\nLord God Almighty")
    }

    private func fromTheOtherDevice(minutes: Int, deleted: Bool) -> OwnSongDTO {
        let body = deleted ? Data("{}".utf8) : try! JSONEncoder().encode(typed())
        return OwnSongDTO(
            id: Self.id, body: String(decoding: body, as: UTF8.self), updatedAt: Store.now().addingTimeInterval(Double(minutes) * 60), deleted: deleted)
    }

    /// A person who plays alone, with a note and a drawing on a song of their own.
    private func justMe() -> Store {
        let store = Store(directory: nil)
        store.startJustMe()
        store.add(typed())
        store.setLineNote("softly here", for: Self.id, section: 0, line: 1)
        store.setInk([drawing], for: Self.id, key: "D", capo: 0, lyricsOnly: false)
        return store
    }

    /// The song's page with Edit chart open, as `SongClick.startEditing` opens it.
    private func editing(_ store: Store) -> SongPageModel {
        let page = SongPageModel()
        page.beginEdit(
            ChartEditSession(
                song: store.song(Self.id)!, marks: store.marks(Self.id), added: store.addedChords(Self.id), scope: .all, base: store.songVersion(Self.id)),
            in: store.account?.church?.id)
        return page
    }

    func testAChangeToADeletedSongStaysAndIsKeptOnlyWhenThePersonSaysSo() throws {
        for deletedHere in [false, true] {
            for (forEveryone, forMe) in [(true, false), (false, true), (true, true)] {
                let way = "deleted \(deletedHere ? "here" : "on the other device"), changed for everyone \(forEveryone), for me \(forMe)"
                let store = justMe()
                let page = editing(store)
                page.withEdit {
                    if forEveryone { $0.addChord("Bm", at: onHoly) }
                    if forMe { $0.addPersonalChord("G", at: onGod) }
                }
                let draft = try XCTUnwrap(page.edit)
                if deletedHere { store.removeSong(Self.id) } else { store.mergeOwnSongs([fromTheOtherDevice(minutes: 1, deleted: true)]) }
                XCTAssertNil(store.song(Self.id), way)
                XCTAssertNotNil(page.song(Self.id, on: nil, in: store), "the page stays, \(way)")
                XCTAssertEqual(page.edit, draft, "with the change, \(way)")

                page.save(in: store)
                XCTAssertTrue(page.askingAsNew, "Save asks, \(way)")
                XCTAssertNil(store.song(Self.id), "and adds nothing yet, \(way)")
                XCTAssertNil(store.state.prefs[Self.id], "and leaves nothing under the deleted song's id, \(way)")
                XCTAssertEqual(page.edit, draft, "Keep editing goes on with the change, \(way)")

                XCTAssertTrue(page.saveAsNew(in: store), way)
                let new = try XCTUnwrap(store.song(Self.id), way)
                XCTAssertEqual(new.own, true, way)
                XCTAssertEqual(new.chordPro, forEveryone ? "[D]Holy, [Bm]holy, [A]holy\nLord God Almighty" : typed().chordPro, way)
                XCTAssertEqual(store.addedChords(Self.id).map(\.chord), forMe ? ["G"] : [], way)
                XCTAssertEqual(store.lineNotes(Self.id).map(\.text), ["softly here"], way)
                let segment = forEveryone ? 2 : 1
                XCTAssertEqual(store.inkLayers(Self.id).flatMap(\.groups).map(\.anchor.segment), [segment], "the drawing stays by its word, \(way)")
                XCTAssertEqual(page.song(Self.id, on: nil, in: store), new, "the page goes on with the new song, \(way)")
                XCTAssertEqual(page.edit?.hasChanges, false, way)
            }
        }
    }

    /// A mark the person took off or changed in the edit does not come back from what was on the song at its delete.
    func testAMarkTakenOffInTheEditStaysOff() {
        let store = justMe()
        store.setAddedChords([AddedChord(sectionIndex: 0, lineIndex: 1, offset: 5, chord: "G", word: "God")], for: Self.id)
        let page = editing(store)
        page.withEdit { $0.removePersonalChord(ChartChordTarget(anchor: onGod.anchor, chord: "G", mark: nil, offset: 5)) }
        XCTAssertEqual(page.edit?.marksChanged, true)
        store.mergeOwnSongs([fromTheOtherDevice(minutes: 1, deleted: true)])
        XCTAssertTrue(page.saveAsNew(in: store))
        XCTAssertEqual(store.addedChords(Self.id), [])
    }

    /// Rule: whatever the order of changing the chart, undoing, saving, the song being deleted on either device and coming back, and starting
    /// over, a change that is not saved stays on the page until the person saves it, undoes it, discards it or starts over, and a deleted song
    /// comes back only from the other device or when they pick Save as a new song. Every order of up to five steps, leaving out a step the
    /// page does not offer where it stands.
    func testInEveryOrderAnUnsavedChangeStaysAndNoDeletedSongComesBackUnasked() {
        enum Step { case chord, mine, undo, save, deleteHere, deleteThere, comesBack, saveAsNew, discard, startOver }

        /// Every order of `count` steps, for a song in the library or not and `unsaved` changes on the page. An order ends where the page does.
        func orders(of count: Int, there: Bool, unsaved: Int) -> [[Step]] {
            guard count > 0, there || unsaved > 0 else { return [[]] }
            var next: [Step] = [.chord, .mine, .discard, .startOver] + (there ? [.deleteHere, .deleteThere] : [.comesBack, .saveAsNew])
            if unsaved > 0 { next += [.undo, .save] }
            return next.flatMap { step -> [[Step]] in
                var (there, left) = (there, unsaved)
                switch step {
                case .chord, .mine: left += 1
                case .undo: left -= 1
                case .save: if there { left = 0 }
                case .deleteHere, .deleteThere: there = false
                case .comesBack: there = true
                case .saveAsNew: (there, left) = (true, 0)
                case .discard, .startOver: return [[step]]
                }
                return orders(of: count - 1, there: there, unsaved: left).map { [step] + $0 }
            }
        }

        var (asked, savedAsNew) = (0, 0)
        func follow(_ steps: [Step]) {
            struct Chart: Equatable { var chord: String?, mine: String? }
            func inLibrary(_ store: Store) -> Chart? {
                store.song(Self.id).map { song in
                    let line = song.chart.sections[0].lines[0]
                    let chord = line.segments.first { $0.text.hasPrefix("holy, ") }?.chord
                    return Chart(chord: chord, mine: store.addedChords(Self.id).first?.chord)
                }
            }
            func drafted(_ page: SongPageModel) -> Chart? {
                page.edit.map { edit in
                    let line = edit.song.chart.sections[0].lines[0]
                    return Chart(chord: line.segments.first { $0.text.hasPrefix("holy, ") }?.chord, mine: edit.added.first?.chord)
                }
            }
            let store = justMe()
            let page = editing(store)
            // What the person has on the page, step by step since their last save.
            var changes = [Chart()]
            var there = true
            var noteAtDelete = true
            for (i, step) in steps.enumerated() {
                let way = "\(steps), after step \(i + 1)"
                let chord = ["Bm", "Em", "F#m", "Bm7", "Em7"][i]
                var now = changes.last!
                switch step {
                case .chord:
                    page.withEdit { $0.addChord(chord, at: onHoly) }
                    now.chord = chord
                    changes.append(now)
                case .mine:
                    page.withEdit { $0.addPersonalChord(chord, at: onGod) }
                    now.mine = chord
                    changes.append(now)
                case .undo:
                    page.withEdit { $0.undo() }
                    changes.removeLast()
                case .save:
                    page.save(in: store)
                    XCTAssertEqual(page.askingAsNew, !there, way)
                    page.askingAsNew = false
                    if there {
                        let held = inLibrary(store)
                        if now.chord != changes[0].chord { XCTAssertEqual(held?.chord, now.chord, way) }
                        if now.mine != changes[0].mine { XCTAssertEqual(held?.mine, now.mine, way) }
                        changes = [now]
                    } else {
                        asked += 1
                    }
                case .deleteHere, .deleteThere:
                    noteAtDelete = !store.lineNotes(Self.id).isEmpty
                    if step == .deleteHere { store.removeSong(Self.id) } else { store.mergeOwnSongs([fromTheOtherDevice(minutes: i + 1, deleted: true)]) }
                    there = false
                case .comesBack:
                    store.mergeOwnSongs([fromTheOtherDevice(minutes: i + 1, deleted: false)])
                    there = true
                    // The question can still be up when the song comes back: its answer then saves nothing over that song.
                    XCTAssertFalse(page.saveAsNew(in: store), way)
                case .saveAsNew:
                    XCTAssertTrue(page.saveAsNew(in: store), way)
                    XCTAssertEqual(inLibrary(store), now, way)
                    XCTAssertEqual(!store.lineNotes(Self.id).isEmpty, noteAtDelete, way)
                    (there, changes) = (true, [now])
                    savedAsNew += 1
                case .discard:
                    page.endEdit()
                    changes = []
                case .startOver:
                    store.wipe()
                    (there, changes) = (false, [])
                }
                XCTAssertEqual(store.song(Self.id) != nil, there, way)
                XCTAssertEqual(page.song(Self.id, on: nil, in: store) != nil, there || changes.count > 1, way)
                if let now = changes.last { XCTAssertEqual(drafted(page), now, way) }
            }
        }
        // Every shorter order is the start of one of these, and each step is checked.
        let all = orders(of: 5, there: true, unsaved: 0)
        all.forEach(follow)
        XCTAssertGreaterThan(all.count, 1000)
        XCTAssertGreaterThan(asked, 100)
        XCTAssertGreaterThan(savedAsNew, 100)
    }

    /// Intent (docs/PRD.md, section 6.2 L: a person's own songs are theirs): the new song goes to the library the deleted one was in, also for
    /// a leader, whose new songs go to the group.
    func testALeadersOwnSongSavedAsANewSongStaysTheirOwn() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertTrue(store.isLeader)
        var own = typed()
        own.own = true
        store.mutate { $0.customSongs.append(own) }
        let page = editing(store)
        page.withEdit { $0.addChord("Bm", at: onHoly) }
        store.mergeOwnSongs([fromTheOtherDevice(minutes: 1, deleted: true)])
        XCTAssertTrue(page.saveAsNew(in: store))
        XCTAssertEqual(store.song(Self.id)?.own, true)
        XCTAssertEqual(store.outbox, [], "the group gets no copy")
    }

    /// The same rule through the song editor, whose Save as a new song saves where a new song would go: with one group that is the group, for
    /// the person who leads it and for a member who only sends songs in.
    func testAnOwnSongSavedAgainInTheSongEditorStaysTheirOwn() async {
        for role in ["church_admin", "member"] {
            let (store, _, _) = await signedIn(role: role)
            var own = typed()
            own.own = true
            store.mutate { $0.customSongs.append(own) }
            let target = store.editorTarget(editing: own, picked: nil)
            let opening = store.editorOpening(own)
            store.mergeOwnSongs([fromTheOtherDevice(minutes: 1, deleted: true)])
            XCTAssertNil(store.song(Self.id), "\(role): it left the library under the editor")

            let draft = SongEditorDraft(song: opening.song)
            let new = store.newSongID(ccli: draft.ccli, title: draft.title)
            store.addTarget = target
            store.saveAgain(draft.song(existing: nil, id: new), openedOn: opening)
            XCTAssertEqual(store.song(new)?.own, true, role)
            XCTAssertEqual(store.outbox, [], "\(role): the group gets no copy")
        }
    }

    /// The other song with no copy on the server to ask about: a group's song that was never sent, deleted on this device.
    func testAGroupsSongNotSentYetIsKeptInItsGroup() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.add(typed())
        XCTAssertEqual(store.outbox, [.song(Self.id)])
        let page = editing(store)
        page.withEdit { $0.addChord("Bm", at: onHoly) }
        store.removeSong(Self.id)
        XCTAssertNil(store.song(Self.id))
        XCTAssertEqual(store.outbox, [])

        XCTAssertNotNil(page.song(Self.id, on: nil, in: store))
        page.save(in: store)
        XCTAssertTrue(page.askingAsNew)
        XCTAssertEqual(store.outbox, [], "Save alone sends nothing")
        XCTAssertTrue(page.saveAsNew(in: store))
        XCTAssertNil(store.song(Self.id)?.own)
        XCTAssertEqual(store.outbox, [.song(Self.id)])
    }

    /// A library with no room takes no new song, and then the change stays in the editor.
    func testALibraryWithNoRoomLeavesTheChangeInTheEditor() {
        Payments.enabled = true
        defer { Payments.enabled = false }
        let store = justMe()
        let page = editing(store)
        page.withEdit { $0.addChord("Bm", at: onHoly) }
        let draft = page.edit
        store.mergeOwnSongs([fromTheOtherDevice(minutes: 1, deleted: true)])
        var n = 0
        while store.add(Song(id: "typed-\(n)", title: "Song \(n)", artist: "", key: "D", time: "4/4", bpm: 76, chordPro: "[D]Holy")) { n += 1 }

        XCTAssertFalse(page.saveAsNew(in: store))
        XCTAssertNil(store.song(Self.id))
        XCTAssertNotNil(page.song(Self.id, on: nil, in: store))
        XCTAssertEqual(page.edit, draft)
    }
}
