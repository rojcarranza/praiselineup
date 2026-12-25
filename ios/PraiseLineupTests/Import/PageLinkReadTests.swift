// Read this page as one value (`PageLinkRead`) and the fill it asks for (`SongEditorDraft.fill`): a tap reads only a lone web address, one
// reading at a time, a failed reading keeps its problem while the box holds the same address, a box typed in meanwhile drops the reading so a
// late page never replaces what the person typed (model rule 7), and typed credits stay (`PageLinkReadTests`)

import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-1190 pasted-link): "Typed work is never replaced without the person's tap (model rule 7)" and "Without a connection, or when the
/// page holds no chords, say so and keep the address in the box".
@Suite struct PageLinkReadTests {
    static let problems: [ShareImport.Problem] = [.needsConnection, .noChords]
    static let address = "https://chords.example/amazing-grace"
    static let page = Song(
        id: "page", title: "Amazing Grace", artist: "John Newton", key: "G", time: "4/4", bpm: 80,
        chordPro: "{title: Amazing Grace}\n{artist: John Newton}\n{key: G}\n\n[G]Amazing [C]grace")
    /// A page that states no key: `SharedPage.candidate` gives the song the key of its first chord and writes no `{key:}` line.
    static let pageWithoutKey = Song(
        id: "page-d", title: "Holy, Holy, Holy", artist: "Reginald Heber", key: "D", time: "4/4", bpm: 80,
        chordPro: "{title: Holy, Holy, Holy}\n\n[D]Holy, [G]holy, [D]holy")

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
        let none = link.handle(.tap(text: text))
        #expect(none.isEmpty)
        #expect(link.phase == .idle)
    }

    @Test func aSecondTapWhileReadingStartsNothing() {
        var link = PageLinkRead()
        link.handle(.tap(text: Self.address))
        let none = link.handle(.tap(text: Self.address))
        #expect(none.isEmpty)
    }

    @Test func aPageReadFillsTheBoxOnce() {
        var link = PageLinkRead()
        link.handle(.tap(text: Self.address))
        let effects = link.handle(.finished(address: Self.address, .success(Self.page)))
        #expect(effects.count == 1)
        #expect(link.phase == .idle)
        let none = link.handle(.finished(address: Self.address, .success(Self.page)))
        #expect(none.isEmpty, "an answer nobody waits for is dropped")
    }

    @Test("a failed reading keeps its problem while the address stays, and clears when the box changes", arguments: problems)
    func aFailedReadingKeepsItsProblem(problem: ShareImport.Problem) {
        var link = PageLinkRead()
        link.handle(.tap(text: Self.address))
        let none = link.handle(.finished(address: Self.address, .failure(problem)))
        #expect(none.isEmpty)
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
        let none = link.handle(.finished(address: Self.address, .success(Self.page)))
        #expect(none.isEmpty)
        #expect(link.phase == .idle)
    }

    @Test func theFillReplacesTheAddressAndTakesTheCreditsTheBoxLacks() {
        var draft = SongEditorDraft()
        draft.text = Self.address
        let filled = draft.fill(from: Self.page, replacing: Self.address)
        #expect(filled)
        #expect(draft.title == "Amazing Grace")
        #expect(draft.writers == "John Newton")
        #expect(draft.key == "G")
        #expect(draft.text == "[G]Amazing [C]grace")
    }

    @Test func aKeyThePageDoesNotWriteIsStillTheSongsKey() {
        var draft = SongEditorDraft()
        draft.text = Self.address
        let filled = draft.fill(from: Self.pageWithoutKey, replacing: Self.address)
        #expect(filled)
        #expect(draft.key == "D", "the share panel saves this song in D; the editor's own default is G")
        #expect(draft.text == "[D]Holy, [G]holy, [D]holy")
    }

    @Test func theFillKeepsATitleTheyTypedAndNeverReplacesOtherText() {
        var draft = SongEditorDraft()
        draft.text = Self.address
        draft.title = "My title"
        draft.writers = "Me"
        let filled = draft.fill(from: Self.page, replacing: Self.address)
        #expect(filled)
        #expect(draft.title == "My title")
        #expect(draft.writers == "Me")

        var typed = SongEditorDraft()
        typed.text = "Verse 1\nMy own words"
        let filledTyped = typed.fill(from: Self.page, replacing: Self.address)
        #expect(!filledTyped)
        #expect(typed.text == "Verse 1\nMy own words")
        #expect(typed.title.isEmpty)
    }
}
