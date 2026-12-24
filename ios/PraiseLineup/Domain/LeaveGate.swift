import Foundation
import Observation
import SwiftUI

/// Where the app asks before a screen that holds unsaved work is left. The song editor, Edit chart, Combine and an open import review each say
/// whether they hold work; every way of leaving them (Back, a tap on another Library song or sidebar section on iPad, a tapped push or Getting
/// started step that changes the iPad section, a push that opens a page, an import review that arrives) goes through `request(_:)`, so each
/// asks the same question and none drops typed work unasked.
@MainActor @Observable
final class LeaveGate {
    /// The screens that can hold work, so one screen letting go never clears another's.
    enum Holder: Hashable { case songEditor, chartEdit, combine, importReview }

    /// Not observed, so a hold taken on a sitting's first change does not redraw the screens that only ask (the iPad shell).
    @ObservationIgnored private(set) var held: Set<Holder> = []
    /// Edit chart holds work: the one hold a screen draws from, as the iPad shell keeps an open chart while it lasts.
    private(set) var holdsChartEdit = false
    /// What happens once the person agrees to lose the work; nil when no question is up.
    private(set) var pending: (() -> Void)?

    var isAsking: Bool { pending != nil }
    var holdsWork: Bool { !held.isEmpty }

    /// A screen says whether it holds unsaved work now.
    func hold(_ holder: Holder, _ holds: Bool) {
        if holds { held.insert(holder) } else { held.remove(holder) }
        if holdsChartEdit != held.contains(.chartEdit) { holdsChartEdit = held.contains(.chartEdit) }
    }

    /// Does `proceed` at once when nothing is held; otherwise asks first and does it only when the person discards.
    func request(_ proceed: @escaping () -> Void) {
        guard holdsWork else {
            proceed()
            return
        }
        pending = proceed
    }

    /// The question was answered with Discard changes. Holds stay: a screen that goes away lets go of its own as it disappears, and one
    /// that stays up (an iPhone push opening a page in another tab, say) still holds its typed work, so the next way out asks again.
    func discard() {
        let proceed = pending
        pending = nil
        proceed?()
    }

    /// The question was answered with Keep editing.
    func keepEditing() { pending = nil }
}

extension View {
    /// Says to the gate, for as long as this screen is up, whether it holds work that leaving would lose.
    func holdsUnsavedWork(_ holder: LeaveGate.Holder, _ holds: Bool, in gate: LeaveGate) -> some View {
        self
            .onAppear { gate.hold(holder, holds) }
            .onChange(of: holds) { _, now in gate.hold(holder, now) }
            .onDisappear { gate.hold(holder, false) }
    }
}
