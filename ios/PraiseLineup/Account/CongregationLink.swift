import Foundation

/// Where the congregation's calendar link stands on the Members page (PLS-309): the church's one address that leaders share and church admins
/// turn on, renew or turn off. Not the Add my services to Calendar switch (`CalendarLink`). `handle(_:)` is the only place the state moves.
///
/// Every request carries the generation it was sent in. An answer from an older generation (another church, an older read, a read that a
/// change overtook) is dropped, so a slow answer never overwrites a newer one.
struct CongregationLink: Equatable {
    enum Change: Equatable { case turnOn, renew, turnOff }

    enum State: Equatable {
        /// The first read of this church is out.
        case loading
        /// The server has no link for this church.
        case absent
        /// The server's link, read just now.
        case link(URL)
        /// The last good link, kept because a later read failed: it may still work, so it stays shareable.
        case linkUnchecked(URL)
        /// No read has answered, so nothing is known; the person can try again.
        case unreachable
        /// One change is out. Taps on the rows wait; the rows show what stood before.
        case changing(Change)
    }

    enum Event: Equatable {
        /// The section appears, or the church under it changes.
        case opened(UUID?)
        case readAnswered(generation: Int, URL?)
        case readFailed(generation: Int)
        case retryTapped
        case changeTapped(Change)
        case changeAnswered(generation: Int, URL?)
        case changeFailed(generation: Int, words: String)
    }

    enum Effect: Equatable {
        case read(church: UUID, generation: Int)
        case change(Change, church: UUID, generation: Int)

        var church: UUID {
            switch self {
            case .read(let church, _), .change(_, let church, _): return church
            }
        }
    }

    private(set) var church: UUID?
    private(set) var state: State = .loading
    /// What this section's own last change said when it failed; any other request's failure never shows here.
    private(set) var failure: String?
    private var before: State = .loading
    private var generation = 0

    /// What the rows follow: the state that stood before a running change.
    var shown: State { if case .changing = state { return before } else { return state } }
    var isChanging: Bool { if case .changing = state { return true } else { return false } }
    /// The address a person may share, if one is known.
    var url: URL? {
        switch shown {
        case .link(let url), .linkUnchecked(let url): return url
        default: return nil
        }
    }

    mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .opened(let id):
            guard let id else {
                church = nil
                state = .absent
                failure = nil
                generation += 1
                return []
            }
            if id != church {
                church = id
                state = .loading
                before = .loading
                failure = nil
                return [read(id)]
            }
            if isChanging { return [] }
            return [read(id)]
        case .readAnswered(let gen, let url):
            guard gen == generation, !isChanging else { return [] }
            state = url.map(State.link) ?? .absent
        case .readFailed(let gen):
            guard gen == generation, !isChanging else { return [] }
            state = url.map(State.linkUnchecked) ?? .unreachable
        case .retryTapped:
            guard let church, !isChanging else { return [] }
            if state == .unreachable { state = .loading }
            failure = nil
            return [read(church)]
        case .changeTapped(let change):
            guard let church, !isChanging, allows(change) else { return [] }
            generation += 1
            before = state
            state = .changing(change)
            failure = nil
            return [.change(change, church: church, generation: generation)]
        case .changeAnswered(let gen, let url):
            guard gen == generation, case .changing(let change) = state else { return [] }
            if change == .turnOff { state = .absent } else if let url { state = .link(url) } else { state = .absent }
        case .changeFailed(let gen, let words):
            guard gen == generation, isChanging, let church else { return [] }
            // The server may have made the change even though its answer was lost: show what stood, say why, and read to be sure.
            state = before
            failure = words
            if case .link(let url) = state { state = .linkUnchecked(url) }
            return [read(church)]
        }
        return []
    }

    private func allows(_ change: Change) -> Bool {
        switch (change, state) {
        case (.turnOn, .absent), (.renew, .link), (.renew, .linkUnchecked), (.turnOff, .link), (.turnOff, .linkUnchecked): return true
        default: return false
        }
    }

    private mutating func read(_ church: UUID) -> Effect {
        generation += 1
        return .read(church: church, generation: generation)
    }
}
