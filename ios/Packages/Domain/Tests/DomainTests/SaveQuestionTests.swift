import XCTest

@testable import Domain

/// Intent: "A leader's change in Edit chart to a group's song, saved after the server ended their sign-in, is in the song and sent after the
/// same person signs in again, or the app asks about it". The page goes as the sign-in ends, so its work is asked about from here.
@MainActor
final class SaveQuestionTests: XCTestCase {
    private final class Page {
        var change: String?
        init(_ change: String?) { self.change = change }
    }

    private let gate = LeaveGate()
    private var question: SaveQuestion { gate.saveQuestion }
    private var saved: [String] = []
    private var answers: [SaveQuestion.Answer] = []

    private func open(_ change: String?) -> Page {
        let page = Page(change)
        question.follow(page) { page in page.change.map { change in .init(message: "not saved") { self.saved.append(change) } } }
        return page
    }

    private func ask() { question.handle(.pageAsks(message: "not saved") { self.answers.append($0) }) }

    private var asked: String {
        switch question.state {
        case .quiet: "nothing"
        case .leaving: "on the page"
        case .left(let work): "for \(work.count) gone"
        }
    }

    func testAChangeWhosePageGoesWithTheSignInIsAskedAboutAndSavedOnce() {
        var page: Page? = open("Bm")
        gate.signInEnds()
        page = nil
        XCTAssertNil(page)
        XCTAssertEqual(asked, "for 1 gone")
        XCTAssertEqual(saved, [], "nothing is saved unasked")
        question.handle(.answered(.save))
        question.handle(.answered(.save))
        XCTAssertEqual(saved, ["Bm"])
        XCTAssertEqual(asked, "nothing")
    }

    func testDiscardedWorkIsNotSaved() {
        let page = open("Bm")
        gate.signInEnds()
        question.handle(.answered(.discard))
        XCTAssertEqual(saved, [])
        XCTAssertEqual(asked, "nothing")
        withExtendedLifetime(page) {}
    }

    /// The question was up on the page when the phone heard of it: it loses its way back to the page, not the work.
    func testAQuestionThatIsUpIsAskedAgainWithoutThePage() {
        let page = open("Bm")
        ask()
        XCTAssertEqual(asked, "on the page")
        gate.signInEnds()
        XCTAssertEqual(answers, [.keepEditing], "the page stops asking")
        question.handle(.pageIsDone)
        question.handle(.answered(.keepEditing))
        XCTAssertEqual(asked, "for 1 gone", "neither the page as it closes nor a way back that is gone drops the work")
        question.handle(.answered(.save))
        XCTAssertEqual(saved, ["Bm"])
        withExtendedLifetime(page) {}
    }

    func testAPageWithNothingToSaveAndAPageThatClosedAreNotAskedAbout() {
        let clean = open(nil)
        _ = open("closed")
        gate.signInEnds()
        XCTAssertEqual(asked, "nothing")
        withExtendedLifetime(clean) {}
    }

    /// An iPhone can hold unsaved work in the Home and Library tabs, and the server can end a sign-in only once.
    func testWorkInTwoTabsIsOneQuestion() {
        let (home, library) = (open("Bm"), open("Em"))
        gate.signInEnds()
        XCTAssertEqual(asked, "for 2 gone")
        gate.signInEnds()
        XCTAssertEqual(asked, "for 2 gone", "the phone hears it a second time")
        question.handle(.answered(.save))
        XCTAssertEqual(saved.sorted(), ["Bm", "Em"])
        withExtendedLifetime((home, library)) {}
    }

    /// Another page's work can be in the same question: without these words a deleted song would come back unasked.
    func testTheQuestionSaysThatSaveMakesANewSongWhicheverPageIsFirst() {
        let work = [SaveQuestion.Work(message: "not saved") {}, SaveQuestion.Work(message: "makes a new song", makesNewSong: true) {}]
        for work in [work, work.reversed()] {
            let question = SaveQuestion()
            question.handle(.signInEnds(work))
            XCTAssertEqual(question.leftMessage, "makes a new song")
        }
    }

    func testTheWayOutThatWasAskedAboutGoesWithTheSignIn() {
        var left = false
        gate.hold(.chartEdit, true)
        gate.request { left = true }
        gate.signInEnds()
        XCTAssertFalse(gate.isAsking)
        gate.discard()
        XCTAssertFalse(left)
    }

    /// The song waits in Home while another tab is in front, and a tapped push has asked about it (issue #1549). Both questions are about one
    /// change, and only the one that outlives the page can still save it.
    func testAQuestionAboutASongUnderAnotherTabGivesWayToTheOneThatCanStillSave() {
        let page = open("Bm")
        gate.keep(.chartEdit, in: .home, by: ObjectIdentifier(page))
        var moved = false
        gate.request(closing: [.home]) { moved = true }
        XCTAssertEqual(gate.asksAboutHiddenWork, [.home])
        gate.signInEnds()
        XCTAssertFalse(gate.isAsking)
        XCTAssertEqual(gate.asksAboutHiddenWork, [])
        XCTAssertEqual(asked, "for 1 gone")
        gate.discard()
        XCTAssertFalse(moved, "the push went with the question")
        question.handle(.answered(.save))
        XCTAssertEqual(saved, ["Bm"])
    }
}
