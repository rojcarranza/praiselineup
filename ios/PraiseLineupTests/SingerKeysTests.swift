// Moved from ios/README.md, where this suite was described (README line 99):
//
// the player rendered offline (key and tempo change while playing, the loop never goes quiet), the feed rules, the
// import against the church's SongSelect folder read in place (the folder read several files at once giving each file
// as it reads alone, counted in order; `PL_WORSHIP_CHORDS` overrides its path; skipped where it is absent;
// `RealSheets.swift` reads each real sheet and folder once per test run and shares the reading, so the suite stays
// fast), the song editor (PRD 7.5's Amazing Grace pasted and saved, every imported SongSelect song through the editor
// and back with every chord where it was, over the same folder; a credit a song has cannot be cleared, and one it
// came without is not asked for; `EditorMinorKeysTests`: the Key menu's 24 keys with the song's mode first, the
// Original key menu in the song's mode, a minor key and recording key saved and read back as minor, the recording and
// singers' keys following the song to the other mode, and a recording key saved earlier as a major name read as
// minor), the lineup (built, reordered, published; a lineup tempo or key leaves the song's own alone), singers' keys
// (`SingerKeysTests`: the `{x_singer_key}` lines read, written and left alone by a transpose, kept through the song
// editor, pasted ChordPro and the server's song body, a minor song's keys, the date's leader and the short names)

import XCTest
@testable import PraiseLineup

/// Intent (PLS-328, the captain's pick from the market research): "Keys saved per singer. A song keeps "Anna: G, Ruth: B♭"; the setlist
/// editor offers that key when the person leads." The keys live in the chart, beside the original key, so they travel with the song.
final class SingerKeysTests: XCTestCase {
    /// Amazing Grace as a leader keeps it, with Anna's and Ruth's keys.
    private static let chart = """
    {title: Amazing Grace}
    {artist: John Newton}
    {key: G}
    {x_singer_key: Anna Visser: G}
    {x_singer_key: Ruth Jansen: Bb}
    {tempo: 72}
    {time: 3/4}

    {start_of_verse: Verse 1}
    A[G]mazing [G7]grace, how [C]sweet the [G]sound
    That [G]saved a [Em]wretch like [D]me!
    {end_of_verse}
    """

    private func song(_ chordPro: String = chart, key: String = "G") -> Song {
        Song(id: "grace-typed", title: "Amazing Grace", artist: "John Newton", key: key, time: "3/4", bpm: 72, credits: ["John Newton", "Public domain"], chordPro: chordPro)
    }

    func testAChartKeepsOneKeyForEachSinger() {
        let s = song()
        XCTAssertEqual(s.singerKeys, [SingerKey(name: "Anna Visser", key: "G"), SingerKey(name: "Ruth Jansen", key: "B♭")])
        XCTAssertEqual(s.singerKey(for: "ruth jansen ")?.key, "B♭", "a name matches whatever its case and spacing")
        XCTAssertNil(s.singerKey(for: "Esther de Vries"))
        XCTAssertNil(s.singerKey(for: nil))
        // A later line for the same singer replaces the first; a line with no name or no key is skipped.
        let later = song(Self.chart.replacingOccurrences(of: "{tempo: 72}", with: "{x_singer_key: Anna Visser: A}\n{x_singer_key: Gm}\n{x_singer_key: Esther: H}\n{tempo: 72}"))
        XCTAssertEqual(later.singerKeys, [SingerKey(name: "Ruth Jansen", key: "B♭"), SingerKey(name: "Anna Visser", key: "A")])
        // The directive is not a chart line, and the chart's own key is untouched.
        XCTAssertEqual(s.chart.sections.count, 1)
        XCTAssertEqual(s.chart.key, "G")
    }

    func testWritingAndMovingTheChartKeepsEachSingersKey() {
        let chart = ChordPro.parse(Self.chart)
        let written = ChordPro.write(chart)
        XCTAssertTrue(written.contains("{x_singer_key: Ruth Jansen: Bb}"), written)
        XCTAssertEqual(ChordPro.parse(written).singerKeys, chart.singerKeys)
        // A setlist in A moves every chord; a singer's key is where they sing, so it stays.
        let moved = ChordPro.transposed(chart, by: Transposition(from: KeyNames.note("G"), to: KeyNames.note("A")))
        XCTAssertEqual(moved.singerKeys, chart.singerKeys)
    }

    func testTheEditorShowsTheKeysAsFieldsAndSavesWhatTheLeaderSets() {
        var draft = SongEditorDraft(song: song())
        XCTAssertEqual(draft.singerKeys.map(\.name), ["Anna Visser", "Ruth Jansen"])
        XCTAssertFalse(draft.text.contains("x_singer_key"), "the chart field shows the chart, not the singers' lines")
        draft.setSingerKey("Anna Visser", to: "A")
        draft.setSingerKey("Esther de Vries", to: "E♭")
        draft.removeSingerKey("Ruth Jansen")
        let saved = draft.song(existing: song(), id: "grace-typed")
        XCTAssertEqual(saved.singerKeys, [SingerKey(name: "Anna Visser", key: "A"), SingerKey(name: "Esther de Vries", key: "E♭")])
        XCTAssertTrue(saved.chordPro.contains("{x_singer_key: Esther de Vries: Eb}"), saved.chordPro)
        XCTAssertEqual(saved.key, "G", "the song keeps its own key")
        XCTAssertEqual(saved.chart.sections, song().chart.sections, "the chart is saved as it was")
        XCTAssertNotEqual(draft, SongEditorDraft(song: song()), "a changed singer's key is an unsaved change")
    }

