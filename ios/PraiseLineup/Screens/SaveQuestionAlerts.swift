import Domain
import SwiftUI

extension View {
    /// Asks "Save your changes?" for the pages below. `waits` holds the question back, as while a set plays.
    func saveQuestionAlerts(_ question: SaveQuestion, waits: @escaping () -> Bool) -> some View {
        modifier(SaveQuestionAlerts(question: question, waits: waits))
    }
}

/// Two alerts, since SwiftUI never changes the buttons of one that is up: a page that goes takes Keep editing away.
private struct SaveQuestionAlerts: ViewModifier {
    let question: SaveQuestion
    let waits: () -> Bool

    private var leaving: String? { if case .leaving(let message, _) = question.state, !waits() { message } else { nil } }
    private var left: String? { if case .left(let work) = question.state, !waits() { work.first?.message } else { nil } }

    func body(content: Content) -> some View {
        content
            // An alert, not a dialog: a dialog opens as a popover over the chart and leaves out Keep editing.
            .alert("Save your changes?", isPresented: Binding(get: { leaving != nil }, set: { _ in }), presenting: leaving) { _ in
                Button("Save") { question.handle(.answered(.save)) }
                Button("Discard changes", role: .destructive) { question.handle(.answered(.discard)) }
                Button("Keep editing", role: .cancel) { question.handle(.answered(.keepEditing)) }
            } message: {
                Text($0)
            }
            // Without a cancel button SwiftUI adds its own, which would drop the work without an answer.
            .alert("Save your changes?", isPresented: Binding(get: { left != nil }, set: { _ in }), presenting: left) { _ in
                Button("Save", role: .cancel) { question.handle(.answered(.save)) }
                Button("Discard changes", role: .destructive) { question.handle(.answered(.discard)) }
            } message: {
                Text($0)
            }
    }
}
