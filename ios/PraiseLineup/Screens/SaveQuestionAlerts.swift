import Domain
import SwiftUI

extension View {
    /// Asks "Save your changes?" for the pages below. `waits` holds the question back, as while a set plays.
    func saveQuestionAlerts(_ question: SaveQuestion, waits: @escaping () -> Bool) -> some View {
        modifier(SaveQuestionAlerts(question: question, waits: waits))
    }
}

extension SaveQuestion.Work {
    /// Work on a song that was deleted since its page opened, once that page is gone. An open page asks this after Save.
    static func onDeletedSong(done: @escaping () -> Void, save: @escaping () -> Bool) -> Self {
        Self(message: RemovedSongWords.message(canSave: true), makesNewSong: true, done: done, save: save)
    }

    /// Work on a song whose group this person can no longer add songs to: there is nowhere to save it, only its words to copy.
    static func thatNothingSaves(words: String, done: @escaping () -> Void) -> Self {
        Self(message: RemovedSongWords.message(canSave: false), words: words, done: done, save: nil)
    }
}

/// Three alerts, since SwiftUI never changes the buttons of one that is up: a page that goes takes Keep editing away.
private struct SaveQuestionAlerts: ViewModifier {
    let question: SaveQuestion
    let waits: () -> Bool

    private var leaving: String? { if case .leaving(let message, _) = question.state, !waits() { message } else { nil } }
    private var left: String? { waits() || question.leftWords != nil ? nil : question.leftMessage }
    /// Work that nothing can save, with its words.
    private var stranded: (message: String, words: String)? {
        guard !waits(), let message = question.leftMessage, let words = question.leftWords else { return nil }
        return (message, words)
    }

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
            .alert("This song was removed", isPresented: Binding(get: { stranded != nil }, set: { _ in }), presenting: stranded) { work in
                Button("Copy the words", role: .cancel) {
                    UIPasteboard.general.string = work.words
                    question.handle(.answered(.discard))
                }
                Button("Discard changes", role: .destructive) { question.handle(.answered(.discard)) }
            } message: {
                Text($0.message)
            }
    }
}
