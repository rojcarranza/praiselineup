import Foundation
import Observation

/// "Save your changes?" about unsaved work on a song, kept here and asked by the app's root so that the question outlives the page. The
/// server can end the sign-in while a page holds such work: the page then goes at once with its group, and an alert the page itself had put
/// up stays on screen with buttons that do nothing.
@MainActor @Observable
public final class SaveQuestion {
    /// Unsaved work to ask about. The closures hold all they need, since the page may be gone by the time they run.
    public struct Work {
        public let message: String
        /// The song was deleted since its page opened, so Save adds it again as a new one, and `message` says so.
        public let makesNewSong: Bool
        /// What the person typed, for them to copy where nothing can save it.
        public let words: String
        /// Says whether it saved. Nil when nothing can save it: `message` says why, and no Save is offered.
        public let save: (() -> Bool)?
        /// The work was saved or discarded: its draft goes.
        let done: () -> Void

        public init(message: String, makesNewSong: Bool = false, words: String = "", done: @escaping () -> Void = {}, save: (() -> Bool)?) {
            self.message = message
            self.makesNewSong = makesNewSong
            self.words = words
            self.done = done
            self.save = save
        }
    }

    public enum Answer { case save, discard, keepEditing }

    public enum State {
        case quiet
        /// An open page asks on its way out; it does what the answer says.
        case leaving(message: String, answer: (Answer) -> Void)
        /// The pages went with the sign-in. One question for all of their work that can be saved, then one for what cannot.
        case left([Work])
    }

    public enum Event {
        case pageAsks(message: String, answer: (Answer) -> Void)
        /// The page no longer asks: it was answered, or it closed.
        case pageIsDone
        /// The server ended the sign-in, and every page is about to go; empty when no draft has work to ask about.
        case signInEnds([Work])
        case answered(Answer)
    }

    public private(set) var state = State.quiet

    /// The work the question is about now: what can be saved goes first, and what cannot is never lost behind another one's Save.
    private var asked: [Work] {
        guard case .left(let work) = state else { return [] }
        let saved = work.filter { $0.save != nil }
        return saved.isEmpty ? work : saved
    }

    /// What the question says about the work of pages that are gone. A deleted song never comes back unasked, so the words that say Save
    /// makes a new one go before those of any other page.
    public var leftMessage: String? { (asked.first(where: \.makesNewSong) ?? asked.first)?.message }

    /// What nothing can save, for the person to copy; nil while the question offers Save.
    public var leftWords: String? {
        guard !asked.isEmpty, asked.allSatisfy({ $0.save == nil }) else { return nil }
        return asked.map(\.words).joined(separator: "\n\n")
    }

    init() {}

    /// The one place the state changes.
    public func handle(_ event: Event) {
        switch (state, event) {
        case (.left, .pageAsks), (.left, .pageIsDone), (.left, .answered(.keepEditing)), (.quiet, .answered): break
        case (_, .pageAsks(let message, let answer)): state = .leaving(message: message, answer: answer)
        case (_, .pageIsDone): state = .quiet
        case (.leaving(_, let answer), .answered(let picked)):
            state = .quiet
            answer(picked)
        case (.left(let work), .answered(let picked)):
            let answered = asked
            let savable = answered.contains { $0.save != nil }
            guard savable || picked == .discard else { break }
            let rest = savable ? work.filter { $0.save == nil } : []
            state = rest.isEmpty ? .quiet : .left(rest)
            for one in answered {
                // What a Save could not take stays in the app.
                if picked != .save || one.save?() == true { one.done() }
            }
        case (_, .signInEnds(let work)) where work.isEmpty: break
        case (.leaving(_, let answer), .signInEnds(let work)):
            answer(.keepEditing)
            state = .left(work)
        // The drafts asked about are held until the answer, so `work` has them again.
        case (.left, .signInEnds(let work)), (.quiet, .signInEnds(let work)): state = .left(work)
        }
    }
}
