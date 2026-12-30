// a song's printed credits and its chart's own credit lines say the same, whichever of the two a song came with: a Songbook hymn, a
// combined song, a file with several writer lines or more than a number in its number line; an older chart put back; the editor's fields, what
// a changed field leaves alone and the short name lists show

import Foundation
import Testing

@testable import ChordKit
@testable import Domain
@testable import StarterSongs

/// Intent (docs/PRD.md, section 8 rule 2, which build plan rule R31 proves): "A song keeps its title, writers, copyright line and CCLI song
/// number." A save sends the chart and one writers, one copyright and one number field, so a credit the chart does not name is lost to the
/// group's other phones. The credit lines below are the Songbook's own, or made up for songs a church could type; expected text is typed.
struct SongCreditsTests {
    private static let chart = "{title: Holy}\n\n[D]Holy is the [G]Lord\n"

    private static func song(_ credits: [String], artist: String = "", chart: String = chart) -> Song {
        Song(id: "typed-holy", title: "Holy", artist: artist, key: "D", time: "4/4", bpm: 72, credits: credits, chordPro: chart)
    }

    // MARK: The chart names what is printed

    struct Printed: Sendable, CustomTestStringConvertible {
        var name: String
        var credits: [String]
        var artist: String?
        var copyright: String?
        var ccli: String?
        var testDescription: String { name }
    }

    @Test(arguments: [
        Printed(
            name: "a Songbook hymn", credits: ["Words: Edward Perronet (1779) · Music: CORONATION, Oliver Holden (1793)", "Public domain · Songbook"],
            artist: "Words: Edward Perronet (1779) · Music: CORONATION, Oliver Holden (1793)", copyright: "Public domain · Songbook"),
        Printed(
            name: "an openly licensed song",
            credits: [
                "Words and music: C. Michael Pilato (2016)", "“Home” · CC BY 3.0 · https://creativecommons.org/licenses/by/3.0/",
                "Chart adapted for PraiseLineup · Songbook",
            ],
            artist: "Words and music: C. Michael Pilato (2016)",
            copyright: "“Home” · CC BY 3.0 · https://creativecommons.org/licenses/by/3.0/ | Chart adapted for PraiseLineup · Songbook"),
        Printed(
            name: "a combined song",
            credits: [
                "Combined from Amazing Grace and Holy", "John Newton", "Public domain", "CCLI Song #22025", "Jane Writer", "© 2024 Example Music",
                "CCLI Song #1234567",
            ],
            artist: "John Newton · Jane Writer",
            copyright: "Public domain | © 2024 Example Music | CCLI Song #1234567", ccli: "22025"),
        Printed(
            name: "a number with spaces", credits: ["Jane Writer", "© 2024 Example Music", "CCLI Song #7014 123"], artist: "Jane Writer",
            copyright: "© 2024 Example Music", ccli: "7014123"),
        Printed(
            name: "a number line that says more", credits: ["Jane Writer", "© 2024 Example Music", "CCLI Song #22025 / Licence 99"], artist: "Jane Writer",
            copyright: "© 2024 Example Music | CCLI Song #22025 / Licence 99"),
        Printed(
            name: "a church's own licence", credits: ["Jane Writer", "Public domain", "CCLI Licence 1234567"], artist: "Jane Writer",
            copyright: "Public domain"),
        Printed(name: "no copyright line on the server", credits: ["Jane Writer", "Copyright not stated"], artist: "Jane Writer"),
    ])
    func theChartNamesEveryPrintedCredit(_ printed: Printed) {
        let meta = Self.song(printed.credits).chart.meta
        #expect(meta["artist"] == printed.artist)
        #expect(meta["copyright"] == printed.copyright)
        #expect(meta["ccli"] == printed.ccli)
    }

