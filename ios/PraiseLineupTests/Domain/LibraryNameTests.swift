import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-524, the captain: "hide or remove mine tab if there's nothing in the list ... but can be added once user added file but I let the
/// user choose name of the library, just set rules that characters allowed to set name so it displays properly"): the tab of a person's own songs
/// is listed only while they have one, and its name is theirs within rules that keep it drawn properly.
@MainActor
final class LibraryNameTests: XCTestCase {
    private func store() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-libname-\(UUID().uuidString)"))
    }

    private func song(_ id: String) -> Song {
        Song(id: id, title: "Song \(id)", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la\n{end_of_verse}")
    }

    private func accepted(_ raw: String, taken: [String] = []) -> String? {
        if case .name(let name) = LibraryName.check(raw, taken: taken) { return name } else { return "refused" }
    }

    private func problem(_ raw: String, taken: [String] = []) -> LibraryName.Problem? {
        if case .problem(let p) = LibraryName.check(raw, taken: taken) { return p } else { return nil }
    }

    func testLettersOfAnyScriptNumbersAndTheAllowedPunctuationAreAccepted() {
        for name in [
            "Lyrics", "Mijn liedjes", "Café Zoë", "Песни", "我的歌", "내 노래", "أغاني", "שירים", "Songs 2026", "Rock & Roll", "Dad's (old)", "Ruth’s, set-list.",
        ] {
            XCTAssertEqual(accepted(name), name, name)
        }
    }

    func testSpacesAreCollapsedTrimmedAndComposed() {
        XCTAssertEqual(accepted("  My \t songs\n"), "My songs")
        XCTAssertEqual(accepted("Cafe\u{301}"), "Caf\u{E9}", "an e and its accent become one character")
    }

    func testEmptyTextIsTheDefaultName() {
        XCTAssertNil(accepted(""))
        XCTAssertNil(accepted(" \n "))
    }

    func testEmojiSymbolsOtherPunctuationAndInvisibleCharactersAreRefused() {
        for name in ["Songs 🎵", "🎵", "1️⃣ Songs", "Songs™", "Songs!", "Songs/Mine", "a@b", "Zero\u{200B}width", "Joined\u{200D}x", "Tab<b>"] {
            XCTAssertEqual(problem(name), .characters, name)
        }
    }

    /// The Hangul fillers (U+115F, U+1160, U+3164, U+FFA0) are letters to Unicode but draw as blank space, so a name of them would be an empty tab.
    func testLettersAndMarksThatDrawNothingAreRefused() {
        for name in ["\u{3164}\u{3164}", "\u{115F}", "\u{1160}", "\u{FFA0}abc", "Songs\u{E0100}", "Son\u{34F}gs"] {
            XCTAssertEqual(problem(name), .characters, name.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " "))
        }
    }

    func testMoreThanTwoStackedAccentsAreRefused() {
        XCTAssertEqual(accepted("e\u{301}\u{302}"), "e\u{301}\u{302}".precomposedStringWithCanonicalMapping)
        XCTAssertEqual(problem("e\u{301}\u{302}\u{303}\u{304}"), .characters)
    }

    func testTheLengthCountsCharactersAsTheyLook() {
        XCTAssertEqual(accepted(String(repeating: "a", count: 20)), String(repeating: "a", count: 20))
        XCTAssertEqual(problem(String(repeating: "a", count: 21)), .tooLong)
        XCTAssertNotNil(accepted(String(repeating: "e\u{301}", count: 20)), "twenty accented letters are twenty characters")
    }

    func testAPunctuationOnlyNameIsRefused() {
        XCTAssertEqual(problem("- . ,"), .noLetter)
        XCTAssertEqual(problem("()"), .noLetter)
    }

    func testANameAnotherTabHasIsRefusedIgnoringCaseAccentsAndWidth() {
        let taken = ["All", "Songbook", "New Life Church", "Café"]
        XCTAssertEqual(problem("all", taken: taken), .taken)
        XCTAssertEqual(problem("SONGBOOK", taken: taken), .taken)
        XCTAssertEqual(problem("new life church", taken: taken), .taken)
        XCTAssertEqual(problem("Cafe", taken: taken), .taken)
        XCTAssertEqual(accepted("Lyrics", taken: taken), "Lyrics")
    }

    func testTheTabIsListedOnlyWhileThereIsASongOfYourOwn() {
        let store = store()
        store.startJustMe(starterSongs: true)
        XCTAssertFalse(store.hasOwnSongs, "the starter songs are not yours")
        XCTAssertTrue(store.add(song("a")))
        XCTAssertTrue(store.hasOwnSongs)
        _ = store.removeSong("a")
        XCTAssertFalse(store.hasOwnSongs, "deleting the last song hides it again")
    }

    func testTheNameIsKeptAndEmptyGoesBackToTheDefault() {
        let store = store()
        XCTAssertEqual(store.libraryName, plLocalizedString("Mine"))
        XCTAssertEqual(store.setLibraryName("  Lyrics "), .name("Lyrics"))
        XCTAssertEqual(store.libraryName, "Lyrics")
        XCTAssertEqual(store.setLibraryName("Songbook"), .problem(.taken))
        XCTAssertEqual(store.libraryName, "Lyrics", "a refused name changes nothing")
        store.setLibraryName("")
        XCTAssertEqual(store.libraryName, plLocalizedString("Mine"))
    }

    /// Intent (PLS-493): in one church the Mine tab sits beside a tab that reads Church, so the library may not take that name, while a band's word is free.
    func testInOneChurchTheChurchTabsNameIsTaken() {
        let store = store()
        store.startJustMe(starterSongs: false)
        XCTAssertTrue(store.add(song("a")))
        let church = GroupDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: .leader, kind: .church)
        store.mutate { $0.account = AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true), church: church) }
        XCTAssertTrue(store.hasOwnSongs, "the song stays theirs in the church")
        XCTAssertEqual(store.setLibraryName("church"), .problem(.taken))
        XCTAssertEqual(store.setLibraryName("Band"), .name("Band"))
    }

    /// Intent (PLS-493): a name saved while Just me that the church's tab then takes shows as Mine, so two tabs never read the same, and is kept for later.
    func testASavedNameTheChurchTabTakesShowsAsMineAndComesBackWhenFree() {
        let store = store()
        store.startJustMe(starterSongs: false)
        XCTAssertTrue(store.add(song("a")))
        XCTAssertEqual(store.setLibraryName("Church"), .name("Church"))
        let church = GroupDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: .leader, kind: .church)
        store.mutate { $0.account = AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true), church: church) }
        XCTAssertEqual(store.libraryName, plLocalizedString("Mine"))
        XCTAssertEqual(store.state.libraryName, "Church", "the person's own name is kept")
        store.mutate { $0.account = nil }
        XCTAssertEqual(store.libraryName, "Church")
    }

    func testRenamingTheTabRetiresTheHintThatSaysHow() {
        let store = store()
        XCTAssertNotEqual(store.state.libraryNameHintSeen, true)
        store.setLibraryName("Songbook")
        XCTAssertNotEqual(store.state.libraryNameHintSeen, true, "a refused name has not renamed the tab")
        store.setLibraryName("Lyrics")
        XCTAssertEqual(store.state.libraryNameHintSeen, true)
    }
}
