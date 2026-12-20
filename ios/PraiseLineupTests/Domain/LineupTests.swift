// the lineup (built, reordered, published; a lineup tempo or key leaves the song's own alone)

import XCTest

@testable import PraiseLineup

/// Intent (captain's plan PRE-9, piece 6 done-when): "a lineup can be built, reordered and published, and a lineup tempo leaves
/// the song's own tempo alone" (PRD 6.1 D: "a drummer's saved tempo change for one lineup does not change the song's master tempo").
@MainActor
final class LineupTests: XCTestCase {
    private func makeStore() -> (ChurchStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-lineup-\(UUID().uuidString)")
        return (ChurchStore(directory: dir), dir)
    }

    func testALineupIsBuiltReorderedAndPublished() {
        let (store, dir) = makeStore()
        let service = store.services[2]  // 15 November, no lineup yet
        XCTAssertEqual(service.lineup, SetlistPhase.none)
        XCTAssertTrue(store.lineup(for: service.id).entries.isEmpty)
        var lineup = Lineup(entries: [LineupEntry(songID: "grace"), LineupEntry(songID: "holy")], scriptNote: "Pray after Amazing Grace.")
        store.saveLineup(lineup, for: service.id)
        XCTAssertEqual(store.services[2].lineup, .draft, "an edit leaves the lineup a draft")
        XCTAssertEqual(store.lineupSongs(for: service.id).map(\.title), ["Amazing Grace", "Holy, Holy, Holy"])
        lineup.entries.swapAt(0, 1)
        store.saveLineup(lineup, for: service.id, publish: true)
        XCTAssertEqual(store.services[2].lineup, .published)
        let again = ChurchStore(directory: dir)
        XCTAssertEqual(again.lineupSongs(for: service.id).map(\.id), ["holy", "grace"], "the order survives a relaunch")
        XCTAssertEqual(again.lineup(for: service.id).scriptNote, "Pray after Amazing Grace.")
        XCTAssertEqual(again.services[2].lineup, .published)
        XCTAssertEqual(again.lineup.map(\.id), SampleChurch.lineup, "this Sunday still starts from the sample lineup")
        XCTAssertEqual(again.lineup(for: again.thisSunday.id).scriptNote, SampleChurch.scriptNote.text)
    }

    func testALineupTempoAndKeyLeaveTheSongsOwnAlone() {
        let (store, _) = makeStore()
        var lineup = store.lineup(for: store.thisSunday.id)
        guard let i = lineup.entries.firstIndex(where: { $0.songID == "grace" }) else { return XCTFail("Amazing Grace is in the sample lineup") }
        lineup.entries[i].bpm = 66
        lineup.entries[i].key = "A"
        lineup.entries[i].note = "Slow and gentle"
        store.saveLineup(lineup, for: store.thisSunday.id, publish: true)
        guard let sunday = store.lineup.first(where: { $0.id == "grace" }) else { return XCTFail("the lineup lost the song") }
        XCTAssertEqual(sunday.bpm, 66)
        XCTAssertEqual(sunday.key, "A")
        XCTAssertEqual(sunday.stageNote, "Slow and gentle")
        XCTAssertEqual(sunday.chart.sections.first?.lines.first?.segments.compactMap(\.chord), ["A", "A7", "D", "A"], "the chords moved with the key")
        guard let library = store.song("grace") else { return XCTFail("the song is in the library") }
        XCTAssertEqual(library.bpm, 72, "the song's own tempo is untouched")
        XCTAssertEqual(library.key, "G", "the song's own key is untouched")
        XCTAssertEqual(library.chart.sections.first?.lines.first?.segments.compactMap(\.chord), ["G", "G7", "C", "G"])
        XCTAssertEqual(library.stageNote, "Anna on capo 2. Slow and gentle.")

        // The drummer's Save for team on a chart opened from This Sunday sets this Sunday's tempo, not the song's.
        store.saveTeamTempo(60, for: "grace", from: .thisSunday)
        XCTAssertEqual(store.lineup.first { $0.id == "grace" }?.bpm, 60)
        XCTAssertEqual(store.song("grace")?.bpm, 72)
        XCTAssertEqual(store.thisSunday.lineup, .published, "a tempo saved for the team keeps the lineup published")

        // The song's own team tempo still changes in the library, and a lineup song without its own tempo follows it.
        store.mutate {
            $0.customSongs.append(
                Song(
                    id: "group-groove", title: "Group groove", artist: "Anna", key: "E", time: "4/4", bpm: 92,
                    chordPro: "{start_of_verse: Verse 1}\n[E]Hold the [A]groove\n{end_of_verse}"))
        }
        var current = store.lineup(for: store.thisSunday.id)
        current.entries.append(LineupEntry(songID: "group-groove"))
        store.saveLineup(current, for: store.thisSunday.id)
        store.saveTeamTempo(70, for: "group-groove", from: .library)
        XCTAssertEqual(store.song("group-groove")?.bpm, 70)
        XCTAssertEqual(store.lineup.first { $0.id == "group-groove" }?.bpm, 70)
    }

