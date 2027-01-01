import ChordKit
import Testing

@testable import Domain

/// Intent (PRD 6.1 D, the owner's decision on corrected key names, for a singer's saved key): when a leader corrects only the name of a song's
/// key, each singer keeps the chords they played, as a planned date does (`KeyCorrectionTests`).
struct SingerKeyCorrectionTests {
    /// Amazing Grace, whose chords are in G and whose key somebody named C.
    private let misnamed = Song(
        id: "grace", title: "Amazing Grace", artist: "John Newton", key: "C", time: "3/4", bpm: 72,
        chordPro: """
            {key: C}
            {x_singer_key: Anna Visser: C}
            {x_singer_key: Ruth Jansen: D}
            {start_of_verse: Verse 1}
            A[G]mazing [G7]grace, how [C]sweet the [G]sound
            That [G]saved a [Em]wretch like [D]me!
            {end_of_verse}
            """)

    @Test func aCorrectedNameMovesEachSingersKeyByTheSameSteps() {
        var draft = SongEditorDraft(song: misnamed)
        draft.key = "G"
        #expect(draft.keptSingerKeys.map(\.key) == ["G", "A"], "the editor's rows")
        #expect(draft.song(existing: misnamed, id: "grace").singerKeys == [SingerKey(name: "Anna Visser", key: "G"), SingerKey(name: "Ruth Jansen", key: "A")])
    }

    @Test func aKeySetForASingerInTheSameSaveStaysAsItWasSet() {
        var draft = SongEditorDraft(song: misnamed)
        draft.key = "G"
        draft.setSingerKey("Ruth Jansen", to: "E")
        draft.setSingerKey("Esther de Vries", to: "F")
        let saved = draft.song(existing: misnamed, id: "grace").singerKeys
        #expect(
            saved == [
                SingerKey(name: "Anna Visser", key: "G"), SingerKey(name: "Ruth Jansen", key: "E"), SingerKey(name: "Esther de Vries", key: "F"),
            ])
    }

    @Test func theKeyASingerHadPickedAgainAfterTheCorrectionStays() {
        var draft = SongEditorDraft(song: misnamed)
        draft.key = "G"
        let corrected = draft
        draft.setSingerKey("Anna Visser", to: "C")
        #expect(draft != corrected, "the editor hands on only a draft that differs")
        #expect(draft.keptSingerKeys.map(\.key) == ["C", "A"], "the editor's rows")
        #expect(draft.song(existing: misnamed, id: "grace").singerKeys.map(\.key) == ["C", "A"])
    }

    @Test func aKeyChangedWithItsChordsLeavesEachSingerInTheirKey() {
        var draft = SongEditorDraft(song: misnamed)
        draft.key = "D"
        draft.text = draft.text.replacingOccurrences(of: "[C]", with: "[D]").replacingOccurrences(of: "[G]", with: "[A]")
            .replacingOccurrences(of: "[G7]", with: "[A7]").replacingOccurrences(of: "[Em]", with: "[F#m]")
            .replacingOccurrences(of: "like [D]me", with: "like [E]me")
        draft.textChanged()
        #expect(draft.song(existing: misnamed, id: "grace").singerKeys.map(\.key) == ["C", "D"])
    }
}