    /// `Store.combined` says first what the song was made from. That names no writer, so it is printed and never in the chart or the editor.
    @Test func whatASongWasCombinedFromIsPrintedAndIsNoWriter() {
        var song = Self.song(["Combined from One and Two", "Jane Writer", "Public domain"])
        #expect(song.credits == ["Combined from One and Two", "Jane Writer", "Public domain"])
        #expect(SongEditorDraft(song: song).writers == "Jane Writer")
        song.chordPro = "{title: Holy}\n{artist: John Poet}\n\n[D]Holy older\n"
        #expect(song.credits == ["Combined from One and Two", "John Poet", "Public domain"])
        #expect(song.chart.meta["artist"] == "John Poet")
    }

    /// A file can say more than the number in its `{ccli}` line. The number is its first run of digits, however they are parted.
    @Test(arguments: [
        ("22025 / Licence 99", "22025"), ("7014 123", "7014123"), ("7014-123, CCLI 99", "7014123"), ("CCLI Song # 22025", "22025"), ("none", nil),
    ])
    func aChartsNumberIsItsFirstRunOfDigits(_ written: String, _ number: String?) {
        let song = Self.song(["Jane Writer"], chart: "{title: Holy}\n{ccli: \(written)}\n\n[D]Holy\n")
        #expect(song.chart.meta["ccli"] == number)
        #expect(song.credits == ["Jane Writer"] + (number.map { ["CCLI Song #\($0)"] } ?? []))
    }

    @Test func aSongMadeAgainFromItsOwnCreditsAndChartIsTheSame() {
        for song in StarterLibrary.songs + SampleGroup.songs {
            let again = Self.song(song.credits, chart: song.chordPro)
            #expect(again.credits == song.credits && again.chordPro == song.chordPro, "\(song.id)")
        }
    }

