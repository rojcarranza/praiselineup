// every form of song the app reads, made up from a fixed seed (SongForms): opened, saved without a change and read back; moved to every key
// and back, straight and through a date's key; its notes, drawings and marks after a save; its text cut short. The same songs as files are
// in `proofs/cases/app/Sources/SongFileCases`

import ChordKit
import Domain
import SongForms
import Testing

/// Intent: "every form a song can take is opened, saved without a change and read back, and nothing differs: each header line, bracketed chord,
/// key name, note, drawing and credit"; "each song is also moved to every key and back"; a sample cut short is refused "or keeps every word it
/// read" (the owner's approved plan after a song's subtitle, bracketed chords and note names were lost one by one).
struct SongRoundTripTests {
    private static let forms = SongForm.all()

    private func expectNone(_ faults: [String], sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(faults.isEmpty, "\(faults.count) faults, first: \(faults.prefix(12).joined(separator: "\n"))", sourceLocation: sourceLocation)
    }

    /// The other tests say nothing of a header line, key name or chord kind no song has.
    @Test func everyHeaderLineKeyNameAndChordKindIsInASong() {
        let headers = Set(Self.forms.flatMap(\.headers).map(\.name))
        #expect(headers.isSuperset(of: ["title", "subtitle", "artist", "composer", "lyricist", "copyright", "ccli", "key", "original_key", "tempo", "time"]))
        #expect(headers == Set(ChordPro.metaDirectives.values))
        #expect(Set(Self.forms.map(\.key)).isSuperset(of: ["C", "D♭", "Db", "C#", "F♯", "Gb", "Bm", "C♯m", "Dbm", "Ebm"]))
        let chords = Set(Self.forms.flatMap(\.sections).flatMap(\.lines).flatMap(\.chords))
        #expect(chords.contains { $0.hasPrefix("(") } && chords.contains { $0.hasPrefix("/") } && chords.contains("N.C."))
        let missing = ChordKinds.all.map(\.symbol).filter { symbol in !symbol.isEmpty && !chords.contains { $0.contains(symbol) } }
        #expect(missing.isEmpty)
        let sections = Self.forms.flatMap(\.sections)
        #expect(sections.contains { $0.repeatOf != nil && !$0.notes.isEmpty })
        #expect(sections.contains { $0.repeatOf == nil && $0.label == nil })
        #expect(sections.flatMap(\.lines).contains { $0.isBars })
    }

    @Test func aSongOpenedAndSavedWithoutAChangeSaysWhatItSaid() { expectNone(Self.forms.flatMap(SongRoundTrip.saveFaults)) }

    @Test func aSongMovedToAnyKeyAndBackHasItsChordsAndItsNames() { expectNone(Self.forms.flatMap(SongRoundTrip.keyFaults)) }

    @Test func notesDrawingsAndMarksStayWhereTheyWereMade() { expectNone(Self.forms.flatMap(SongRoundTrip.noteFaults)) }

    @Test func aTextCutShortKeepsEveryWordBeforeTheCut() {
        expectNone(
            Self.forms.flatMap {
                SongRoundTrip.cutFaults($0, text: $0.chordPro, named: "ChordPro")
                    + SongRoundTrip.cutFaults($0, text: $0.printed.chordsAboveWords, named: "chords above the words")
            })
    }

    // MARK: What was lost before

    /// Intent: "A song's {subtitle} line is still in its chart after a save from the song editor that did not touch it"; the
    /// same save wrote a recording key and a tempo anew.
    @Test(arguments: [
        ("a subtitle", "{title: Holy}\n{subtitle: Morning hymn}\n{key: D}\n[D]Holy", "{subtitle: Morning hymn}"),
        ("a recording key's own name", "{title: Holy}\n{key: Bbm}\n{original_key: Dbm}\n[Bbm]Holy", "{original_key: Dbm}"),
        ("a tempo that is not a whole number", "{title: Holy}\n{key: D}\n{tempo: 68.5}\n[D]Holy", "{tempo: 68.5}"),
    ])
    func anUnchangedSaveKeeps(_ name: String, _ chart: String, _ line: String) {
        let song = Song(id: "holy", title: "Holy", artist: "", key: ChordPro.parse(chart).meta["key"]!, time: "4/4", bpm: 80, chordPro: chart)
        let saved = SongEditorDraft(song: song).song(existing: song, id: song.id).chordPro
        #expect(saved.components(separatedBy: "\n").contains(line), "\(name): \(saved)")
    }

