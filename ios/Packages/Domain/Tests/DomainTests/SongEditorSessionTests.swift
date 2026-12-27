import Observation
import XCTest

@testable import Domain

/// Intent (PLS-492 plan, change 13 Song editor; captain's answers recorded in docs/state-machines/build-plan.md): typed changes in the song
/// editor are never dropped without a question, and saving a song someone removed asks before it makes a new song. PLS-529: a key, tempo or
/// time typed into the chart is read once, so a later pick holds.
@MainActor
final class SongEditorSessionTests: XCTestCase {
    private func opened(_ mode: SongEditorSession.Mode = .edit("song-1")) -> SongEditorSession {
        var draft = SongEditorDraft()
        draft.title = "Amazing Grace"
        return SongEditorSession(mode: mode, opening: draft)
    }

    private func typed(_ session: inout SongEditorSession, _ text: String) {
        var draft = session.opening
        draft.text = text
        _ = session.handle(.changed(draft))
    }

    func testNothingTypedHoldsNoWork() {
        XCTAssertFalse(opened().hasUnsavedWork)
    }

    func testTypingHoldsWorkAndTypingItAwayReleasesIt() {
        var session = opened()
        typed(&session, "[G]Amazing")
        XCTAssertTrue(session.hasUnsavedWork, "a typed chart is unsaved work, so Back and a Library tap ask")
        typed(&session, "")
        XCTAssertFalse(session.hasUnsavedWork, "back to the draft it opened with holds nothing")
    }

    func testSavingAnExistingSongWritesOverIt() {
        var session = opened()
        typed(&session, "[G]Amazing")
        XCTAssertEqual(session.handle(.save(songThere: true)), [.write(asNew: false)])
        _ = session.handle(.written)
        XCTAssertFalse(session.hasUnsavedWork, "a saved editor does not ask on its way out")
    }

    func testSavingASongRemovedWhileOpenAsksBeforeMakingANewSong() {
        var session = opened()
        typed(&session, "[G]Amazing")
        XCTAssertEqual(session.handle(.save(songThere: false)), [], "no write until the person says so")
        XCTAssertTrue(session.isAskingToSaveAsNew)
        XCTAssertTrue(session.hasUnsavedWork)
        XCTAssertEqual(session.handle(.saveAsNewConfirmed), [.write(asNew: true)])
    }

    func testKeepEditingAfterTheSaveQuestionKeepsTheWork() {
        var session = opened()
        typed(&session, "[G]Amazing")
        _ = session.handle(.save(songThere: false))
        _ = session.handle(.keepEditing)
        XCTAssertFalse(session.isAskingToSaveAsNew)
        XCTAssertTrue(session.hasUnsavedWork)
    }

    func testANewSongSavesWithoutAQuestion() {
        var session = opened(.new)
        typed(&session, "[G]Amazing")
        XCTAssertEqual(session.handle(.save(songThere: false)), [.write(asNew: true)])
    }

    func testRestoreOverTypedChangesAsksFirst() {
        var session = opened()
        var version = session.opening
        version.title = "Older title"
        typed(&session, "[G]Amazing")
        XCTAssertEqual(session.handle(.restore(version)), [], "typed changes are not replaced unasked")
        XCTAssertTrue(session.isAskingToRestore)
        XCTAssertEqual(session.handle(.restoreConfirmed), [.replaceDraft(version)])
    }

    func testRestoreOverNothingTypedReplacesAtOnce() {
        var session = opened()
        var version = session.opening
        version.title = "Older title"
        XCTAssertEqual(session.handle(.restore(version)), [.replaceDraft(version)])
    }

    // MARK: The gate every way out goes through

    func testTheGateDoesNotAskWhenNothingIsHeld() {
        let gate = LeaveGate()
        var left = false
        gate.request { left = true }
        XCTAssertTrue(left)
        XCTAssertFalse(gate.isAsking)
    }

    func testTheGateAsksAndOnlyDiscardLeaves() {
        let gate = LeaveGate()
        gate.hold(.songEditor, true)
        var left = false
        gate.request { left = true }
        XCTAssertFalse(left, "an iPad Library tap over typed work does not replace the editor")
        XCTAssertTrue(gate.isAsking)
        gate.keepEditing()
        XCTAssertFalse(left)
        XCTAssertTrue(gate.holdsWork, "Keep editing keeps the work held")
        gate.request { left = true }
        gate.discard()
        XCTAssertTrue(left)
        gate.hold(.songEditor, false)
        XCTAssertFalse(gate.holdsWork, "the editor lets go as it disappears")
    }

    func testDiscardKeepsTheHoldOfAScreenThatStaysUp() {
        let gate = LeaveGate()
        gate.hold(.songEditor, true)
        gate.request {}
        gate.discard()
        XCTAssertTrue(gate.holdsWork, "an editor the move left on screen still holds its typed work")
        var left = false
        gate.request { left = true }
        XCTAssertFalse(left, "so the next way out asks again")
        XCTAssertTrue(gate.isAsking)
    }