    /// The Songbook's lines are written by hand, line breaks too: they print as `StarterLibrary.json` has them.
    @Test func theSongbooksLinesPrintAsWritten() throws {
        struct Entry: Decodable { var id: String, credits: [String] }
        let json = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/StarterSongs/StarterLibrary.json")
        let written = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: json))
        #expect(written.count == StarterLibrary.songs.count && !written.isEmpty)
        for (entry, song) in zip(written, StarterLibrary.songs) { #expect(song.credits == entry.credits, "\(entry.id)") }
    }

    // MARK: What the server leaves out comes back from the chart

    /// The server keeps one writers field: older versions of the app sent it the lyricist of a song that names both.
    @Test func aWriterOnlyTheChartNamesIsPrintedAgain() {
        let chart = "{title: Holy}\n{composer: Jane Writer}\n{lyricist: John Poet}\n{copyright: © 2024 Example Music}\n\n[D]Holy\n"
        let back = Self.song(["John Poet", "© 2024 Example Music"], chart: chart)
        #expect(back.credits == ["Music: Jane Writer", "Words: John Poet", "© 2024 Example Music"])
        #expect(back.chordPro == chart, "a chart that names every writer is left as it was")
    }

    /// Older versions of the app sent the last credit line of a song with no copyright line in that field.
    @Test func aWriterSentAsTheCopyrightLineIsPrintedOnce() {
        #expect(Self.song(["Jane Writer", "Jane Writer"], chart: "{title: Holy}\n{artist: Jane Writer}\n\n[D]Holy\n").credits == ["Jane Writer"])
    }

    // MARK: Several lines of one kind

    /// ChordPro lets a file name several writers, one line each, and write any of them as `{meta: ...}`.
    @Test func everyWriterAndCopyrightLineOfAChartIsRead() {
        let meta = ChordPro.parse(
            """
            {title: Holy}
            {artist: Jane Writer}
            {artist: John Poet}
            {meta: composer Ann Tune}
            {copyright: © 2024 Example Music}
            {copyright: © 2023 Second House}
            {artist: Jane Writer}
            {lyricist: }
            [D]Holy
            """
        ).meta
        #expect(meta["artist"] == "Jane Writer, John Poet")
        #expect(meta["composer"] == "Ann Tune")
        #expect(meta["copyright"] == "© 2024 Example Music | © 2023 Second House")
        #expect(meta["lyricist"] == nil, "a line with nothing after its name names nobody")
    }

    /// Every song is settled from its chart's credit lines alone, and saved from the chart as `parse` reads it, so the two read the same.
    @Test func theCreditLinesReadTheSameAloneAsInTheWholeChart() {
        let odd = [
            "{Artist:Jane Writer}\r\n{COPYRIGHT : © 2024 Example Music}\r\n[D]Holy", " { artist : Jane Writer } \n[D]Holy",
            "{meta: ARTIST Jane Writer}\n[D]Holy", "{ meta : ccli 7014 123 }\n[D]Holy", "{artist}\n{composer:}\n[D]Holy",
            "[D]Holy {artist: Jane Writer}", "{artist: Jane Writer", "{comment: artist}\n[D]Holy",
            "{start_of_tab}\n{artist: Jane Writer}\ne|--0--|\n{end_of_tab}\n[D]Holy", "# {artist: Jane Writer}\n[D]Holy", "{artist: {Jane} Writer}\n[D]Holy",
            "[D]Holy\n\n{lyricist: John Poet}", "{artist: Jane Writer}\n{artist: John Poet}\n{artist: Jane Writer}", "",
            "{title: Holy}\r{artist: Jane Writer}\u{2028}{copyright: © 2024 Example Music}\u{85}{ccli: 7014123}\u{B}[D]Holy",
            "\u{A0}{\u{A0}artist\u{A0}: Jane Writer}\n[D]Holy", "{{artist: Jane Writer}\n[D]Holy {artist: John Poet}\n[D]Holy",
        ]
        for text in odd + (StarterLibrary.songs + SampleGroup.songs).map(\.chordPro) {
            #expect(ChordPro.credits(in: text) == ChartCredits(meta: ChordPro.parse(text).meta), "\(text.prefix(80))")
        }
    }

    // MARK: A chart put back or edited

    /// Restoring an older version sets the older chart on today's song (`SyncEngine.serverRevisions`).
    @Test func anOlderChartNamesItsOwnWritersAndKeepsTheCreditsItLacks() {
        var song = Self.song(["Jane Writer", "© 2024 Example Music", "CCLI Song #1234567"])
        song.chordPro = "{title: Holy}\n{artist: John Poet}\n\n[D]Holy older\n"
        #expect(song.credits == ["John Poet", "© 2024 Example Music", "CCLI Song #1234567"])
        #expect(song.chart.meta["copyright"] == "© 2024 Example Music")
        #expect(song.chart.meta["ccli"] == "1234567")
        #expect(song.chordPro.hasSuffix("\n\n[D]Holy older\n"), "the older chart's own lines stay")
    }

    @Test func aChordEditedInTheChartLeavesItsCreditsAlone() {
        var song = Self.song(["Jane Writer", "© 2024 Example Music", "© 2023 Second House"])
        let before = song.credits
        song.chordPro = song.chordPro.replacingOccurrences(of: "[G]Lord", with: "[Em]Lord")
        #expect(song.credits == before)
    }

    // MARK: The editor

    /// A copy of a Songbook hymn, as `Store.addGroupCopy` makes one.
    private var hymnCopy: Song {
        var copy = Self.song(
            ["Words: Edward Perronet (1779) · Music: CORONATION, Oliver Holden (1793)", "Public domain · Songbook"], artist: "Edward Perronet")
        copy.starter = false
        return copy
    }

    @Test func theEditorShowsEveryCreditOfASongbookCopy() {
        let draft = SongEditorDraft(song: hymnCopy)
        #expect(draft.writers == "Words: Edward Perronet (1779) · Music: CORONATION, Oliver Holden (1793)")
        #expect(draft.copyright == "Public domain · Songbook")
    }

    @Test func aNewTitleLeavesTheCreditsAndTheShortNameAlone() {
        let song = hymnCopy
        var draft = SongEditorDraft(song: song)
        draft.title = "All Hail the Power"
        let saved = draft.song(existing: song, id: song.id)
        #expect(saved.title == "All Hail the Power")
        #expect(saved.credits == song.credits)
        #expect(saved.artist == "Edward Perronet", "lists name the song by its first writer")
    }

    /// Lists keep a song's short name while the changed writers still hold it, as whole words.
    @Test(arguments: [
        ("John Newto", "Music: John Newton · Words: Jane Writer", "Music: John Newton · Words: Jane Writer"),
        ("Ann", "Music: Ann-Marie Tune · Words: Jane Writer", "Music: Ann-Marie Tune · Words: Jane Writer"),
        ("Edward Perronet", "Words: Edward Perronet (1779)", "Edward Perronet"),
        ("John Newton", "Music: John Newtons · Words: John Newton", "John Newton"),
    ])
    func theShortNameStaysWhileTheWritersHoldItAsWholeWords(_ name: String, _ typed: String, _ artist: String) {
        let song = Self.song(["Music: \(name)", "Words: Jane"], artist: name)
        var draft = SongEditorDraft(song: song)
        draft.writers = typed
        #expect(draft.song(existing: song, id: song.id).artist == artist)
    }

    @Test func changedWritersLeaveTheCopyrightLineAndTheNumber() {
        let song = Self.song(["Jane Writer", "© 2024 Example Music", "© 2023 Second House", "CCLI Song #1234567", "CCLI Licence 7654321"])
        var draft = SongEditorDraft(song: song)
        draft.writers = "Jane Writer, John Poet"
        let saved = draft.song(existing: song, id: song.id)
        #expect(
            saved.credits == [
                "Jane Writer, John Poet", "© 2024 Example Music | © 2023 Second House", "CCLI Song #1234567", "CCLI Licence 7654321",
            ])
    }

    /// Intent: "A song saved from the song editor with a CCLI song number never prints a church licence number the person did not enter" (every
    /// new song with a number printed "CCLI Licence 1234567", the sample group's own).
    @Test func aSongSavedWithANumberPrintsNoLicenceNobodyEntered() {
        var new = SongEditorDraft()
        new.title = "Holy"
        new.ccli = "22025"
        #expect(new.song(existing: nil, id: "new").credits == ["CCLI Song #22025"])
        let unnumbered = Self.song(["Jane Writer"], artist: "Jane Writer")
        var draft = SongEditorDraft(song: unnumbered)
        draft.ccli = "22025"
        #expect(draft.song(existing: unnumbered, id: "typed-holy").credits == ["Jane Writer", "CCLI Song #22025"])
    }

    @Test func aPastedChartFillsTheWritersFieldWithTheComposerToo() {
        var draft = SongEditorDraft()
        draft.paste("{title: Holy}\n{composer: Jane Writer}\n{lyricist: John Poet}\n{meta: copyright © 2024 Example Music}\n[D]Holy")
        #expect(draft.writers == "Music: Jane Writer · Words: John Poet")
        #expect(draft.copyright == "© 2024 Example Music")
        #expect(draft.text == "[D]Holy", "the directives are lifted out of the chart into the fields")
    }

    /// A song edited after it was imported with a composer and a lyricist keeps both of its own lines.
    @Test func anUnchangedSongKeepsItsComposerAndLyricistLines() {
        let song = Self.song(
            ["Music: Jane Writer", "Words: John Poet"], artist: "Jane Writer",
            chart: "{title: Holy}\n{composer: Jane Writer}\n{lyricist: John Poet}\n\n[D]Holy\n")
        var draft = SongEditorDraft(song: song)
        draft.bpm = 90
        let saved = draft.song(existing: song, id: song.id)
        #expect(saved.credits == ["Music: Jane Writer", "Words: John Poet"])
        #expect(saved.chart.meta["composer"] == "Jane Writer")
        #expect(saved.chart.meta["lyricist"] == "John Poet")
    }
}
