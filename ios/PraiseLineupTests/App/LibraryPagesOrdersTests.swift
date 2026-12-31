// `LibraryPagesOrdersTests` (every order of up to five things that open, move or close the Library's pages, an import review's among them; and
// of up to seven with unsaved chords in two tabs of an iPhone, whichever the review is opened from)

import Domain
import XCTest

@testable import PraiseLineup

/// Intent (issue #1567): "saving an import review that was opened over a Library page with unsaved work keeps that page and its work". A
/// page keeps its work for as long as the stack keeps the page, on the song it shows. The rules, each held after every step of every order:
/// 1. Saving an import review closes the review alone: what it was opened over shows again, on the song it showed.
/// 2. A review opened over a page changes nothing under it. One opened in the pages' place, as on an iPad, leaves the list when it is saved.
/// 3. Only the steps that open or close a Library page change the Library's pages: another tab and back does not.
@MainActor
final class LibraryPagesOrdersTests: XCTestCase {
    private enum Step: String, CaseIterable {
        case phoneOpensHoly, phoneOpensCombine, padOpensFount, padOpensCombine, nextIsFount, nextIsHoly
        case reviewOpensOverIt, reviewTakesItsPlace, reviewSaved, back, toTools, toLibrary, signOut
    }

    /// A page the rules say is open, worked out from what happened and never from the place.
    private enum Page: Equatable, CustomStringConvertible {
        case song(opened: String, shown: String)
        case combine, review

        var description: String {
            switch self {
            case .song(let opened, let shown): opened == shown ? shown : "\(shown), opened as \(opened)"
            case .combine: "Combine"
            case .review: "the review"
            }
        }
    }

    private let review = LibraryRoute.importReview(ImportReview(), .mine)
    private let facts = NavFacts(
        home: { .thisSunday }, group: { nil }, nextDate: { "sun-1" }, currentSongID: { $0 }, songExists: { _ in true }, setlistHolds: { _, _ in true },
        hasDraft: { _ in false }, isInGroup: { _ in true })
    private var orders = 0

    override func setUp() async throws {
        // One broken rule breaks thousands of orders; the first says which steps it takes.
        continueAfterFailure = false
    }

    func testEveryOrderOfFiveSteps() {
        walk(AppPlace(), [], [])
        XCTAssertGreaterThan(orders, 10_000, "the walk skipped steps a person can take")
    }

    private func walk(_ place: AppPlace, _ pages: [Page], _ done: [Step]) {
        guard done.count < 5 else { return }
        for step in Step.allCases {
            var pages = pages
            guard let next = take(step, place, &pages) else { continue }
            let order = done + [step]
            check(next, pages, order)
            orders += 1
            walk(next, pages, order)
        }
    }

    /// The place after `step`, with what the rules say is open; nil when the step cannot be taken from here.
    private func take(_ step: Step, _ place: AppPlace, _ pages: inout [Page]) -> AppPlace? {
        func move(_ event: AppPlace.Event) -> AppPlace { place.after(event, facts) }
        switch step {
        // An iPhone's list is in front only while no page is over it.
        case .phoneOpensHoly:
            guard pages.isEmpty else { return nil }
            pages = [.song(opened: "holy", shown: "holy")]
            return move(.libraryOpened(.song("holy"), onTop: true))
        case .phoneOpensCombine:
            guard pages.isEmpty else { return nil }
            pages = [.combine]
            return move(.libraryOpened(.combine(.mine), onTop: true))
        // An iPad's list stays beside the page, and a tap on the song that shows keeps its page.
        case .padOpensFount:
            if case .song(_, "fount")? = pages.last {} else { pages = [.song(opened: "fount", shown: "fount")] }
            return move(.libraryOpened(.song("fount"), onTop: false))
        case .padOpensCombine:
            if pages.last != .combine { pages = [.combine] }
            return move(.libraryOpened(.combine(.mine), onTop: false))
        case .nextIsFount, .nextIsHoly:
            guard case .song(let opened, _)? = pages.last else { return nil }
            let song = step == .nextIsFount ? "fount" : "holy"
            pages[pages.count - 1] = .song(opened: opened, shown: song)
            return move(.libraryMoved(song))
        // One import runs at a time.
        case .reviewOpensOverIt, .reviewTakesItsPlace:
            guard !pages.contains(.review) else { return nil }
            let over = step == .reviewOpensOverIt
            pages = (over ? pages : []) + [.review]
            return move(.libraryOpened(review, onTop: over))
        case .reviewSaved:
            guard pages.last == .review else { return nil }
            pages.removeLast()
            return move(.reviewClosed)
        case .back:
            guard !pages.isEmpty else { return nil }
            pages.removeLast()
            return move(.libraryStack(place.library.stack(facts).dropLast()))
        case .toTools: return move(.tab(.tools))
        case .toLibrary: return move(.tab(.library))
        case .signOut:
            pages = []
            return move(.signedOut)
        }
    }

