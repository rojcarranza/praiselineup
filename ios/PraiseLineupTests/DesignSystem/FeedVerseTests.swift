import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-214 piece 3, the captain's "Follow the design"): Welcome says "Make a joyful noise." under the lockup and no longer
/// carries Psalm 33:3; the full verse sits at the foot of a church group's Team feed, in English and Dutch; a band's feed has none (design: faith language only inside a church group).
final class FeedVerseTests: XCTestCase {
    private let english = "\u{201C}Sing to him a new song; play skillfully, and shout for joy.\u{201D} Psalm 33:3"

    func testChurchFeedEndsWithTheFullVerseAndABandFeedHasNone() {
        XCTAssertEqual(GroupWords(kind: .church).feedVerse, english)
        XCTAssertNil(GroupWords(kind: .band).feedVerse)
    }

    func testTheVerseAndTheTaglineAreTranslatedToDutch() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "nl", ofType: "lproj"))
        let dutch = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(
            dutch.localizedString(forKey: english, value: nil, table: nil),
            "\u{201C}Zing hem een nieuw lied; speel kunstig en juich van vreugde.\u{201D} Psalm 33:3")
        XCTAssertEqual(dutch.localizedString(forKey: "Make a joyful noise.", value: nil, table: nil), "Juich vrolijk.")
    }
}
