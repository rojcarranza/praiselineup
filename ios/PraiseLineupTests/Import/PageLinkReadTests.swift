// Read this page as one value (`PageLinkRead`) and the fill it asks for (`SongEditorDraft.fill`): a tap reads only a lone web address, one
// reading at a time, a failed reading keeps its problem while the box holds the same address, a box typed in meanwhile drops the reading so a
// late page never replaces what the person typed (model rule 7), and typed credits stay (`PageLinkReadTests`)

import Foundation
import Testing

@testable import PraiseLineup

/// Intent (PLS-1190 pasted-link): "Typed work is never replaced without the person's tap (model rule 7)" and "Without a connection, or when the
/// page holds no chords, say so and keep the address in the box".
@Suite struct PageLinkReadTests {
    static let problems: [ShareImport.Problem] = [.needsConnection, .noChords]
    static let address = "https://chords.example/amazing-grace"
    static let page = Song(
        id: "page", title: "Amazing Grace", artist: "John Newton", key: "G", time: "4/4", bpm: 80,
        chordPro: "{title: Amazing Grace}\n{artist: John Newton}\n{key: G}\n\n[G]Amazing [C]grace")

    @Test("a tap reads a lone web address and nothing else", arguments: [address, "  \(address)\n"])
    func tapReadsALoneAddress(text: String) {
        var link = PageLinkRead()
        let effects = link.handle(.tap(text: text))
        #expect(effects.count == 1)
        #expect(link.phase == .reading(Self.address))
    }

    @Test("a tap over words, chords or nothing reads nothing", arguments: ["", "Amazing grace", "[G]Amazing\nsee \(address)", "example.org"])
    func tapReadsNothingElse(text: String) {
        var link = PageLinkRead()
        #expect(link.handle(.tap(text: text)).isEmpty)
        #expect(link.phase == .idle)
    }

    @Test func aSecondTapWhileReadingStartsNothing() {
        var link = PageLinkRead()
        link.handle(.tap(text: Self.address))
        #expect(link.handle(.tap(text: Self.address)).isEmpty)
    }

    @Test func aPageReadFillsTheBoxOnce() {
        var link = PageLinkRead()
        link.handle(.tap(text: Self.address))
        let effects = link.handle(.finished(address: Self.address, .success(Self.page)))
        #expect(effects.count == 1)
        #expect(link.phase == .idle)
        #expect(link.handle(.finished(address: Self.address, .success(Self.page))).isEmpty, "an answer nobody waits for is dropped")
    }

    @Test("a failed reading keeps its problem while the address stays, and clears when the box changes", arguments: problems)
    func aFailedReadingKeepsItsProblem(problem: ShareImport.Problem) {
        var link = PageLinkRead()
        link.handle(.tap(text: Self.address))
        #expect(link.handle(.finished(address: Self.address, .failure(problem))).isEmpty)
        #expect(link.problem == problem)
        link.handle(.boxChanged(" \(Self.address) "))
        #expect(link.problem == problem)
        link.handle(.boxChanged(Self.address + "/2"))
        #expect(link.problem == nil)
    }

    @Test func aBoxTypedInWhileReadingDropsThePageThatComesLater() {
        var link = PageLinkRead()
        link.handle(.tap(text: Self.address))
        link.handle(.boxChanged("My own words"))
        #expect(link.handle(.finished(address: Self.address, .success(Self.page))).isEmpty)
        #expect(link.phase == .idle)
    }

    @Test func theFillReplacesTheAddressAndTakesTheCreditsTheBoxLacks() {
        var draft = SongEditorDraft()
        draft.text = Self.address
        #expect(draft.fill(from: Self.page, replacing: Self.address))
        #expect(draft.title == "Amazing Grace")
        #expect(draft.writers == "John Newton")
        #expect(draft.key == "G")
        #expect(draft.text == "[G]Amazing [C]grace")
    }

    @Test func theFillKeepsATitleTheyTypedAndNeverReplacesOtherText() {
        var draft = SongEditorDraft()
        draft.text = Self.address
        draft.title = "My title"
        draft.writers = "Me"
        #expect(draft.fill(from: Self.page, replacing: Self.address))
        #expect(draft.title == "My title")
        #expect(draft.writers == "Me")

        var typed = SongEditorDraft()
        typed.text = "Verse 1\nMy own words"
        #expect(!typed.fill(from: Self.page, replacing: Self.address))
        #expect(typed.text == "Verse 1\nMy own words")
        #expect(typed.title.isEmpty)
    }
}