    private func check(_ place: AppPlace, _ expected: [Page], _ order: [Step], line: UInt = #line) {
        let shown = place.library.stack(facts).compactMap { route -> Page? in
            switch route {
            case .song(let id): .song(opened: id, shown: place.library.moved ?? id)
            case .combine: .combine
            case .importReview: .review
            case .songEditor, .newSong: nil
            }
        }
        // A song kept with no song page open would show on the next page instead of the song it is opened as.
        let keepsASong = place.library.moved != nil && !expected.contains { if case .song = $0 { true } else { false } }
        guard shown != expected || keepsASong else { return }
        XCTFail(
            "\(order.map(\.rawValue).joined(separator: ", ")): expected the pages \(expected), the Library has \(shown) and keeps \(place.library.moved ?? "no song")",
            line: line)
    }

    // MARK: Unsaved work in two tabs

    /// Intent (issue #1574): "opening a waiting import review from Home keeps the Library's page and its work". The rules, each held after every
    /// step of every order on an iPhone:
    /// 1. A song page of the Library with an unsaved chord stays, on the song the chord is on, until the person goes back from it, or answers
    ///    Discard changes while it is on screen.
    /// 2. That answer closes it: the review takes its place.
    /// 3. Home's song page stays with its unsaved chord, whatever is answered.
    func testNoReviewClosesUnsavedWorkTheQuestionWasNotAbout() {
        let home = NavFacts(iPhone(TwoTabs()).drafts)
        walk(TwoTabs(place: AppPlace().after(.opened(.song("fount")), home)), [])
        XCTAssertGreaterThan(orders, 13_000, "the walk skipped steps a person can take")
    }

    private enum TabStep: String, CaseIterable {
        case opensHoly, nextIsFount, hidesAChord, toHome, toLibrary, toTools, opensTheReview, savesTheReview, back
    }

    private struct TwoTabs {
        var place = AppPlace()
        /// Whether Home's song holds an unsaved chord.
        var homeWork = false
        /// The Library song that holds an unsaved chord.
        var libraryWork: String?
        /// Whether the last step was Discard changes, with the Library's song on screen.
        var discarded = false
    }

    private static let homePage = NSObject()
    private static let libraryPage = NSObject()

    /// The app's drafts by now, and the gate, which is told of the one on screen.
    private func iPhone(_ now: TwoTabs) -> (drafts: Drafts, gate: LeaveGate) {
        let (drafts, gate) = (Drafts(), LeaveGate())
        let songIsUp = now.place.tab == .library && now.place.library.routes.last?.isSong == true
        for (page, song, isUp) in [(Self.homePage, now.homeWork ? "fount" : nil, now.place.tab == .lineup), (Self.libraryPage, now.libraryWork, songIsUp)] {
            guard let song else { continue }
            // Home's and the Library's page can be on one song; each has its own words here.
            let draft = drafts.draft(DraftKey(page === Self.homePage ? .chart(song: song) : .text(song: song)))
            draft.keep("a hidden chord", as: "chart")
            if isUp { gate.shows(draft, on: ObjectIdentifier(page)) }
        }
        return (drafts, gate)
    }

