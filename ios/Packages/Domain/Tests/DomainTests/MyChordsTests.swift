import ChordKit
import Testing

@testable import Domain

/// Intent: "picking Use mine keeps the chord marks and added chords they had on their own version", and what the person marked meanwhile on
/// another device, which matching could not have made, is theirs too and is never undone.
@Suite struct MyChordsTests {
    private static let song = Song(
        id: "s", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[D]Holy holy\n[G]Lord God\n[D]Holy holy")
    private static let onD = mark("D", line: 0, "Holy holy", .play("Dsus4"))
    private static let onG = mark("G", line: 1, "Lord God", .strike)
    private static let em = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 5, chord: "Em", word: "holy")

    private static func mark(_ chord: String, line: Int, _ word: String, _ kind: ChordMarkKind) -> ChordMark {
        ChordMark(anchor: InkAnchor(section: 0, line: line, segment: 0), chord: chord, word: word, kind: kind)
    }

    /// One thing the other version, or the person on another device, did to the marks and added chords while the person's version was away.
    struct Meanwhile: CustomTestStringConvertible {
        let testDescription: String
        let now: MyChords
        let expected: MyChords
    }

    static let meanwhile = [
        Meanwhile(testDescription: "nothing", now: MyChords(marks: [onD, onG], added: [em]), expected: MyChords(marks: [onD, onG], added: [em])),
        Meanwhile(testDescription: "matching dropped the lot", now: MyChords(), expected: MyChords(marks: [onD, onG], added: [em])),
        Meanwhile(
            testDescription: "matching moved a mark to another line", now: MyChords(marks: [mark("G", line: 2, "Lord God", .strike)]),
            expected: MyChords(marks: [onD, onG], added: [em])),
        Meanwhile(
            testDescription: "another chord marked", now: MyChords(marks: [onG, mark("D", line: 2, "Holy holy", .hide)]),
            expected: MyChords(marks: [mark("D", line: 2, "Holy holy", .hide), onD, onG], added: [em])),
        Meanwhile(
            testDescription: "the same chord marked otherwise", now: MyChords(marks: [mark("D", line: 0, "Holy holy", .hide), onG], added: [em]),
            expected: MyChords(marks: [mark("D", line: 0, "Holy holy", .hide), onG], added: [em])),
        Meanwhile(
            testDescription: "another chord added over the same word",
            now: MyChords(marks: [onD, onG], added: [AddedChord(sectionIndex: 0, lineIndex: 0, offset: 5, chord: "Bm", word: "holy")]),
            expected: MyChords(marks: [onD, onG], added: [AddedChord(sectionIndex: 0, lineIndex: 0, offset: 5, chord: "Bm", word: "holy")])),
    ]

    /// Read as the store leaves it: it matches the song's marks and added chords to the chart right after.
    @Test(arguments: meanwhile) func theChordsOfMyVersionComeBackAndNewerOnesStay(_ meanwhile: Meanwhile) {
        let sections = Self.song.chart.sections
        var prefs = SongPrefs(marks: meanwhile.now.marks, addedChords: meanwhile.now.added)
        prefs.takeBack(MyChords(marks: [Self.onD, Self.onG], added: [Self.em]), on: sections)
        let (kept, dropped) = ChordMarks.reconcile(prefs.marks ?? [], with: sections)
        #expect(kept == meanwhile.expected.marks)
        #expect(dropped.isEmpty)
        #expect(AddedChords.reconcile(prefs.addedChords ?? [], with: sections) == meanwhile.expected.added)
    }

    @Test func onlyWhatCameBackIsSent() {
        var prefs = SongPrefs(marks: [Self.onG], addedChords: [Self.em])
        prefs.takeBack(MyChords(marks: [Self.onD, Self.onG], added: [Self.em]), on: Self.song.chart.sections)
        #expect(prefs.isUnsent(.marks))
        #expect(!prefs.isUnsent(.addedChords), "the server holds it already")
    }

    @Test func theNoticeOfAMarkThatCameBackGoes() {
        var prefs = SongPrefs(marks: [Self.onD], markNotice: "Your mark on D was removed: the team changed it to A.")
        prefs.takeBack(MyChords(), on: Self.song.chart.sections)
        #expect(prefs.markNotice != nil, "no mark was on my version, so the line is about something else")
        prefs.takeBack(MyChords(marks: [Self.onD]), on: Self.song.chart.sections)
        #expect(prefs.markNotice == nil)
    }
}
