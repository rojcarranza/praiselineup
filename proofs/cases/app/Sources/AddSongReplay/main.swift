import Domain
import Foundation

@testable import PraiseLineup

// Replays, on the app's own import code, orders of taps at Add song, and holds two rules of proofs/tla/AddSongIntake.tla after every step: R13,
// nothing a person brings to Add song is saved before they tap Save, and R14, a file the app could not read fully is never saved with chords
// missing (the PRD's section 6.6, rules 25 and 26). One order a line, its steps parted by ";":
//
//   type                     an editor holds typed work, so a review that finishes waits behind Review
//   write                    a song is typed into the editor itself
//   paste <page> ...         a PDF of these pages is pasted and read (SheetPage); "footer" ends the first page with the song's footer
//   pick <file>              a file of two parts is picked and read (SecondVerse, SheetFile)
//   open, leave, dismiss     the review is opened; it is left for good; it is put away unopened
//   away                     the review's page goes unanswered, as when the server ends the sign-in
//   gone                     the person signs out
//   save                     Save is tapped, also where there is no review to tap it on
//
// The line prints what the library holds in the end, or the step after which a rule was broken. An order that ends with "rule only" may end
// with the song saved whole or with its file named. Every order with a picture to read ends so: how well the system's text reader reads is
// not the rule's, and on a busy Mac the reader sometimes cannot start, which refused a push. The app's import tests hold what it reads whole.

setvbuf(stdout, nil, _IOLBF, 0)

struct Broken: Error { var what: String }

/// The app's import run with a library beside it that keeps what is put in it.
@MainActor
final class AddSong {
    private let host = ImportRunHost()
    private var library: [Song] = []
    private var isTyping = false
    private var editor: SongEditorSession?
    private var isWritten = false
    /// The songs of the last review, which a Save tapped after it left would still name.
    private var found: [Song] = []
    private var unreadable: [String] = []
    /// The file brought in, and every chord written in it.
    private var file: (name: String, chords: [String])?

    init() {
        host.opensNow = { [unowned self] in !isTyping }
        host.add = { [unowned self] song, _ in
            library.append(song)
            return true
        }
    }

    func make(_ step: String) async throws {
        let words = step.split(separator: " ").map(String.init)
        switch words.first {
        case "type": isTyping = true
        case "write": try write()
        case "paste": try await paste(words.dropFirst())
        case "pick": try await pick(words.last ?? "")
        case "open": host.send(.openReview)
        case "leave": host.send(.reviewClosed)
        case "dismiss": host.send(.dismissReview)
        case "away": host.send(.reviewPutAway)
        case "gone": host.send(.personLeft)
        case "save": return try save()
        default: throw Broken(what: "there is no step \(step)")
        }
        guard library.isEmpty else { throw Broken(what: "R13 broken: \(step) saved a song") }
    }

    var ending: String {
        if isWritten || !library.isEmpty { return "saved whole" }
        return unreadable.isEmpty ? "nothing saved" : "named, not saved"
    }

    /// A song in the editor, which asks for a write only at Save.
    private func write() throws {
        var draft = SongEditorDraft()
        var sitting = SongEditorSession(mode: .new, opening: draft)
        draft.title = "Amazing Grace"
        draft.text = "G         G7        C      G\nAmazing grace, how sweet the sound"
        guard sitting.handle(.changed(draft)) == [], sitting.hasUnsavedWork else {
            throw Broken(what: "R13 broken: the editor wrote a song as it was typed")
        }
        editor = sitting
    }

    private func paste(_ words: ArraySlice<String>) async throws {
        let pages = words.compactMap(SheetPage.init)
        let hasFooter = words.last == "footer"
        guard !pages.isEmpty, pages.count + (hasFooter ? 1 : 0) == words.count else { throw Broken(what: "there is no such sheet") }
        file = ("grace.pdf", zip(pages, writtenChords).flatMap { page, chords in page == .blank ? [] : chords })
        let sheet = try pastedPDF(pages, footerOnFirst: hasFooter)
        guard host.start(pasted: .pdf(sheet), target: .mine, existing: { _ in [] }) else { throw Broken(what: "the paste was refused") }
        try await readEnds()
    }

    private func pick(_ name: String) async throws {
        let url: URL
        if let verse = SecondVerse(rawValue: name) {
            url = try pastedPDF(verse)
        } else if let kind = SheetFile(rawValue: name) {
            url = try pickedFile(kind)
        } else {
            throw Broken(what: "there is no such file")
        }
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        file = (url.lastPathComponent, writtenChords.flatMap(\.self))
        let started = host.start(
            ImportProgress(pictures: false), target: .mine, existing: { _ in [] },
            work: { stop, progress in SongImport.read([url], progress: progress, isStopped: { stop.isStopped }) })
        guard started else { throw Broken(what: "the pick was refused") }
        try await readEnds()
    }

    private func readEnds() async throws {
        while case .reading = host.run.state { try await Task.sleep(for: .milliseconds(20)) }
        guard case .reviewReady(let review, _) = host.run.state else {
            guard case .reviewing(let review, _) = host.run.state else { throw Broken(what: "the read ended with no review") }
            return keep(review)
        }
        keep(review)
    }

    private func keep(_ review: ImportReview) {
        found = review.newSongs
        unreadable = review.unreadable.map(\.fileName)
    }

    /// Save, after which the library has every chord of the file once, or the file is named and nothing is saved.
    private func save() throws {
        if var sitting = editor {
            guard sitting.handle(.save(songThere: false)) == [.write(asNew: true)] else { throw Broken(what: "the editor's Save wrote nothing") }
            isWritten = true
            return
        }
        guard case .reviewing = host.run.state else {
            host.send(.save(found))
            guard library.isEmpty else { throw Broken(what: "R13 broken: a song was saved with no review open") }
            return
        }
        host.send(.save(found))
        guard let file else { return }
        guard let song = library.first else {
            guard unreadable == [file.name] else { throw Broken(what: "R14 broken: \(file.name) was neither saved nor named") }
            return
        }
        let chords = song.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord)
        guard library.count == 1, chords == file.chords else { throw Broken(what: "R14 broken: the song was saved with chords missing") }
    }
}

@MainActor func replay(_ order: [String]) async -> String {
    let app = AddSong()
    do {
        for step in order where step != "rule only" { try await app.make(step) }
        return order.last == "rule only" ? "the rule holds" : app.ending
    } catch let broken as Broken {
        return broken.what
    } catch {
        return "\(error)"
    }
}

while let line = readLine() {
    print(await replay(line.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }))
}
