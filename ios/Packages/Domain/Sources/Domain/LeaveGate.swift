import Foundation
import Observation

/// Where the app asks before a screen that holds unsaved work is left. The song editor, Edit chart, Combine and an open import review each say
/// whether they hold work; every way of leaving them (Back, a tap on another Library song or sidebar section on iPad, a tapped push or Getting
/// started step that changes the iPad section, a push that opens a page, an import review that arrives) goes through `request(_:)`, so each
/// asks the same question and none drops typed work unasked.
@MainActor @Observable
public final class LeaveGate {
    /// The screens that can hold work, so one screen letting go never clears another's.
    public enum Holder: Hashable { case songEditor, chartEdit, combine, importReview }

    /// Not observed, so a hold taken on a sitting's first change does not redraw the screens that only ask (the iPad shell).
    @ObservationIgnored public private(set) var held: Set<Holder> = []
    /// Edit chart or the song's text editor holds work: the holds a screen draws from, as an open song page stays while they last, and so
    /// each observed on its own.
    public private(set) var holdsChartEdit = false
    public private(set) var holdsSongEditor = false
    /// What happens once the person agrees to lose the work; nil when no question is up.
    public private(set) var pending: (() -> Void)?

    public init() {}

    public var isAsking: Bool { pending != nil }
    public var holdsWork: Bool { !held.isEmpty }

    /// A screen says whether it holds unsaved work now.
    public func hold(_ holder: Holder, _ holds: Bool) {
        if holds { held.insert(holder) } else { held.remove(holder) }
        if holdsChartEdit != held.contains(.chartEdit) { holdsChartEdit = held.contains(.chartEdit) }
        if holdsSongEditor != held.contains(.songEditor) { holdsSongEditor = held.contains(.songEditor) }
    }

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
}
