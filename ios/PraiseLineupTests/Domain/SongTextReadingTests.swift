// the song editor's one chart box: chords above the words, ChordPro and a mix all read, a lone web address is not a song, and Beats per
// chord is derived from the text (`SongTextReadingTests`)

import Testing

@testable import PraiseLineup

/// Intent (PLS-1190's plan, model rule 2 and "Beats per chord shows only when the text holds only bracket chords"): a chord sheet typed
/// into the editor is never saved with its chords read as words, whichever notation the text is in; the plan's question 2 answer says a
/// lone web address is not a chord sheet. The sheets are public domain hymns laid out as chord sheets lay them out.
struct SongTextReadingTests {
    static let aboveWords = """
        Verse 1
        G       G7         C         G
        Amazing grace, how sweet the sound
        G            Em          D
        That saved a wretch like me
        """

    static let brackets = """
        {start_of_verse: Verse 1}
        A[G]mazing [G7]grace, how [C]sweet the [G]sound
        That [G]saved a [Em]wretch like [D]me
        {end_of_verse}
        """

    /// Verse in brackets, then a verse laid out with the chords above the words.
    static let mixed = brackets + "\n\n" + aboveWords.replacingOccurrences(of: "Verse 1", with: "Verse 2")

    static let words = "Amazing grace, how sweet the sound\nThat saved a wretch like me"

    @Test(
        "a chord sheet reads the same chords in either notation or a mix",
        arguments: [
            (aboveWords, 7, SongTextReading.Notation.aboveWords), (brackets, 7, .brackets), (mixed, 14, .mixed),
        ])
    func chordsReadInEveryNotation(text: String, chords: Int, notation: SongTextReading.Notation) {
        var draft = SongEditorDraft()
        draft.text = text
        #expect(draft.reading.kind == .chords(count: chords, notation: notation))
        #expect(draft.chart.sections.flatMap(\.lines).flatMap(\.segments).filter { $0.chord != nil }.count == chords)
        draft.title = "Amazing Grace"
        draft.writers = "John Newton"
        draft.copyright = "Public domain"
        let saved = draft.song(existing: nil, id: "typed-amazinggrace")
        #expect(
            saved.chart.sections.flatMap(\.lines).flatMap(\.segments).filter { $0.chord != nil }.count == chords,
            "the saved song keeps every chord as a chord, not as words")
    }

    @Test("the box keeps the text exactly as written")
    func theTextStaysAsWritten() {
        var draft = SongEditorDraft()
        draft.text = Self.aboveWords
        #expect(draft.text == Self.aboveWords)
        #expect(draft.reading.chordPro.contains("[G]Amazing [G7]grace"))
    }

    @Test("words with no chords read as words, and nothing in an empty box")
    func wordsAndEmpty() {
        #expect(SongTextReading.read(Self.words).kind == .wordsOnly)
        #expect(SongTextReading.read("  \n ").kind == .empty)
    }

    @Test(
        "one web address and nothing else is not a chord sheet",
        arguments: ["https://example.org/amazing-grace", "  http://example.org/a?b=c#d\n"])
    func aLoneWebAddress(text: String) {
        var draft = SongEditorDraft()
        draft.text = text
        draft.title = "Amazing Grace"
        draft.writers = "John Newton"
        draft.copyright = "Public domain"
        #expect(draft.reading.kind == .webAddress)
        #expect(draft.hasChart, "the address reads as a line of words")
        #expect(!draft.isComplete, "so Save stays off")
    }

    @Test(
        "a web address among words or chords is still a song",
        arguments: ["See https://example.org for the sheet\n" + words, "ftp://example.org", "example.org"])
    func anAddressBesideWordsIsNotBlocked(text: String) {
        #expect(SongTextReading.read(text).kind != .webAddress)
    }

    @Test("Beats per chord shows for bracket chords only", arguments: [(brackets, true), (aboveWords, false), (mixed, false), (words, false)])
    func beatsPerChordIsDerivedFromTheText(text: String, shows: Bool) {
        var draft = SongEditorDraft()
        draft.text = text
        #expect(draft.reading.holdsOnlyBracketChords == shows)
        #expect(draft.beatsLines.isEmpty != shows)
    }

    @Test("a section label in bracket text turns Beats per chord off: the chart's lines would no longer be the text's lines")
    func aLabelLineHidesBeats() {
        var draft = SongEditorDraft()
        draft.text = "Verse 1\nA[G]mazing [C]grace"
        #expect(draft.reading.kind == .chords(count: 2, notation: .brackets))
        #expect(draft.beatsLines.isEmpty)
    }

    @Test("beats set on bracket text are written into the text and the text stays in brackets")
    func settingBeatsKeepsBracketText() {
        var draft = SongEditorDraft()
        draft.text = Self.brackets
        let first = draft.beatsLines[0]
        draft.setBeats(section: first.section, line: first.line, chord: 0, to: 2)
        #expect(draft.text.contains("{x_beats"), "the beats are written in the line they belong to")
        #expect(draft.beatsLines[0].entered && draft.beatsLines[0].beats[0] == 2, "and the card reads them back on that same line")
        #expect(draft.reading.holdsOnlyBracketChords)
    }

    /// Review finding on PLS-1208: a sheet whose chord line is laid out with tabs read as neither notation, so Beats per chord showed and a beat
    /// written into the text garbled the chart Save keeps.
    @Test("a chord line laid out with tabs reads as chords above the words and keeps Beats per chord off")
    func tabbedChordLines() {
        var draft = SongEditorDraft()
        draft.text = "G\tG7\tC\nAmazing grace, how sweet the sound\n"
        #expect(draft.reading.kind == .chords(count: 3, notation: .aboveWords))
        #expect(draft.beatsLines.isEmpty)
    }

    /// Model rule 7 (typed work is kept), review of PLS-1208: the editor's own Paste, used after the credits were typed, adds the sheet and leaves them.
    @Test("pasting a sheet with no directives keeps the title, writers and copyright line already typed")
    func pastingKeepsTypedCredits() {
        var draft = SongEditorDraft()
        draft.title = "Amazing Grace"
        draft.writers = "John Newton"
        draft.copyright = "Public domain"
        draft.paste(Self.aboveWords)
        #expect((draft.title, draft.writers, draft.copyright) == ("Amazing Grace", "John Newton", "Public domain"))
        #expect(draft.reading.kind == .chords(count: 7, notation: .aboveWords))
    }

    @Test("pasting a sheet laid out above the words fills the title directive and joins the text")
    func pastingEitherNotation() {
        var draft = SongEditorDraft()
        draft.paste("{title: Amazing Grace}\n" + Self.aboveWords)
        #expect(draft.title == "Amazing Grace")
        #expect(draft.reading.kind == .chords(count: 7, notation: .aboveWords))
    }
}
