import Domain
import SwiftUI

extension View {
    /// Says to the gate whether this screen holds work that leaving would lose: while it is up and, in a tab that keeps its pages
    /// (`keptTab`), while something else is in front of it.
    func holdsUnsavedWork(_ holder: LeaveGate.Holder, _ holds: Bool, in gate: LeaveGate) -> some View {
        modifier(UnsavedWork(holder: holder, holds: holds, gate: gate))
    }
}

extension EnvironmentValues {
    /// The iPhone tab this page is in, for the tabs whose pages the navigation model holds. Nil where a page goes together with its work, as
    /// on an iPad, whose sections take each other's place.
    @Entry var keptTab: LeaveGate.Tab?
}

private struct UnsavedWork: ViewModifier {
    let holder: LeaveGate.Holder
    let holds: Bool
    let gate: LeaveGate
    @Environment(\.keptTab) private var tab
    @State private var screen = HoldingScreen()

    func body(content: Content) -> some View {
        content
            .onAppear { tell(isUp: true) }
            .onChange(of: holds) { tell(isUp: screen.isUp) }
            .onDisappear { tell(isUp: false) }
    }

    private func tell(isUp: Bool) { screen.tell(gate, holder, holds, isUp: isUp, in: tab) }
}

/// One screen as the gate tells it from others of its kind. It lives as long as the page's own state, the unsaved work included: a page that
/// closes under another tab does not disappear again, so what it held is let go here.
@MainActor private final class HoldingScreen {
    private(set) var isUp = false
    private var letGo: () -> Void = {}

    func tell(_ gate: LeaveGate, _ holder: LeaveGate.Holder, _ holds: Bool, isUp: Bool, in tab: LeaveGate.Tab?) {
        self.isUp = isUp
        let me = ObjectIdentifier(self)
        gate.hold(holder, holds && isUp, by: me)
        gate.keep(holder, in: holds && !isUp ? tab : nil, by: me)
        letGo = {
            gate.hold(holder, false, by: me)
            gate.keep(holder, in: nil, by: me)
        }
    }

    isolated deinit { letGo() }
}
