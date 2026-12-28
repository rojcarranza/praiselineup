// `LibraryPagesOrdersTests` (every order of up to five things that open, move or close the Library's pages, an import review's among them)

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
        holdsSongWork: { false }, keepsSongWork: { _ in false })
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
}
