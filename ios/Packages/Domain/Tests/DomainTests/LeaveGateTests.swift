// `LeaveGateTests` (whether leaving asks first, for every mix of unsaved work on screen and out of sight in the iPhone's tabs)

import XCTest

@testable import Domain

/// Intent (issue #1552): "unsaved work in the Library tab ... is still there, or asked about, when the person starts or joins a group from
/// another tab or opens an invite link."
///
/// The rule, for every way work can lie: a move never closes a tab whose pages hold unsaved work, or a screen in front that does, without
/// asking first, it asks about nothing else, and Keep editing changes nothing. Which tabs a move closes is the root view's to name, and
/// `UnsavedLibraryUITests` checks that starting, joining and an invite link name both.
@MainActor
final class LeaveGateTests: XCTestCase {
    private enum Work: CaseIterable { case none, onScreen, inHome, inTheLibrary }
    private struct Case {
        let work: [(holder: LeaveGate.Holder, lies: Work)]
        let closing: Set<LeaveGate.Tab>

        func isHidden(in tab: LeaveGate.Tab, songsOnly: Bool = false) -> Bool {
            work.contains { $0.lies == (tab == .home ? .inHome : .inTheLibrary) && (!songsOnly || $0.holder == .chartEdit || $0.holder == .songEditor) }
        }
        var isOnScreen: Bool { work.contains { $0.lies == .onScreen } }
        var hiddenAndClosing: Set<LeaveGate.Tab> { closing.filter { isHidden(in: $0) } }
        var name: String { "\(work.map { "\($0.holder) \($0.lies)" }), closing \(closing)" }
    }
    private let screens = (0..<4).map { _ in NSObject() }

    func testEveryMixOfUnsavedWorkIsAskedAboutExactlyWhenAMoveWouldLoseIt() {
        var tried = 0
        for a in Work.allCases {
            for b in Work.allCases {
                for c in Work.allCases {
                    for d in Work.allCases {
                        for closing: Set<LeaveGate.Tab> in [[], [.home], [.library], [.home, .library]] {
                            let one = Case(work: [(.chartEdit, a), (.songEditor, b), (.combine, c), (.importReview, d)], closing: closing)
                            checkDiscard(one)
                            checkKeepEditing(one)
                            tried += 1
                        }
                    }
                }
            }
        }
        XCTAssertEqual(tried, 1024, "each case once")
    }

    private func gate(_ one: Case) -> LeaveGate {
        let gate = LeaveGate()
        for (screen, work) in zip(screens, one.work) {
            switch work.lies {
            case .none: break
            case .onScreen: gate.hold(work.holder, true, by: ObjectIdentifier(screen))
            case .inHome: gate.keep(work.holder, in: .home, by: ObjectIdentifier(screen))
            case .inTheLibrary: gate.keep(work.holder, in: .library, by: ObjectIdentifier(screen))
            }
        }
        return gate
    }

    private func checkDiscard(_ one: Case) {
        let gate = gate(one)
        let asks = one.isOnScreen || !one.hiddenAndClosing.isEmpty
        var moves = 0
        gate.request(closing: one.closing) {
            moves += 1
            // The navigation model reads this as it moves, and a page it finds work on stays.
            for tab in LeaveGate.Tab.allCases {
                let stays = one.isHidden(in: tab, songsOnly: true) && !one.closing.contains(tab)
                XCTAssertEqual(gate.keepsSongWork(in: tab), stays, "\(tab) as it moves: \(one.name)")
            }
        }
        XCTAssertEqual(moves, asks ? 0 : 1, "moves unasked only when nothing would be lost: \(one.name)")
        XCTAssertEqual(gate.isAsking, asks, one.name)
        XCTAssertEqual(gate.asksAboutHiddenWork, asks ? one.hiddenAndClosing : [], one.name)
        guard asks else { return }
        gate.discard()
        XCTAssertEqual(moves, 1, "Discard changes moves once: \(one.name)")
        XCTAssertFalse(gate.isAsking, one.name)
    }

    private func checkKeepEditing(_ one: Case) {
        let gate = gate(one)
        var moves = 0
        gate.request(closing: one.closing) { moves += 1 }
        guard gate.isAsking else { return }
        gate.keepEditing()
        XCTAssertEqual(moves, 0, "Keep editing stays: \(one.name)")
        XCTAssertFalse(gate.isAsking, one.name)
        XCTAssertEqual(gate.holdsWork, one.isOnScreen, one.name)
        for tab in LeaveGate.Tab.allCases {
            gate.request(closing: [tab]) {}
            XCTAssertEqual(gate.asksAboutHiddenWork, one.isHidden(in: tab) ? [tab] : [], "\(tab)'s work is still known: \(one.name)")
            gate.keepEditing()
        }
    }
}
