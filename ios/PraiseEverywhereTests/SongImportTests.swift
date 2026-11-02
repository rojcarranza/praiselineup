import XCTest
@testable import PraiseEverywhere

/// Intent (PRE-9 piece 5, done when): "a test on this Mac reads all 193 files in the Worship Chords folder where they are, without
/// copying them (skipped elsewhere)"; each SongSelect file becomes a chart with title, key, sections, chords, copyright and CCLI
/// number; both footer languages read; the whole folder gives one song per CCLI number and importing again adds none; a file the
/// app cannot read fully is named in the review list, never saved with chords missing; an imported ChordPro file keeps title,
/// writers, copyright and CCLI number. The plan counted 191 readable files and 142 songs; the folder itself holds 190 SongSelect
/// files, of which two have a picture for a body and one lacks its footer, so 188 files read in full and give 140 songs.
@MainActor
final class SongImportTests: XCTestCase {
    /// The church's own SongSelect folder, read in place. PE_WORSHIP_CHORDS points elsewhere.
    static let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PE_WORSHIP_CHORDS"]
        ?? "/Users/roj/Library/Mobile Documents/com~apple~CloudDocs/Files/Worship Chords", isDirectory: true)

    private func worshipChordsFiles() throws -> [URL] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path), !names.isEmpty else {
            throw XCTSkip("The Worship Chords folder is not on this computer (\(Self.folder.path))")
        }
        return names.filter { $0.lowercased().hasSuffix(".pdf") }.sorted().map { Self.folder.appendingPathComponent($0) }
    }

    private func makeStore() -> ChurchStore {
        ChurchStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pe-import-\(UUID().uuidString)"))
    }

    func testEverySongSelectFileInPlaceBecomesACompleteChart() throws {
        let files = try worshipChordsFiles()
        XCTAssertEqual(files.count, 193, "every file of the folder is read where it is")
        var complete = 0, layout = 0, languages = Set<String>(), incomplete: [String] = []
        for file in files {
            let reading = SongSelectPDF.read(url: file)
            if reading.isSongSelectLayout { layout += 1 }
            if let language = reading.footerLanguage { languages.insert(language) }
            guard reading.isComplete else { incomplete.append(reading.fileName); continue }
            complete += 1
            XCTAssertNotNil(reading.title, reading.fileName)
            XCTAssertNotNil(reading.writtenKey, reading.fileName)
            XCTAssertNotNil(reading.ccliNumber, reading.fileName)
            XCTAssertFalse(reading.copyright.isEmpty, reading.fileName)
            XCTAssertFalse(reading.sections.isEmpty, reading.fileName)
            XCTAssertGreaterThan(reading.chordCount, 0, reading.fileName)
            // Every chord sits over the syllable the sheet drew at its left edge, never inside an unbroken word.
            XCTAssertEqual(reading.chordsInsideWords, 0, "\(reading.fileName): a chord landed inside a word")
        }
        XCTAssertEqual(layout, 190, "files with SongSelect's key line and footer")
        XCTAssertEqual(complete, 188)
        XCTAssertEqual(languages, ["en", "nl"], "CCLI Song # and CCLI Lied # footers both read")
        XCTAssertEqual(incomplete.count, 5, "named in the review list, never saved: \(incomplete)")
    }

    func testImportingTheWholeFolderGivesOneSongPerCCLINumberAndImportingAgainAddsNone() throws {
        _ = try worshipChordsFiles()
        let store = makeStore()
        let before = store.songs.count
        let candidates = SongImport.read([Self.folder])
        XCTAssertEqual(candidates.count, 193)
        let review = SongImport.review(candidates, existing: store.songs)
        XCTAssertEqual(review.songs.count, 140, "one song per CCLI number")
        XCTAssertEqual(Set(review.songs.map(\.song.id)).count, 140)
        XCTAssertEqual(review.unreadable.count, 5)
        XCTAssertEqual(review.alreadyCount, 0)
        XCTAssertTrue(review.songs.contains { $0.otherKeys.count >= 1 && $0.files.count >= 2 }, "several keys of one song become one song")
        for song in review.newSongs {
            XCTAssertTrue(song.id.hasPrefix("ccli-"), song.title)
            XCTAssertTrue(KeyNames.all.contains(song.key), "\(song.title): \(song.key) is one of the design's twelve keys")
            XCTAssertFalse(song.chart.chords.isEmpty, song.title)
            XCTAssertTrue(song.credits.contains { $0.hasPrefix("CCLI Song #") }, song.title)
        }
        review.newSongs.forEach(store.add)
        XCTAssertEqual(store.songs.count, before + 140)
        let again = SongImport.review(SongImport.read([Self.folder]), existing: store.songs)
        XCTAssertEqual(again.alreadyCount, 140, "every song is already in the library")
        XCTAssertTrue(again.newSongs.isEmpty, "importing again adds none")
        again.newSongs.forEach(store.add)
        XCTAssertEqual(store.songs.count, before + 140)
    }

    // PREB-69: importing again after sync must not save a second copy; a synced song has a UUID id, so its CCLI number is what matches.
    private func syncedDTO(id: UUID, title: String, ccli: String) -> SongDTO {
        SongDTO(id: id, starter: false, title: title, artist: "", writers: "Test Writer", copyright: "© Test", publisher: "", ccliSongNumber: ccli,
                chordpro: "{title: \(title)}\n{key: C}\n[C]Words", key: "C", tempo: 80, timeSignature: "4/4", stageNote: "", feel: "",
                countIn: true, archived: false, version: 1, deletedAt: nil)
    }

    func testAFolderSongAlreadySyncedUnderAServerIDIsReportedAsInTheLibraryAndSavedOnce() throws {
        _ = try worshipChordsFiles()
        let store = makeStore()
        let before = store.songs.count
        store.mutate { $0.upsertSong(syncedDTO(id: UUID(), title: "Alleluia", ccli: "7269101")) }
        XCTAssertEqual(store.songs.count, before + 1)
        let review = SongImport.review(SongImport.read([Self.folder]), existing: store.songs)
        XCTAssertEqual(review.newSongs.count, 139)
        XCTAssertEqual(review.alreadyCount, 1)
        XCTAssertEqual(review.songs.filter(\.alreadyInLibrary).map(\.song.id), ["ccli-7269101"])
        review.newSongs.forEach(store.add)
        XCTAssertEqual(store.songs.count, before + 1 + 139)
        XCTAssertEqual(store.songs.filter { SongImport.ccliNumber(of: $0) == "7269101" }.count, 1, "no second Alleluia")
    }

    func testASongImportedThenRenamedBySyncIsInTheLibraryWhenImportedAgain() throws {
        _ = try worshipChordsFiles()
        let store = makeStore()
        let first = SongImport.review(SongImport.read([Self.folder]), existing: store.songs)
        let alleluia = try XCTUnwrap(first.newSongs.first { $0.id == "ccli-7269101" })
        store.add(alleluia)
        let serverID = UUID()
        store.applySaved(syncedDTO(id: serverID, title: alleluia.title, ccli: "7269101"), replacing: alleluia.id)
        XCTAssertNil(store.songs.first { $0.id == "ccli-7269101" }, "the local id was renamed to the server's")
        let again = SongImport.review(SongImport.read([Self.folder]), existing: store.songs)
        XCTAssertEqual(again.songs.first { $0.song.id == "ccli-7269101" }?.alreadyInLibrary, true)
        XCTAssertEqual(again.alreadyCount, 1)
    }

    func testAFileTheAppCannotReadFullyIsNamedAndNotSaved() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let noChords = dir.appendingPathComponent("words-only.cho")
        try "{title: Words only}\n{artist: Someone}\nJust words on a line\n".write(to: noChords, atomically: true, encoding: .utf8)
        let notAPDF = dir.appendingPathComponent("broken.pdf")
        try Data("not a pdf".utf8).write(to: notAPDF)
        let review = SongImport.review(SongImport.read([dir]), existing: [])
        XCTAssertTrue(review.songs.isEmpty)
        XCTAssertEqual(review.unreadable.map(\.fileName).sorted(), ["broken.pdf", "words-only.cho"])
        XCTAssertFalse(review.unreadable.allSatisfy { $0.problems.isEmpty }, "each names what stopped the reading")
    }

    func testImportedChordProFileKeepsTitleWritersCopyrightAndCCLINumber() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pe-import-\(UUID().uuidString).cho")
        let text = """
        {title: Morning Song}
        {artist: Jane Writer}
        {composer: Jane Writer}
        {lyricist: John Poet}
        {copyright: © 2024 Example Music}
        {ccli: 1234567}
        {key: G}
        {tempo: 96}
        {time: 3/4}

        {start_of_verse: Verse 1}
        [G]Morning [D]light on the [Em]hills
        {end_of_verse}
        """
        try text.write(to: file, atomically: true, encoding: .utf8)
        let candidate = SongImport.candidate(for: file)
        XCTAssertTrue(candidate.isComplete, candidate.problems.joined(separator: ", "))
        let song = try XCTUnwrap(candidate.song)
        XCTAssertEqual(song.id, "ccli-1234567")
        XCTAssertEqual(song.title, "Morning Song")
        XCTAssertEqual(song.key, "G"); XCTAssertEqual(song.bpm, 96); XCTAssertEqual(song.time, "3/4")
        XCTAssertEqual(song.chart.meta["artist"], "Jane Writer")
        XCTAssertEqual(song.chart.meta["composer"], "Jane Writer")
        XCTAssertEqual(song.chart.meta["lyricist"], "John Poet")
        XCTAssertEqual(song.chart.meta["copyright"], "© 2024 Example Music")
        XCTAssertEqual(song.chart.meta["ccli"], "1234567")
        XCTAssertEqual(song.credits, ["Music: Jane Writer", "Words: John Poet", "© 2024 Example Music", "CCLI Song #1234567"])
        XCTAssertEqual(song.chart.sections.first?.chords, ["G", "D", "Em"])
    }

    func testMinorKeyAndBracketedChordsFollowTheKey() {
        XCTAssertEqual(SongImport.libraryKey("C#m"), "D♭", "a minor key is filed under its tonic")
        XCTAssertEqual(SongImport.libraryKey("Bb"), "B♭")
        let display = ChordDisplay(writtenKey: "D", key: "E")
        XCTAssertEqual(display.name(for: "(D/F#)"), "(E/G♯)", "an optional chord in brackets moves with the key")
        XCTAssertEqual(display.name(for: "(To Chorus)"), "(To Chorus)", "a direction stays as written")
    }
}