    func testOneScreenLettingGoDoesNotClearAnothers() {
        let gate = LeaveGate()
        gate.hold(.songEditor, true)
        gate.hold(.chartEdit, true)
        gate.hold(.songEditor, false)
        XCTAssertTrue(gate.holdsWork, "Edit chart still holds its changes")
    }

    /// Intent (issue #1534): an iPhone can have Edit chart open in each of two tabs, and work that waits under another tab is not on screen, so
    /// nothing asks about it.
    func testWorkUnderAnotherTabIsKnownByItsTabAndNotAskedAbout() {
        let gate = LeaveGate()
        let (home, library) = (NSObject(), NSObject())
        gate.hold(.chartEdit, true, by: ObjectIdentifier(home))
        gate.hold(.chartEdit, true, by: ObjectIdentifier(library))
        gate.hold(.chartEdit, false, by: ObjectIdentifier(home))
        gate.keep(.chartEdit, in: .home, by: ObjectIdentifier(home))
        XCTAssertTrue(gate.holdsWork, "the Library's Edit chart came to the front with its own changes")
        XCTAssertTrue(gate.keepsSongWork(in: .home))
        XCTAssertFalse(gate.keepsSongWork(in: .library))
        gate.hold(.chartEdit, false, by: ObjectIdentifier(library))
        var left = false
        gate.request { left = true }
        XCTAssertTrue(left, "the work under the other tab is not lost by leaving this one")
        gate.keep(.chartEdit, in: nil, by: ObjectIdentifier(home))
        XCTAssertFalse(gate.keepsSongWork(in: .home))
    }

    /// Intent (issue #1549): an unsaved change in the first tab "is still there, or asked about, when another tab is in front and the person
    /// taps a push for a date".
    func testAMoveThatClosesAHiddenPageAsksAboutItsWork() {
        let gate = LeaveGate()
        let page = NSObject()
        gate.keep(.chartEdit, in: .home, by: ObjectIdentifier(page))
        var left = 0
        gate.request(closing: [.library]) { left += 1 }
        XCTAssertEqual(left, 1, "the page that closes holds no work")
        gate.request(closing: [.home]) { left += 1 }
        XCTAssertEqual(left, 1)
        XCTAssertTrue(gate.isAsking)
        XCTAssertEqual(gate.asksAboutHiddenWork, [.home])
        gate.keepEditing()
        XCTAssertFalse(gate.isAsking)
        XCTAssertTrue(gate.keepsSongWork(in: .home), "Keep editing keeps the work")
        gate.request(closing: [.home]) {
            XCTAssertFalse(gate.keepsSongWork(in: .home), "or the move would find the work and keep its page")
            left += 1
        }
        gate.discard()
        XCTAssertEqual(left, 2)
        XCTAssertFalse(gate.isAsking)
    }

    /// Intent (PLS-1183's approved plan): the editor's first change no longer redraws the iPad shell. The shell redraws from what it reads of
    /// the gate, so a hold of the editor's must leave that unchanged, and Edit chart's, which keeps an open chart, must change it.
    func testOnlyEditChartsHoldChangesWhatTheShellDrawsFrom() {
        let gate = LeaveGate()
        let redraws = Redraws()
        withObservationTracking {
            _ = gate.holdsChartEdit
        } onChange: {
            redraws.count += 1
        }
        gate.hold(.songEditor, true)
        XCTAssertEqual(redraws.count, 0, "the editor's hold redraws nothing")
        XCTAssertFalse(gate.holdsChartEdit)
        gate.hold(.chartEdit, true)
        XCTAssertEqual(redraws.count, 1, "Edit chart's hold redraws the shell")
        XCTAssertTrue(gate.holdsChartEdit)
        gate.hold(.chartEdit, false)
        XCTAssertFalse(gate.holdsChartEdit)
    }

    private final class Redraws: @unchecked Sendable { var count = 0 }

    // MARK: A typed key, tempo or time line is read once (PLS-529)

    func testAPickedKeyHoldsAfterMoreTyping() {
        var draft = SongEditorDraft()
        draft.text = "{key: Eb}\n[Eb]Amazing"
        draft.textChanged()
        XCTAssertEqual(draft.key, "E♭", "the typed key line fills the key once")
        draft.key = "G"
        draft.text += " grace"
        draft.textChanged()
        XCTAssertEqual(draft.key, "G", "a later pick holds; the line already in the text is not read again")
    }

    func testAPickedTempoAndTimeHoldAfterMoreTyping() {
        var draft = SongEditorDraft()
        draft.text = "{tempo: 100}\n{time: 6/8}\n[G]Amazing"
        draft.textChanged()
        XCTAssertEqual(draft.bpm, 100)
        XCTAssertEqual(draft.time, "6/8")
        draft.bpm = 72
        draft.time = "3/4"
        draft.text += " grace"
        draft.textChanged()
        XCTAssertEqual(draft.bpm, 72)
        XCTAssertEqual(draft.time, "3/4")
    }

    func testChangingATypedKeyLineIsReadAgain() {
        var draft = SongEditorDraft()
        draft.text = "{key: Eb}"
        draft.textChanged()
        draft.key = "G"
        draft.text = "{key: A}"
        draft.textChanged()
        XCTAssertEqual(draft.key, "A", "a line the person edited is a new line")
    }
}
