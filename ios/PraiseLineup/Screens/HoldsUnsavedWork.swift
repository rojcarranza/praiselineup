import Domain
import SwiftUI

extension View {
    /// Says to the gate, for as long as this screen is up, whether it holds work that leaving would lose.
    func holdsUnsavedWork(_ holder: LeaveGate.Holder, _ holds: Bool, in gate: LeaveGate) -> some View {
        self
            .onAppear { gate.hold(holder, holds) }
            .onChange(of: holds) { _, now in gate.hold(holder, now) }
            .onDisappear { gate.hold(holder, false) }
    }
}