    /// Intent: the review of the change above, "a {subtitle} or {tempo: 68.5} line typed into the chart box, or on a page taken in, is lost on
    /// save", and "a subtitle typed over an old one saves the old one".
    @Test func aHeaderLineTypedOrReadFromAPageIsSaved() {
        let typed = "{title: Holy}\n{subtitle: Evening hymn}\n{original_key: Db}\n{tempo: 68.5}\n[G]Holy"
        func headers(_ draft: SongEditorDraft, _ existing: Song? = nil) -> [String: String] { draft.song(existing: existing, id: "holy").chart.meta }

        var new = SongEditorDraft()
        new.text = typed
        new.textChanged()
        #expect(headers(new)["subtitle"] == "Evening hymn" && headers(new)["original_key"] == "Db" && headers(new)["tempo"] == "68.5")

        let chart = "{title: Holy}\n{subtitle: Morning hymn}\n{key: G}\n[G]Holy"
        let song = Song(id: "holy", title: "Holy", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: chart)
        var opened = SongEditorDraft(song: song)
        opened.text = "{subtitle: Evening hymn}\n" + opened.text
        opened.textChanged()
        #expect(headers(opened, song)["subtitle"] == "Evening hymn")

        var page = SongEditorDraft()
        page.text = "https://chords.example/holy"
        page.fill(
            from: Song(id: "page", title: "Holy", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: typed), replacing: "https://chords.example/holy")
        #expect(headers(page)["subtitle"] == "Evening hymn" && headers(page)["original_key"] == "Db" && headers(page)["tempo"] == "68.5")
    }

    /// Intent: the same review: after a tempo is saved for the team, which leaves the chart alone, an editor save writes the song's tempo, not the
    /// chart's old line; and "a song a PDF gave {tempo: 68.5}, then set to 80 in the editor" saves 80.
    @Test func aLineTheSongNoLongerFollowsIsWrittenAnew() {
        let chart = "{title: Holy}\n{key: G}\n{tempo: 72}\n{time: 3/4}\n[G]Holy"
        let song = Song(id: "holy", title: "Holy", artist: "", key: "A", time: "4/4", bpm: 90, chordPro: chart)
        let meta = SongEditorDraft(song: song).song(existing: song, id: song.id).chart.meta
        #expect(meta["tempo"] == "90" && meta["time"] == "4/4" && meta["key"] == "A")

        // A PDF's 68.5 is a song at 68.
        let printed = Song(
            id: "holy", title: "Holy", artist: "", key: "G", time: "4/4", bpm: 68, chordPro: "{title: Holy}\n{key: G}\n{tempo: 68.5}\n[G]Holy")
        var draft = SongEditorDraft(song: printed)
        #expect(draft.song(existing: printed, id: printed.id).chart.meta["tempo"] == "68.5")
        draft.bpm = 80
        #expect(draft.song(existing: printed, id: printed.id).chart.meta["tempo"] == "80")
    }

    /// Intent: the same review: an openly licensed song shared as text from a date names its chords as charts do, "D#/G", not "D#/F##".
    @Test func aSharedTextHasPlainChordNames() {
        let chart = "{title: Holy}\n{key: G}\n[E/G#]Holy, [(D)]holy [N.C.]still"
        let song = Song(id: "holy", title: "Holy", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: chart)
        #expect(song.played(in: "F♯").sharedText.contains("[D#/G]Holy, [(C#)]holy [N.C.]still"))
    }

    /// A chord moves whole: its brackets, its bass and an altered note after its root, and to the name its own key gives it.
    @Test(arguments: [
        ("(D/F#)", "G", "A", "(E/G#)"), ("C#b5", "D", "E", "D#(b5)"), ("N.C.", "G", "A", "N.C."), ("E/G#", "G", "F#", "D#/F##"),
    ])
    func aChordMovesWhole(_ chord: String, _ from: String, _ to: String, _ moved: String) {
        #expect(ChordPro.transposed(chord: chord, by: Transposition(playing: from, in: to)) == moved)
    }
}