    func testPastedChordProFillsTheKeysAndATypedLineAddsANewSinger() {
        var draft = SongEditorDraft()
        draft.paste(Self.chart)
        XCTAssertEqual(draft.singerKeys.map(\.key), ["G", "B♭"])
        // Typed into the chart, a line adds a singer who has no key yet and leaves a set key alone.
        draft.setSingerKey("Anna Visser", to: "A")
        draft.text += "\n{x_singer_key: Anna Visser: C}\n{x_singer_key: Esther de Vries: D}"
        draft.textChanged()
        XCTAssertEqual(draft.singerKeys, [SingerKey(name: "Anna Visser", key: "A"), SingerKey(name: "Ruth Jansen", key: "B♭"),
                                          SingerKey(name: "Esther de Vries", key: "D")])
        XCTAssertFalse(draft.song(existing: nil, id: "x").chordPro.contains("Anna Visser: C"), "the typed line goes on save; the field's key stays")
    }

    func testASingerRemovedAfterTheirLineWasTypedStaysRemoved() {
        var draft = SongEditorDraft(song: song())
        draft.text += "\n{x_singer_key: Esther de Vries: D}"
        draft.textChanged()
        XCTAssertTrue(draft.singerKeys.contains { $0.isFor("Esther de Vries") })
        draft.removeSingerKey("Esther de Vries")
        draft.text += "\n[G]Amazing grace"
        draft.textChanged()
        XCTAssertFalse(draft.singerKeys.contains { $0.isFor("Esther de Vries") }, "the typed line is read once")
        XCTAssertFalse(draft.song(existing: song(), id: "grace-typed").chordPro.contains("Esther de Vries"))
    }

    func testASongInAMinorKeyOffersMinorKeysForItsSingers() {
        var draft = SongEditorDraft(song: song("{title: Wayfaring Stranger}\n{key: Em}\n\n[Em]I'm a poor wayfaring [Am]stranger", key: "Em"))
        XCTAssertEqual(draft.singerKeyOptions.first, "Cm")
        draft.setSingerKey("Ruth Jansen", to: "Gm")
        XCTAssertTrue(draft.song(existing: nil, id: "x").chordPro.contains("{x_singer_key: Ruth Jansen: Gm}"))
        XCTAssertEqual(draft.song(existing: nil, id: "x").singerKeys.first?.key, "Gm")
    }

    /// A singer's key is offered in the song's own mode, so a tap in the setlist never labels a major chart minor or the other way round.
    func testASingersKeyFollowsTheSongsMode() {
        let major = song(Self.chart.replacingOccurrences(of: "{x_singer_key: Anna Visser: G}", with: "{x_singer_key: Anna Visser: Bm}"))
        XCTAssertEqual(major.singerKey(for: "Anna Visser")?.key, "B")
        let minor = song("{title: Wayfaring Stranger}\n{key: Em}\n{x_singer_key: Anna Visser: A}\n\n[Em]I'm a poor wayfaring [Am]stranger", key: "Em")
        XCTAssertEqual(minor.singerKey(for: "Anna Visser")?.key, "Am")
        var draft = SongEditorDraft(song: song())
        draft.setSingerKey("Anna Visser", to: "A")
        draft.key = "Em"
        let saved = draft.song(existing: song(), id: "grace-typed")
        XCTAssertTrue(saved.chordPro.contains("{x_singer_key: Anna Visser: Am}"), saved.chordPro)
        XCTAssertEqual(saved.singerKey(for: "Anna Visser")?.key, "Am")
    }

    func testTheDatesLeaderLeadsAndABandsVocalistLeadsWhereNoOneIs() {
        let sunday = SampleChurch.schedule[0]
        XCTAssertEqual(sunday.lead, "Anna Visser")
        let gig = Service(id: "g1", date: sunday.date, assignments: ["Vocals": "Ruth Jansen", "Guitar": "Anna Visser"], kind: .gig)
        XCTAssertEqual(gig.lead, "Ruth Jansen")
        XCTAssertNil(Service(id: "g2", date: sunday.date, assignments: ["Drums": "Ruth Jansen"]).lead)
    }

    func testTheShortNameIsTheFirstNameUnlessTwoSingersShareIt() {
        let keys = [SingerKey(name: "Anna Visser", key: "G"), SingerKey(name: "Ruth Jansen", key: "B♭"), SingerKey(name: "Anna de Boer", key: "A")]
        XCTAssertEqual(keys[1].shortName(among: keys), "Ruth")
        XCTAssertEqual(keys[0].shortName(among: keys), "Anna Visser")
        XCTAssertEqual(keys[0].shortName(among: Array(keys.prefix(2))), "Anna")
    }

    /// The server keeps a song's chart as sent, so the keys reach every device of the group with no change on the server.
    func testTheKeysTravelInTheChartTheServerKeeps() {
        let state = ChurchState()
        let body = state.songBody(song(), baseVersion: nil)
        let answer = SongDTO(id: UUID(), starter: false, title: body.title, artist: body.artist ?? "", writers: body.writers ?? "", copyright: body.copyright,
                             publisher: "", ccliSongNumber: nil, chordpro: body.chordpro, key: body.key, tempo: body.tempo, timeSignature: body.timeSignature ?? "4/4",
                             stageNote: "", feel: "", countIn: true, archived: false, version: 1, deletedAt: nil)
        XCTAssertEqual(state.song(from: answer).singerKeys, song().singerKeys)
    }
}
