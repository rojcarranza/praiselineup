import Foundation
import Observation

/// "Save your changes?" about unsaved work on a song, kept here and asked by the app's root so that the question outlives the page. The
/// server can end the sign-in while a page holds such work: the page then goes at once with its group, and an alert the page itself had put
/// up stays on screen with buttons that do nothing.
@MainActor @Observable
public final class SaveQuestion {
    /// What a page has to save. `save` holds all it needs, since the page may be gone by the time it runs.
    public struct Work {
        public let message: String
        /// The song was deleted since its page opened, so Save adds it again as a new one, and `message` says so.
        public let makesNewSong: Bool
        public let save: () -> Void

        public init(message: String, makesNewSong: Bool = false, save: @escaping () -> Void) {
            self.message = message
            self.makesNewSong = makesNewSong
            self.save = save
        }
    }

    public enum Answer { case save, discard, keepEditing }

    public enum State {
        case quiet
        /// An open page asks on its way out; it does what the answer says.
        case leaving(message: String, answer: (Answer) -> Void)
        /// The pages went with the sign-in. One question for all of their work, as an iPhone can hold some in two tabs.
        case left([Work])
    }

    public enum Event {
        case pageAsks(message: String, answer: (Answer) -> Void)
        /// The page no longer asks: it was answered, or it closed.
        case pageIsDone
        /// The server ended the sign-in, and every page is about to go; empty when none holds work.
        case signInEnds([Work])
        case answered(Answer)
    }

    public private(set) var state = State.quiet

    /// What the one question says about the work of pages that are gone. A deleted song never comes back unasked, so the words that say Save
    /// makes a new one go before those of any other page.
    public var leftMessage: String? {
        guard case .left(let work) = state else { return nil }
        return (work.first(where: \.makesNewSong) ?? work.first)?.message
    }

    /// The open pages that can hold work, asked only once the sign-in ended.
    @ObservationIgnored private var pages: [ObjectIdentifier: () -> Work?] = [:]

    init() {}

    /// Asks this page for the unsaved work it takes along when the sign-in ends, for as long as the page lives, also while another tab hides
    /// it.
    public func follow<Page: AnyObject>(_ page: Page, _ work: @escaping (Page) -> Work?) {
        pages[ObjectIdentifier(page)] = { [weak page] in page.flatMap(work) }
    }

    func signInEnds() {
        let work = pages.values.compactMap { $0() }
        pages = [:]
        handle(.signInEnds(work))
    }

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
            state = .quiet
            if picked == .save { for one in work { one.save() } }
        case (_, .signInEnds(let work)) where work.isEmpty: break
        case (.leaving(_, let answer), .signInEnds(let work)):
            answer(.keepEditing)
            state = .left(work)
        case (.left(let earlier), .signInEnds(let work)): state = .left(earlier + work)
        case (.quiet, .signInEnds(let work)): state = .left(work)
        }
    }
}
