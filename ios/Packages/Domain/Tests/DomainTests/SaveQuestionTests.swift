import XCTest

@testable import Domain

/// Intent: "A leader's change in Edit chart to a group's song, saved after the server ended their sign-in, is in the song and sent after the
/// same person signs in again, or the app asks about it". The page goes as the sign-in ends, so its work is asked about from here.
@MainActor
final class SaveQuestionTests: XCTestCase {
    private let gate = LeaveGate()
    private var question: SaveQuestion { gate.saveQuestion }
    private var saved: [String] = []
    private var ended: [String] = []
    private var answers: [SaveQuestion.Answer] = []

    private func work(_ change: String, isSaved: Bool = true) -> SaveQuestion.Work {
        SaveQuestion.Work(
            message: "not saved", done: { self.ended.append(change) },
            save: {
                if isSaved { self.saved.append(change) }
                return isSaved
            })
    }

    private func lostWork(_ words: String) -> SaveQuestion.Work {
        SaveQuestion.Work(message: "cannot be saved", words: words, done: { self.ended.append(words) }, save: nil)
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
        gate.signInEnds([work("Bm")])
        XCTAssertEqual(asked, "for 1 gone")
        XCTAssertEqual(saved, [], "nothing is saved unasked")
        question.handle(.answered(.save))
        question.handle(.answered(.save))
        XCTAssertEqual(saved, ["Bm"])
        XCTAssertEqual(ended, ["Bm"], "its draft goes")
        XCTAssertEqual(asked, "nothing")
    }

    func testDiscardedWorkIsNotSaved() {
        gate.signInEnds([work("Bm")])
        question.handle(.answered(.discard))
        XCTAssertEqual(saved, [])
        XCTAssertEqual(ended, ["Bm"])
        XCTAssertEqual(asked, "nothing")
    }

    /// Intent: "A draft stays until they save or discard it."
    func testWorkASaveCouldNotTakeKeepsItsDraft() {
        gate.signInEnds([work("Bm", isSaved: false)])
        question.handle(.answered(.save))
        XCTAssertEqual(ended, [])
        XCTAssertEqual(asked, "nothing")
    }

    /// Intent: "the Save your changes question never offers a Save that saves nothing: it says the words cannot be saved in the group".
    func testWorkNothingCanSaveIsAskedAboutAloneAndOffersNoSave() {
        gate.signInEnds([lostWork("Em"), work("Bm"), lostWork("G")])
        XCTAssertEqual(question.leftMessage, "not saved")
        XCTAssertNil(question.leftWords, "what can be saved goes first")
        question.handle(.answered(.save))
        XCTAssertEqual(saved, ["Bm"])
        XCTAssertEqual(ended, ["Bm"], "the words no Save took are still held")
        XCTAssertEqual(question.leftMessage, "cannot be saved")
        XCTAssertEqual(question.leftWords, "Em\n\nG")
        question.handle(.answered(.save))
        XCTAssertEqual(asked, "for 2 gone", "a Save that would save nothing answers nothing")
        question.handle(.answered(.discard))
        XCTAssertEqual(ended, ["Bm", "Em", "G"])
        XCTAssertEqual(asked, "nothing")
    }

    /// The question was up on the page when the phone heard of it: it loses its way back to the page, not the work.
    func testAQuestionThatIsUpIsAskedAgainWithoutThePage() {
        ask()
        XCTAssertEqual(asked, "on the page")
        gate.signInEnds([work("Bm")])
        XCTAssertEqual(answers, [.keepEditing], "the page stops asking")
        question.handle(.pageIsDone)
        question.handle(.answered(.keepEditing))
        XCTAssertEqual(asked, "for 1 gone", "neither the page as it closes nor a way back that is gone drops the work")
        question.handle(.answered(.save))
        XCTAssertEqual(saved, ["Bm"])
    }

    func testNoWorkIsNotAskedAbout() {
        gate.signInEnds([])
        XCTAssertEqual(asked, "nothing")
    }

    /// Several pages can have left unsaved work, and the server can end a sign-in only once.
    func testWorkOfTwoPagesIsOneQuestion() {
        let both = [work("Bm"), work("Em")]
        gate.signInEnds(both)
        XCTAssertEqual(asked, "for 2 gone")
        gate.signInEnds(both)
        XCTAssertEqual(asked, "for 2 gone", "the phone hears it a second time")
        question.handle(.answered(.save))
        XCTAssertEqual(saved.sorted(), ["Bm", "Em"])
    }

    /// Another page's work can be in the same question: without these words a deleted song would come back unasked.
    func testTheQuestionSaysThatSaveMakesANewSongWhicheverPageIsFirst() {
        let work = [work("Bm"), SaveQuestion.Work(message: "makes a new song", makesNewSong: true) { true }]
        for work in [work, work.reversed()] {
            let question = SaveQuestion()
            question.handle(.signInEnds(work))
            XCTAssertEqual(question.leftMessage, "makes a new song")
        }
    }

    func testTheWayOutThatWasAskedAboutGoesWithTheSignIn() {
        let draft = Draft()
        draft.keep("Bm", as: "words")
        gate.shows(draft, on: ObjectIdentifier(self))
        var left = false
        gate.request { left = true }
        gate.signInEnds([work("Bm")])
        XCTAssertFalse(gate.isAsking)
        gate.discard()
        XCTAssertFalse(left)
        XCTAssertTrue(draft.isHeld, "an answer to the question that went drops nothing")
        XCTAssertEqual(asked, "for 1 gone")
    }
}
