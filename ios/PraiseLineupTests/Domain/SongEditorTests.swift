// the song editor (PRD 7.5's Amazing Grace pasted and saved, every imported SongSelect song through the editor and
// back with every chord where it was, over the same folder; a credit a song has cannot be cleared, and one it came
// without is not asked for)

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (captain's plan PRE-9, piece 6 done-when): "pasting the Amazing Grace text from PRD 7.5 and filling the credits saves a
/// song that search finds", and "opening an imported SongSelect song in the editor and saving it keeps every chord where it was".
/// The second runs over the church's SongSelect folder read in place (PL_WORSHIP_CHORDS overrides it; skipped where it is absent)
/// and prints no song text.
@MainActor
final class SongEditorTests: XCTestCase {
    private func makeStore() -> (Store, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-editor-\(UUID().uuidString)")
        return (Store(directory: dir), dir)
    }

    func testPastedAmazingGraceWithCreditsSavesASongSearchFinds() {
        let (store, dir) = makeStore()
        var draft = SongEditorDraft()
        draft.paste(SongEditorDraft.sampleChordPro)
        XCTAssertEqual(draft.title, "Amazing Grace", "the title directive fills the title")
        XCTAssertEqual(draft.writers, "John Newton", "the lyricist directive fills the writers")
        XCTAssertEqual(draft.key, "G")
        XCTAssertEqual(draft.bpm, 72)
        XCTAssertEqual(draft.time, "3/4")
        XCTAssertFalse(draft.text.contains("{title"), "the directives are lifted out of the chart into the fields")
        XCTAssertTrue(draft.text.hasPrefix("{start_of_verse}"), "the chart keeps its own lines")
        XCTAssertFalse(draft.isComplete, "the copyright line is still required")
        draft.copyright = "Public domain"
        XCTAssertTrue(draft.isComplete)

        let id = store.newSongID(ccli: draft.ccli, title: draft.title)
        XCTAssertEqual(id, "typed-amazinggrace")
        store.saveEdited(draft.song(existing: nil, id: id))
        guard let saved = Store(directory: dir).song(id) else { return XCTFail("the song is not in the store after a relaunch") }
        XCTAssertTrue(SongSearch.matches(saved, query: "amazing"), "search by title finds it")
        XCTAssertTrue(SongSearch.matches(saved, query: "Newton"), "search by writer finds it")
        XCTAssertTrue(SongSearch.matches(saved, query: "G"), "search by key finds it")
        XCTAssertFalse(saved.starter, "it is a church song")
        XCTAssertEqual(saved.subtitle, "John Newton · 3/4 · 72 BPM")
        XCTAssertEqual(saved.credits, ["John Newton", "Public domain"])
        let sections = saved.chart.sections
        XCTAssertEqual(sections.count, 1)
        XCTAssertEqual(sections.first?.lines.count, 2)
        XCTAssertEqual(sections.first?.lines[0].segments.compactMap(\.chord), ["G", "G7", "C", "G"])
        XCTAssertEqual(sections.first?.lines[1].segments.compactMap(\.chord), ["G", "Em", "D"])
        XCTAssertEqual(sections.first?.lines[0].lyrics, "Amazing grace, how sweet the sound")
        XCTAssertEqual(saved.chart.meta["key"], "G")
        XCTAssertEqual(store.revisions(of: id).count, 1, "the save is the first revision")
        XCTAssertEqual(store.newSongID(ccli: "", title: "Amazing Grace"), "typed-amazinggrace-2", "a second song of that title gets its own id")
        XCTAssertEqual(store.newSongID(ccli: "22025", title: "Amazing Grace"), "ccli-22025", "a CCLI number names the song")
    }

    /// Intent (PLS-1183's approved plan): after + Verse, + Chorus or + Bridge the caret waits on the new section's empty line. A chord sheet
    /// may hold characters outside the BMP, and the offset counts as the text view does, in UTF-16.
    func testAnAddedSectionSaysWhereItsEmptyLineIs() {
        var draft = SongEditorDraft()
        draft.text = "{start_of_verse: Verse 1}\n[G]Sing 🎵\n{end_of_verse}\n"
        let caret = draft.addSection("chorus")
        let typed = (draft.text as NSString).replacingCharacters(in: NSRange(location: caret, length: 0), with: "[C]Glory")
        XCTAssertEqual(
            typed,
            "{start_of_verse: Verse 1}\n[G]Sing 🎵\n{end_of_verse}\n\n{start_of_chorus: Chorus}\n[C]Glory\n{end_of_chorus}\n",
            "what is typed at the caret is the new section's first line")
    }

    func testTypedDirectivesFillEmptyFieldsAndSectionsAreAdded() {
        var draft = SongEditorDraft()
        draft.text = "{title: Be Thou My Vision}\n{key: Eb}\n{tempo: 84}\n{time: 3/4}"
        draft.textChanged()
        XCTAssertEqual(draft.title, "Be Thou My Vision")
        XCTAssertEqual(draft.key, "E♭")
        XCTAssertEqual(draft.bpm, 84)
        XCTAssertEqual(draft.time, "3/4")
        draft.title = "My own title"
        draft.textChanged()
        XCTAssertEqual(draft.title, "My own title", "a filled field is not overwritten by typing")
        draft.addSection("verse")
        draft.addSection("chorus")
        draft.addSection("verse")
        XCTAssertEqual(draft.chart.sections.map(\.label), ["Verse 1", "Chorus", "Verse 2"])
        draft.writers = "Mary Byrne"
        draft.copyright = "Public domain"
        let song = draft.song(existing: nil, id: "typed-x")
        XCTAssertTrue(
            song.chordPro.hasPrefix("{title: My own title}\n{artist: Mary Byrne}\n{copyright: Public domain}\n{key: Eb}\n{tempo: 84}\n{time: 3/4}\n"),
            "the fields are written as directives above the chart")
        XCTAssertFalse(song.chordPro.contains("{title: Be Thou"), "the typed directives are replaced by the fields")
        XCTAssertEqual(song.chart.sections.map(\.label), ["Verse 1", "Chorus", "Verse 2"])
        XCTAssertEqual(song.key, "E♭")
    }

    func testRestoringARevisionLoadsItsChartAndCredits() {
        let (store, _) = makeStore()
        var draft = SongEditorDraft()
        draft.paste(SongEditorDraft.sampleChordPro)
        draft.copyright = "Public domain"
        let first = draft.song(existing: nil, id: "typed-amazinggrace")
        store.saveEdited(first, at: Date(timeIntervalSince1970: 1_000))
        var edited = SongEditorDraft(song: first)
        edited.bpm = 80
        edited.text += "\n{start_of_verse}\n'Twas [G]grace that [G7]taught my [C]heart to [G]fear\n{end_of_verse}\n"
        store.saveEdited(edited.song(existing: first, id: first.id), at: Date(timeIntervalSince1970: 2_000))
        let revisions = store.revisions(of: first.id)
        XCTAssertEqual(revisions.map(\.song.bpm), [80, 72], "newest first")
        XCTAssertEqual(store.song(first.id)?.chart.sections.count, 2)
        let restored = SongEditorDraft(song: revisions[1].song)
        XCTAssertEqual(restored.bpm, 72)
        XCTAssertEqual(restored.chart.sections.count, 1)
        XCTAssertEqual(restored.writers, "John Newton")
        XCTAssertEqual(restored.copyright, "Public domain")
    }

    /// Intent (PLS-46, the captain's words): "i want to change the title, i can't save to change the title of the song". The Hosanna
    /// sheet they scanned came without writers or a copyright line; renamed in the editor, it saves with its chart and credits as they were.
    func testASheetImportedWithoutCreditsSavesANewTitle() throws {
        let url = try RealSheets.notSongSelectSheet("hosanna acoustic chords.pdf")
        let song = try XCTUnwrap(RealSheets.candidate(for: url).song, "the sheet did not import")
        var draft = SongEditorDraft(song: song)
        XCTAssertTrue(draft.writers.isEmpty && draft.copyright.isEmpty, "the fixture is a sheet without writers or a copyright line")
        draft.title = "Hosanna"
        XCTAssertTrue(draft.isComplete, "a credit the song came without kept Save off")
        let saved = draft.song(existing: song, id: song.id)
        XCTAssertEqual(saved.title, "Hosanna")
        XCTAssertEqual(saved.chart.meta["title"], "Hosanna")
        XCTAssertTrue(saved.chart.sections == song.chart.sections, "a chord or line moved")
        XCTAssertEqual(saved.credits, song.credits)
    }

    /// The same intent wherever the captain's folder is absent: PRD 7.5's Amazing Grace as a ChordPro file names its lyricist but has no
    /// copyright line. Imported and renamed, it saves; the writers it came with stay required.
    func testAChordProFileWithoutACopyrightLineSavesANewTitle() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pl-editor-\(UUID().uuidString).cho")
        try SongEditorDraft.sampleChordPro.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let song = try XCTUnwrap(SongImport.candidate(for: file).song, "the file did not import")
        var draft = SongEditorDraft(song: song)
        XCTAssertTrue(draft.copyright.isEmpty, "the fixture has no copyright line")
        draft.title = "Amazing Grace in G"
        XCTAssertTrue(draft.isComplete, "a copyright line the song came without kept Save off")
        let saved = draft.song(existing: song, id: song.id)
        XCTAssertEqual(saved.title, "Amazing Grace in G")
        XCTAssertTrue(saved.chart.sections == song.chart.sections, "a chord or line moved")
        XCTAssertEqual(saved.credits, song.credits)
        draft.writers = ""
        XCTAssertFalse(draft.isComplete, "the writers the song came with were cleared")
    }

    /// Intent (PRD 8, rule 2): "Every song keeps its title, writers, copyright line and CCLI song number". An edit that clears the
    /// copyright line a song has does not save; a new song still asks for one (PRD 6.1 B).
    func testACreditTheSongHasCannotBeCleared() {
        var typed = SongEditorDraft()
        typed.paste(SongEditorDraft.sampleChordPro)
        XCTAssertFalse(typed.isComplete, "a new song asks for its copyright line")
        typed.copyright = "Public domain"
        let song = typed.song(existing: nil, id: "typed-amazinggrace")
        var cleared = SongEditorDraft(song: song)
        XCTAssertTrue(cleared.isComplete)
        cleared.copyright = " "
        XCTAssertFalse(cleared.isComplete, "the copyright line the song has was cleared")
    }

    func testEditingAnImportedSongSelectSongKeepsEveryChordWhereItWas() throws {
        let folder = SongImportTests.folder
        try RealSheets.skipUnlessListable(folder)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path), !names.isEmpty else {
            throw XCTSkip("The Worship Chords folder is not on this computer (\(folder.path))")
        }
        let pdfs = names.filter { $0.lowercased().hasSuffix(".pdf") }.sorted()
        var checked = 0
        for name in pdfs {
            let reading = RealSheets.reading(of: folder.appendingPathComponent(name))
            guard reading.isComplete, reading.isSongSelectLayout, let song = SongImport.song(from: reading) else { continue }
            let draft = SongEditorDraft(song: song)
            XCTAssertTrue(draft.isComplete, "\(reading.fileName): the credits did not fill from the import")
            XCTAssertFalse(draft.text.contains("{ccli"), "\(reading.fileName): a directive stayed in the chart")
            let again = draft.song(existing: song, id: song.id)
            // Plain comparisons so a failure names the file, never prints the song.
            XCTAssertTrue(again.chart.sections == song.chart.sections, "\(reading.fileName): a chord or line moved")
            for key in ["title", "artist", "copyright", "ccli", "key"] {
                XCTAssertTrue(again.chart.meta[key] == song.chart.meta[key], "\(reading.fileName): the \(key) directive changed")
            }
            XCTAssertTrue(
                again.title == song.title && again.key == song.key && again.bpm == song.bpm && again.time == song.time,
                "\(reading.fileName): the song's details changed")
            XCTAssertTrue(again.credits == song.credits, "\(reading.fileName): the credits changed although none was edited")
            XCTAssertTrue(again.artist == song.artist, "\(reading.fileName): the writers changed")
            checked += 1
        }
        XCTAssertEqual(checked, pdfs.count - SongImportTests.notCompleteSongSelect.count, "every complete SongSelect reading went through the editor")
    }
}