    private func walk(_ now: TwoTabs, _ done: [TabStep]) {
        guard done.count < 7 else { return }
        for step in TabStep.allCases {
            guard let next = take(step, now) else { continue }
            let order = done + [step]
            check(next, order)
            orders += 1
            walk(next, order)
        }
    }

    /// Where the person is after `step`; nil when it cannot be taken from here.
    private func take(_ step: TabStep, _ now: TwoTabs) -> TwoTabs? {
        let (drafts, gate) = iPhone(now)
        let facts = NavFacts(drafts)
        var next = now
        next.discarded = false
        let pages = now.place.library.stack(facts)
        let songIsUp = now.place.tab == .library && pages.last?.isSong == true
        let reviewIsOpen = pages.contains(where: \.isImportReview)
        func show(_ tab: AppSection) -> TwoTabs? {
            guard now.place.tab != tab else { return nil }
            next.place = now.place.after(.tab(tab), facts)
            return next
        }
        switch step {
        case .opensHoly:
            guard now.place.tab == .library, pages.isEmpty else { return nil }
            next.place = now.place.after(.libraryOpened(.song("holy"), onTop: true), facts)
        case .nextIsFount:
            // Next is on the song page, not in Edit chart.
            guard songIsUp, now.libraryWork == nil, now.place.library.moved == nil else { return nil }
            next.place = now.place.after(.libraryMoved("fount"), facts)
        case .hidesAChord:
            if now.place.tab == .lineup, !now.homeWork {
                next.homeWork = true
            } else if songIsUp, now.libraryWork == nil {
                next.libraryWork = now.place.library.moved ?? "holy"
            } else {
                return nil
            }
        case .toHome: return show(.lineup)
        case .toLibrary: return show(.library)
        case .toTools: return show(.tools)
        case .opensTheReview:
            guard !reviewIsOpen else { return nil }
            gate.request {
                // The two moves the root view answers Review with.
                let replaces = gate.isDiscarding && now.place.tab == .library
                next.place = now.place.after(.tab(.library), facts).after(.libraryOpened(self.review, onTop: !replaces), facts)
            }
            if gate.isAsking {
                gate.discard()
                next.discarded = songIsUp
            }
            if next.discarded { next.libraryWork = nil }
        case .savesTheReview:
            guard now.place.tab == .library, reviewIsOpen else { return nil }
            next.place = now.place.after(.reviewClosed, facts)
        case .back:
            guard now.place.tab == .library, !pages.isEmpty else { return nil }
            if songIsUp { next.libraryWork = nil }
            next.place = now.place.after(.libraryStack(pages.dropLast()), facts)
        }
        return next
    }

    private func check(_ now: TwoTabs, _ order: [TabStep], line: UInt = #line) {
        let facts = NavFacts(iPhone(now).drafts)
        let steps = order.map(\.rawValue).joined(separator: ", ")
        let songs = now.place.library.stack(facts).filter(\.isSong)
        if let song = now.libraryWork {
            XCTAssertEqual(songs, [.song("holy")], "\(steps): the Library's page went, and the question was not about it", line: line)
            XCTAssertEqual(now.place.library.moved ?? "holy", song, "\(steps): the page is on another song than its unsaved chord", line: line)
        }
        if now.discarded { XCTAssertEqual(songs, [], "\(steps): the page whose chord was discarded is still open", line: line) }
        XCTAssertEqual(now.place.lineup.stack(facts), [.lineup(.song("fount"))], "\(steps): Home's song went", line: line)
    }
}

extension NavFacts {
    /// An iPhone whose songs all stay on their setlists, so what a page holds is all that decides.
    fileprivate init(_ drafts: Drafts) {
        self.init(
            home: { .thisSunday }, group: { nil }, nextDate: { "sun-1" }, currentSongID: { $0 }, songExists: { _ in true }, setlistHolds: { _, _ in true },
            hasDraft: { drafts.holdsWork(on: $0) }, isInGroup: { _ in true })
    }
}
