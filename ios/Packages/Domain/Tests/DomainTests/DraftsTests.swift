// `DraftsTests` (the app's unsaved work, `Drafts`: every order of typing, closing, renaming, saving, discarding and leaving keeps or ends
// exactly the words it should)

import XCTest

@testable import Domain

/// Intent (the owner's approved ruling of December 2026): "What someone types stays when its page closes for any reason. A draft stays until
/// they save or discard it."
@MainActor
final class DraftsTests: XCTestCase {
    // MARK: Every order

    private enum Step: CaseIterable {
        /// A page opens on the thing, or comes back to it.
        case open
        /// The page goes, for whichever reason.
        case close
        case type
        case save
        /// Discard on another thing, which says nothing about this one.
        case otherIsDone
        /// The server gives the song made on this phone its own id.
        case renamed
        /// The person signs out themselves, or somebody else signs in.
        case personLeft
    }

    /// Every order of six of the steps: the page that opens next shows the last words typed, unless they were saved or the person left since.
    func testNoOrderLosesWordsNorKeepsThemPastTheirEnd() {
        var tried = 0
        func walk(_ steps: [Step]) {
            guard steps.count < 6 else {
                check(steps)
                tried += 1
                return
            }
            for step in Step.allCases { walk(steps + [step]) }
        }
        walk([])
        XCTAssertEqual(tried, 117_649, "each order once")
    }

    private func check(_ steps: [Step]) {
        let drafts = Drafts()
        var isRenamed = false
        drafts.names = Drafts.Names(song: { $0 == "local" && isRenamed ? "server" : $0 })
        var id: String { isRenamed ? "server" : "local" }
        let other = drafts.draft(DraftKey(.text(song: "other")))
        var page: Draft?
        // Worked out from the steps alone: the words that are unsaved now.
        var words: String?
        for (index, step) in steps.enumerated() {
            switch step {
            case .open: page = page ?? drafts.draft(DraftKey(.text(song: id)))
            case .close: page = nil
            case .type:
                guard let page else { continue }
                page.keep("words \(index)", as: "words")
                words = "words \(index)"
            case .save:
                guard let page else { continue }
                page.done()
                words = nil
            case .otherIsDone:
                other.keep("other", as: "words")
                other.done()
            case .renamed: isRenamed = true
            case .personLeft:
                drafts.clear()
                words = nil
                // The app closes every page then.
                page = nil
            }
            guard drafts.heldDraft(DraftKey(.text(song: id)))?.value("words") == words, drafts.holdsWork(on: id) == (words != nil),
                drafts.held.count == (words == nil ? 0 : 1)
            else { return XCTFail("after \(steps[...index]): expected \(words ?? "nothing"), held \(drafts.held)") }
        }
    }

    // MARK: Single facts

    func testEachThingInEachGroupHasItsOwnWords() {
        let (drafts, groups) = (Drafts(), [UUID(), UUID(), nil])
        let things: [DraftKey.Thing] = [
            .text(song: "a"), .chart(song: "a"), .note(song: "a", section: 0, line: 1), .note(song: "a", section: 1, line: 0), .text(song: "b"), .newSong,
            .date(nil), .date("a"), .event("a"), .post, .form("a"),
        ]
        let keys = groups.flatMap { group in things.map { DraftKey($0, in: group) } }
        for (index, key) in keys.enumerated() { drafts.draft(key).keep(index, as: "words") }
        for (index, key) in keys.enumerated() { XCTAssertEqual(drafts.heldDraft(key)?.value("words"), index, "\(key)") }
    }

    func testAPageThatIsOnItsWayOutShowsWhatWasSavedWhileTheNextOneStartsAfresh() {
        let (drafts, key) = (Drafts(), DraftKey(.post))
        let page = drafts.draft(key)
        page.keep("typed", as: "words")
        page.done()
        XCTAssertEqual(page.value("words"), "typed")
        XCTAssertNil(drafts.draft(key).value("words") as String?)
    }

    func testWhatIsNoWorkIsNotHeld() {
        let (drafts, key) = (Drafts(), DraftKey(.chart(song: "a")))
        drafts.draft(key).keep("untouched", as: "chart", isWork: false)
        XCTAssertEqual(drafts.held, [])
        XCTAssertEqual(drafts.draft(key).value("chart"), "untouched", "the page finds it again")
    }

    func testDroppingAnImportEndsItsWordsAndNoOthers() {
        let drafts = Drafts()
        for thing: DraftKey.Thing in [.importReview, .pictureSong("1"), .newSong] { drafts.draft(DraftKey(thing)).keep("typed", as: "words") }
        drafts.endImport()
        XCTAssertEqual(drafts.held, [DraftKey(.newSong)])
    }

    func testClosingEditChartEndsWhatWasHalfTypedOverThatChartOnly() {
        let drafts = Drafts()
        let kept: [DraftKey.Thing] = [.inChart(song: "b", place: "0"), .note(song: "a", section: 0, line: 0)]
        for thing in kept + [.inChart(song: "a", place: "0")] { drafts.draft(DraftKey(thing)).keep("typed", as: "words") }
        drafts.endEditChart(of: "a")
        XCTAssertEqual(drafts.held, Set(kept.map { DraftKey($0) }))
    }

    /// Intent (PLS-1183's approved plan): typing no longer redraws the iPad shell, which reads which songs have work.
    func testOnlyTheFirstKeyTypedTellsWhoeverFollowsTheDrafts() {
        let drafts = Drafts()
        let draft = drafts.draft(DraftKey(.text(song: "a")))
        let redraws = Redraws()
        func follow() {
            withObservationTracking {
                _ = drafts.held
            } onChange: {
                redraws.count += 1
            }
        }
        follow()
        draft.keep("A", as: "words")
        XCTAssertEqual(redraws.count, 1)
        follow()
        draft.keep("Am", as: "words")
        XCTAssertEqual(redraws.count, 1)
    }

    private final class Redraws: @unchecked Sendable { var count = 0 }
}
