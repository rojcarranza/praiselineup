import Foundation
import Observation

/// Where the app asks before a screen that holds unsaved work is left. The song editor, Edit chart, Combine and an open import review each say
/// whether they hold work; every way of leaving them (Back, a tap on another Library song or sidebar section on iPad, a tapped push or Getting
/// started step that changes the iPad section, a push that opens a page, an import review that arrives) goes through `request(_:)`, so each
/// asks the same question and none drops typed work unasked. It asks only about work on screen; it also knows of a song's work that waits in
/// a tab of the iPhone while something else is in front, so that page is not closed under the person.
@MainActor @Observable
public final class LeaveGate {
    /// The screens that can hold work, so one screen letting go never clears another's.
    public enum Holder: Hashable {
        case songEditor, chartEdit, combine, importReview

        /// The work is on the song of an open song page.
        public var isSongWork: Bool { self == .chartEdit || self == .songEditor }
    }
    /// The iPhone's tabs whose pages wait while another tab is in front.
    public enum Tab: Hashable { case home, library }
    private struct Hold: Hashable {
        let holder: Holder
        let screen: ObjectIdentifier?
    }

    /// Not observed, so a hold taken on a sitting's first change does not redraw the screens that only ask (the iPad shell).
    @ObservationIgnored private var held: Set<Hold> = []
    /// Edit chart or the song's text editor holds work: the holds a screen draws from, as an open song page stays while they last, and so
    /// each observed on its own.
    public private(set) var holdsChartEdit = false
    public private(set) var holdsSongEditor = false
    /// The song pages out of sight with unsaved work, by screen. It changes when a page goes out of sight or comes back, never as one types.
    private var kept: [ObjectIdentifier: Tab] = [:]
    /// What happens once the person agrees to lose the work; nil when no question is up.
    public private(set) var pending: (() -> Void)?
    /// Whether to save, where a song's page asks that instead.
    public let saveQuestion = SaveQuestion()

    public init() {}

    public var isAsking: Bool { pending != nil }
    public var holdsWork: Bool { !held.isEmpty }

    /// A screen that is up says whether it holds unsaved work now. `screen` tells two of a kind apart: an iPhone can have Edit chart open in
    /// each of two tabs, and the one that comes to the front says so before the other one lets go.
    public func hold(_ holder: Holder, _ holds: Bool, by screen: ObjectIdentifier? = nil) {
        let hold = Hold(holder: holder, screen: screen)
        if holds { held.insert(hold) } else { held.remove(hold) }
        let (chartEdit, songEditor) = (isHeld(.chartEdit), isHeld(.songEditor))
        if holdsChartEdit != chartEdit { holdsChartEdit = chartEdit }
        if holdsSongEditor != songEditor { holdsSongEditor = songEditor }
    }

    private func isHeld(_ holder: Holder) -> Bool { held.contains { $0.holder == holder } }

    /// A song page with unsaved work went out of sight in this tab; nil once it is back, saved or gone.
    public func keep(_ screen: ObjectIdentifier, in tab: Tab?) {
        if kept[screen] != tab { kept[screen] = tab }
    }

    /// Whether a song page out of sight in this tab holds unsaved work.
    public func keepsSongWork(in tab: Tab) -> Bool { kept.values.contains(tab) }

    /// Does `proceed` at once when nothing is held; otherwise asks first and does it only when the person discards.
    public func request(_ proceed: @escaping () -> Void) {
        guard holdsWork else {
            proceed()
            return
        }
        pending = proceed
    }

    /// The question was answered with Discard changes. Holds stay: a screen that goes away lets go of its own as it disappears, and one
    /// that stays up (an iPhone push opening a page in another tab, say) still holds its typed work, so the next way out asks again.
    public func discard() {
        let proceed = pending
        pending = nil
        proceed?()
    }

    /// The question was answered with Keep editing.
    public func keepEditing() { pending = nil }

    /// The server ended the sign-in: the pages are about to go, and where they were being left for goes with them.
    public func signInEnds() {
        keepEditing()
        saveQuestion.signInEnds()
    }
}
