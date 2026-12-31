// `LeaveGateTests` (whether leaving asks first, for every mix of unsaved work on screen and out of sight)

import XCTest

@testable import Domain

/// Intent (the owner's approved ruling of December 2026: "Keep the question before a person's own Discard", and "A page then only shows its
/// draft, so closing it loses nothing").
///
/// The rule, for every way work can lie: a move asks first exactly when unsaved work is on screen, Discard changes ends that work and no other,
/// and Keep editing changes nothing.
@MainActor
final class LeaveGateTests: XCTestCase {
    private enum Work: CaseIterable { case noPage, untouched, onScreen, outOfSight }
    private let things: [DraftKey.Thing] = [.chart(song: "a"), .text(song: "a"), .combine, .importReview]
    private let screens = (0..<4).map { _ in NSObject() }

    func testEveryMixOfUnsavedWorkIsAskedAboutExactlyWhenItIsOnScreen() {
        var tried = 0
        for a in Work.allCases {
            for b in Work.allCases {
                for c in Work.allCases {
                    for d in Work.allCases {
                        check([a, b, c, d], discards: true)
                        check([a, b, c, d], discards: false)
                        tried += 1
                    }
                }
            }
        }
        XCTAssertEqual(tried, 256, "each case once")
    }

    private func check(_ work: [Work], discards: Bool) {
        let (gate, drafts) = (LeaveGate(), Drafts())
        for (index, lies) in work.enumerated() where lies != .noPage {
            let draft = drafts.draft(DraftKey(things[index]))
            if lies != .untouched { draft.keep("typed", as: "words") }
            gate.shows(draft, on: ObjectIdentifier(screens[index]))
            if lies == .outOfSight { gate.shows(nil, on: ObjectIdentifier(screens[index])) }
        }
        func held(_ kinds: [Work]) -> Set<DraftKey> { Set(zip(things, work).filter { kinds.contains($0.1) }.map { DraftKey($0.0) }) }
        let asks = work.contains(.onScreen)
        var moves = 0
        gate.request {
            moves += 1
            // The navigation reads this as it moves, and a page it finds work on stays.
            XCTAssertEqual(drafts.held, held([.outOfSight]), "as it moves: \(work)")
        }
        XCTAssertEqual(moves, asks ? 0 : 1, "moves unasked only with no work on screen: \(work)")
        XCTAssertEqual(gate.isAsking, asks, "\(work)")
        guard asks else { return }
        if discards { gate.discard() } else { gate.keepEditing() }
        XCTAssertFalse(gate.isAsking, "\(work)")
        XCTAssertEqual(moves, discards ? 1 : 0, "\(work)")
        XCTAssertEqual(drafts.held, held(discards ? [.outOfSight] : [.outOfSight, .onScreen]), "\(work)")
        XCTAssertEqual(gate.holdsWork, !discards, "\(work)")
    }
}