    /// Intent (PLS-661): a song opened from a later date's setlist plays as that date has it - its key, tempo, time and note - and a key or tempo
    /// a leader saves for the team on that chart changes that date's setlist, never This Sunday's or the song's own.
    func testALaterDatesChartPlaysAndSavesThatDatesVersion() {
        let (store, _) = makeStore()
        let later = store.services[2]
        XCTAssertNotEqual(later.id, store.thisSunday.id)
        let library = store.song("grace")
        let sundayGrace = store.lineup(for: store.thisSunday.id).entries.first { $0.songID == "grace" }
        XCTAssertNotNil(sundayGrace, "grace is on This Sunday's setlist too")
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace", key: "A", bpm: 66, time: "3/4", note: "Slow, keys only.")]), for: later.id)

        let played = store.lineupSong("grace", on: later.id)
        XCTAssertEqual(played?.key, "A")
        XCTAssertEqual(played?.bpm, 66)
        XCTAssertEqual(played?.time, "3/4")
        XCTAssertEqual(played?.stageNote, "Slow, keys only.")
        XCTAssertNil(store.lineupSong("holy", on: later.id), "a song that is not on the date has no version of that date")

        XCTAssertEqual(store.tempoTarget(for: "grace", from: .date(later.id)), .date)
        XCTAssertEqual(store.tempoTarget(for: "holy", from: .date(later.id)), .notOffered, "a song that is not on the date offers no date tempo")
        store.saveTeamTempo(70, for: "grace", from: .date(later.id))
        store.setLineupKey("B", for: "grace", on: later.id)
        let saved = store.lineup(for: later.id).entries.first { $0.songID == "grace" }
        XCTAssertEqual(saved?.bpm, 70)
        XCTAssertEqual(saved?.key, "B")
        XCTAssertEqual(store.lineup(for: store.thisSunday.id).entries.first { $0.songID == "grace" }, sundayGrace, "This Sunday's setlist is left alone")
        XCTAssertEqual(store.song("grace"), library, "the song in the library keeps its own key and tempo")
    }

    /// Intent (PRD 6.1 C "Who sees a change"): a leader's "For the team" key on a setlist song's chart sets this Sunday's key and leaves the song's own key alone.
    func testALeadersTeamKeyFromTheChartSetsTheLineupKey() {
        let (store, _) = makeStore()
        store.update("grace") { $0.key = "D" }
        store.setLineupKey("A", for: "grace", on: store.thisSunday.id)
        XCTAssertEqual(store.lineup(for: store.thisSunday.id).entries.first { $0.songID == "grace" }?.key, "A")
        XCTAssertEqual(store.lineup.first { $0.id == "grace" }?.key, "A")
        XCTAssertNil(store.prefs("grace").key, "the leader's own key gives way to the team's")
        XCTAssertEqual(store.song("grace")?.key, "G", "the song in the library keeps its own key")
        store.setLineupKey("G", for: "grace", on: store.thisSunday.id)
        XCTAssertNil(store.lineup(for: store.thisSunday.id).entries.first { $0.songID == "grace" }?.key, "the song's own key needs no override")
    }

    /// Intent (PLS-61: drag songs to reorder, within a set and into another set): the drop rewrites the one saved list.
    func testDroppingASongReordersItWithinAndAcrossSets() {
        func make() -> Lineup {
            Lineup(entries: [LineupEntry(songID: "a"), LineupEntry(songID: "b"), LineupEntry(songID: "c", set: 1), LineupEntry(songID: "d", set: 1)])
        }
        var l = make()
        l.move("b", toSet: 0, of: 2, before: "a")
        XCTAssertEqual(l.entries(inSet: 0, of: 2).map(\.songID), ["b", "a"])
        l = make()
        l.move("a", toSet: 1, of: 2, before: "d")
        XCTAssertEqual(l.entries(inSet: 1, of: 2).map(\.songID), ["c", "a", "d"])
        XCTAssertEqual(l.entries(inSet: 0, of: 2).map(\.songID), ["b"])
        l = make()
        l.move("a", toSet: 1, of: 2, before: nil)
        XCTAssertEqual(l.entries(inSet: 1, of: 2).map(\.songID), ["c", "d", "a"])
        XCTAssertEqual(l.entries.first { $0.songID == "a" }?.set, 1)
        l = make()
        l.move("c", toSet: 0, of: 2, before: nil)
        XCTAssertEqual(l.entries(inSet: 0, of: 2).map(\.songID), ["a", "b", "c"])
        XCTAssertNil(l.entries.first { $0.songID == "c" }?.set, "the first set is stored as nil")
        l = make()
        l.move("a", toSet: 0, of: 2, before: "a")
        XCTAssertEqual(l, make(), "dropping a song on itself changes nothing")
        XCTAssertEqual(make().place(of: "d", of: 2).map { [$0.index, $0.count] }, [1, 2])
    }
}
