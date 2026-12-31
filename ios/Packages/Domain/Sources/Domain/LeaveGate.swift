import Foundation
import Observation

/// Where the app asks before the person leaves a page with unsaved work on screen. The song editor, Edit chart, Combine and an open import
/// review each say which draft they show; every way of leaving them (Back, a tap on another Library song or sidebar section on iPad, a tapped
/// push or Getting started step that changes the iPad section, a push that opens a page, an import review that arrives) goes through
/// `request(_:)`, so each asks the same question and none discards typed work unasked. Work out of sight is not asked about: the page may close,
/// and the app keeps its draft (`Drafts`).
@MainActor @Observable
public final class LeaveGate {
    /// Not observed, so work taken up on a sitting's first change does not redraw the screens that only ask (the iPad shell).
    @ObservationIgnored private var onScreen: [ObjectIdentifier: Draft] = [:]
    /// The question that is up: what happens once the person agrees to lose the work.
    private var question: (() -> Void)?
    /// Whether to save, where a song's page asks that instead.
    public let saveQuestion = SaveQuestion()

    /// Whether the move under way was asked about and answered with Discard changes: the page it leaves still shows the words that went, so
    /// no page may open over it.
    public private(set) var isDiscarding = false

    public init() {}

    public var isAsking: Bool { question != nil }
    public var holdsWork: Bool { onScreen.values.contains(where: \.isHeld) }

    /// A page came up with this draft, or with nil went out of sight. `page` tells two of a kind apart: the one that comes to the front says so
    /// before the other one goes.
    public func shows(_ draft: Draft?, on page: ObjectIdentifier) { onScreen[page] = draft }

    /// Does `proceed` at once when no unsaved work is on screen; otherwise asks first and does it only when the person discards.
    public func request(_ proceed: @escaping () -> Void) {
        guard holdsWork else { return proceed() }
        question = proceed
    }

    /// The question was answered with Discard changes. The drafts are done before the move, or the move would find them and keep their page.
    public func discard() {
        guard let proceed = question else { return }
        question = nil
        for draft in onScreen.values where draft.isHeld { draft.done() }
        isDiscarding = true
        defer { isDiscarding = false }
        proceed()
    }

    /// The question was answered with Keep editing.
    public func keepEditing() { question = nil }

    /// The server ended the sign-in: the pages are about to go, and where they were being left for goes with them. `work` is what their drafts
    /// hold that the person can still answer about.
    public func signInEnds(_ work: [SaveQuestion.Work]) {
        keepEditing()
        saveQuestion.handle(.signInEnds(work))
    }
}
