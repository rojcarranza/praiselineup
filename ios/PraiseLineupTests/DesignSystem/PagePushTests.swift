import Domain
import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (issue #1434): a page opened with `plPush`, as Edit setlist and Edit as text are, is not redrawn each time the page under it is,
/// also while SwiftUI has not yet worked out how to compare it. In the app each such redraw updates the stack, which redraws the page under
/// it, so the two went on without a pause. SwiftUI does that work on the utility queue, which this test keeps full, as a busy device does.
@MainActor
final class PagePushTests: XCTestCase {
    func testAPushedPageIsNotRedrawnWithThePageUnderIt() throws {
        let flow = Flow()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: NavigationStack { FirstPage(flow: flow) })
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        spin(for: 1)

        let queue = HeldUtilityQueue()
        defer { queue.release() }
        flow.isOpen = true
        spin(for: 1.5)
        let opening = flow.secondDraws
        XCTAssertGreaterThan(opening, 0, "the page opened")

        // The title that stays comes first: it needs a type SwiftUI has not compared yet, which it does once per launch.
        for renames in [false, true] {
            flow.renames = renames
            let under = flow.firstDraws
            for _ in 1...20 {
                flow.changes += 1
                spin(for: 0.05)
            }
            XCTAssertGreaterThanOrEqual(flow.firstDraws - under, 20, "the page under it was redrawn")
            XCTAssertEqual(flow.secondDraws, opening, "redrawn with the page under it, whose title \(renames ? "changed" : "stayed")")
        }
    }

    private func spin(for seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
}

@MainActor @Observable private final class Flow {
    var isOpen = false
    var changes = 0
    /// Whether what the first page makes the second one with changes on each redraw.
    var renames = false
    @ObservationIgnored var firstDraws = 0
    @ObservationIgnored var secondDraws = 0
}

private struct FirstPage: View {
    @Bindable var flow: Flow

    var body: some View {
        flow.firstDraws += 1
        let title = flow.renames ? "Sunday \(flow.changes)" : "Sunday"
        return Text("\(title), change \(flow.changes)").plPush(isPresented: $flow.isOpen) { SecondPage(title: title, flow: flow) }
    }
}

/// Holds state of its own, the entry being edited, as the setlist editor does.
private struct SecondPage: View {
    let title: String
    let flow: Flow
    @State private var editing: LineupEntry?

    var body: some View {
        flow.secondDraws += 1
        return Text("Setlist for \(title)")
    }
}

/// Keeps every thread the utility queue may use waiting until it is let go.
private final class HeldUtilityQueue: @unchecked Sendable {
    private let gate = NSCondition()
    private var held = true

    init() {
        // Dispatch adds a thread for each one that waits, up to 64.
        for _ in 0..<128 { DispatchQueue.global(qos: .utility).async { self.wait() } }
    }

    func release() {
        gate.withLock { held = false }
        gate.broadcast()
    }

    private func wait() {
        gate.withLock { while held { gate.wait() } }
    }
}
