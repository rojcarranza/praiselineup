// The orders TLC finds when a step that keeps R13 or R14 is taken out of `proofs/tla/AddSongIntake.tla` (`R13.broken.cfg`, `R14.broken.cfg`),
// played on the app's own import code, linked into this package. The rules are docs/ARCHITECTURE.md, "Rules to prove", from the PRD's section
// 6.6, rules 25 and 26. Both orders open Add song and paste a PDF chord sheet, and the read ends; in R14's the person then taps Save.

import Domain
import Foundation
import Testing

@testable import PraiseLineup

/// The app's import run with a library beside it that keeps what is put in it.
@MainActor
private final class AddSong {
    let host = ImportRunHost()
    private(set) var library: [Song] = []

    /// `isTyping`: an editor holds typed work, so the review that finishes waits behind Review.
    init(isTyping: Bool = false) {
        host.opensNow = { !isTyping }
        host.add = { [unowned self] song, _ in
            library.append(song)
            return true
        }
    }

    /// Pastes the PDF and waits until its read ends.
    func paste(_ pages: [SheetPage], footerOnFirst: Bool = false) async throws {
        try #require(host.start(pasted: .pdf(try pastedPDF(pages, footerOnFirst: footerOnFirst)), target: .mine, existing: { [] }))
        try await readEnds()
    }

    /// Picks the file and waits until its read ends.
    func pick(_ file: URL) async throws {
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let started = host.start(
            ImportProgress(pictures: false), target: .mine, existing: { [] },
            work: { stop, progress in SongImport.read([file], progress: progress, isStopped: { stop.isStopped }) })
        try #require(started)
        try await readEnds()
    }

    private func readEnds() async throws {
        while case .reading = host.run.state { try await Task.sleep(for: .milliseconds(20)) }
    }

    var review: ImportReview? {
        switch host.run.state {
        case .reviewReady(let review, _), .reviewing(let review, _): review
        case .idle, .reading: nil
        }
    }

    func tapSave() throws { host.send(.save(try #require(review).newSongs)) }
}

/// Nothing a person brings to Add song is saved before they tap Save.
@Suite(.serialized) @MainActor
struct R13 {
    /// TLC's order, for a sheet read as text and for one read off a picture.
    @Test(arguments: [SheetPage.text, .picture])
    func aPastedPDFIsSavedAtSaveAndNotWhenItsReadEnds(_ page: SheetPage) async throws {
        let app = AddSong()
        try await app.paste([page])
        #expect(app.review?.newSongs.count == 1, "the sheet was read as a song")
        #expect(app.library.isEmpty, "the read saved a song before Save")
        try app.tapSave()
        #expect(app.library.count == 1, "Save saves it")
    }

    @Test func aReviewThatWaitsBehindTypedWorkSavesNothingUntilItIsOpenedAndSaved() async throws {
        let app = AddSong(isTyping: true)
        try await app.paste([.text])
        try app.tapSave()
        #expect(app.library.isEmpty, "a review nobody opened has no Save to tap")
        app.host.send(.openReview)
        #expect(app.library.isEmpty, "opening the review saved a song")
        try app.tapSave()
        #expect(app.library.count == 1)
    }

    @Test(arguments: [ImportRun.Event.reviewClosed, .dismissReview])
    func aReviewLeftWithoutSaveSavesNothing(_ leaves: ImportRun.Event) async throws {
        let app = AddSong(isTyping: leaves == .dismissReview)
        try await app.paste([.text])
        let songs = try #require(app.review).newSongs
        app.host.send(leaves)
        app.host.send(.save(songs))
        #expect(app.host.run.isIdle)
        #expect(app.library.isEmpty)
    }

    /// The other way in: text typed or pasted into the editor, which asks for a write only at Save.
    @Test func textInTheEditorIsWrittenOnlyAtSave() {
        var draft = SongEditorDraft()
        var sitting = SongEditorSession(mode: .new, opening: draft)
        draft.title = "Amazing Grace"
        draft.text = "G         G7        C      G\nAmazing grace, how sweet the sound"
        #expect(sitting.handle(.changed(draft)) == [])
        #expect(sitting.hasUnsavedWork)
        #expect(sitting.handle(.save(songThere: false)) == [.write(asNew: true)])
    }
}

/// A file the app could not read fully is never saved with chords missing.
@Suite(.serialized) @MainActor
struct R14 {
    /// TLC's order for every sheet of two pages, each text, a picture or blank.
    @Test(arguments: SheetPage.plain, SheetPage.plain)
    func saveTakesEveryChordOfAPastedPDFOrNothing(_ first: SheetPage, _ second: SheetPage) async throws {
        let app = AddSong()
        try await app.paste([first, second])
        let mustSave = [[.text, .text], [.picture, .picture], [.text, .blank]].contains([first, second])
        try expectEveryChordOrNothing(app, of: [first, second], mustSave: mustSave)
    }

    /// The same order with a second page that is hard to read, after text and after a picture. A page the PDF says to turn, or whose box is
    /// shifted, reads whole after a picture.
    @Test(arguments: [SheetPage.text, .picture], SheetPage.hard)
    func saveTakesEveryChordOrNothingWhenAPageIsHardToRead(_ first: SheetPage, _ second: SheetPage) async throws {
        let app = AddSong()
        try await app.paste([first, second])
        try expectEveryChordOrNothing(app, of: [first, second], mustSave: first == .picture && [.turned, .shifted].contains(second))
    }

    /// The song's footer ends its first page, and the song goes on after it.
    @Test(arguments: [SheetPage.text, .picture])
    func saveTakesEveryChordOrNothingWhenTheSongGoesOnAfterItsFooter(_ second: SheetPage) async throws {
        let app = AddSong()
        try await app.paste([.text, second], footerOnFirst: true)
        try expectEveryChordOrNothing(app, of: [.text, second], mustSave: false)
    }

    /// The second verse as text where the reader stops reading the song.
    @Test(arguments: SecondVerse.allCases)
    func saveTakesEveryChordOrNothingWhereverTheSecondVerseStands(_ verse: SecondVerse) async throws {
        let app = AddSong()
        try await app.pick(try pastedPDF(verse))
        try expectEveryChordOrNothing(app, of: [.text, .text], mustSave: verse == .overAFooterOfItsOwn)
    }

    /// TLC's order for a picked file that is no PDF and has its sheet in two parts.
    @Test(arguments: SheetFile.allCases)
    func saveTakesEveryChordOfAPickedFileOrNothing(_ file: SheetFile) async throws {
        let app = AddSong()
        let url = try pickedFile(file)
        try await app.pick(url)
        try expectEveryChordOrNothing(app, of: [.text, .picture], named: url.lastPathComponent, mustSave: file == .pictureOfTwoPages)
    }

    /// Taps Save: the library has the chords of both pages, or the file is named and nothing is saved. `mustSave`: a sheet the app reads
    /// whole, without which a reader that saves nothing would pass.
    private func expectEveryChordOrNothing(_ app: AddSong, of pages: [SheetPage], named name: String = "grace.pdf", mustSave: Bool) throws {
        let review = try #require(app.review)
        try app.tapSave()
        let written = zip(pages, writtenChords).flatMap { page, chords in page == .blank ? [] : chords }
        if let song = app.library.first {
            #expect(app.library.count == 1)
            let saved = song.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord)
            #expect(saved == written, "the song was saved with chords missing")
        } else {
            #expect(review.unreadable.map(\.fileName) == [name], "a file that is not saved is named")
        }
        if mustSave { #expect(app.library.count == 1, "a sheet read whole is saved") }
    }
}
