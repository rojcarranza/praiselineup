import XCTest

@testable import Domain

/// Intent (PLS-277: "A post or announcement with a filtered word is held back with a plain message before it is sent"; PRD 6.1 G names a
/// word filter, for App Store rule 1.2). The failures it must catch: a filtered word passing (cased, spaced out in symbols, stretched), and a
/// harmless post being held back by a word inside another word.
final class WordFilterTests: XCTestCase {
    func testFilteredWordsAreHeldBack() {
        for text in ["What the fuck", "SHIT happens", "you b1tch", "sh1t", "You are a kl00tzak", "fuuuuck this", "Ik zei: kut."] {
            XCTAssertTrue(WordFilter.isFiltered(text), text)
        }
        XCTAssertTrue(WordFilter.isFiltered("Fück"), "accents do not get a word past")
    }

    func testOrdinaryPostsAreNotHeldBack() {
        for text in [
            "Please pray for Thursday.", "Soundcheck at 9, bring a capo", "Scunthorpe and Essex have a class", "Psalm 23 in G", "Assist the bass player",
            "Hello! World", "a lull in the service", "sleet on Sunday",
        ] {
            XCTAssertFalse(WordFilter.isFiltered(text), text)
        }
    }

    func testTheMessageNamesNoWord() {
        XCTAssertFalse(WordFilter.words.contains { WordFilter.message.lowercased().contains($0) })
    }
}
