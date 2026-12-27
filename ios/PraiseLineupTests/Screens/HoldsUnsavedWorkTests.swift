// `HoldsUnsavedWorkTests` (what the gate knows of a page's unsaved work while an iPhone tab hides the page: asked about on screen, kept out
// of sight, let go when it is saved or its page closes; two pages in two tabs; and Combine and an import review, which are asked about but
// keep no song's page)

import Domain
import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (issue #1534: "An unsaved change in Edit chart is still there ... when a teammate removed the song while the person was on another
/// tab of the iPhone app"): the navigation model keeps a page by what the gate says of its work, so the gate has to know of that work for as
/// long as the page lives. SwiftUI's own tabs and stacks draw the pages here, as `PhoneShell` does; which pages the model then keeps is
/// `AppPlaceOrdersTests` and `AppNavTests`.
@MainActor
final class HoldsUnsavedWorkTests: XCTestCase {
    private let gate = LeaveGate()
    private let place = Place()
    private var window: UIWindow?

    override func setUp() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Tabs(place: place).environment(gate))
        window.makeKeyAndVisible()
        self.window = window
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
    }

    func testWorkUnderAnotherTabIsKeptAndNotAskedAbout() async {
        place.home.work = true
        await expect(onScreen: true, home: false, library: false, "the page is up")
        place.tab = .tools
        await expect(onScreen: false, home: true, library: false, "Tools is in front")
        place.tab = .home
        await expect(onScreen: true, home: false, library: false, "the page is back")
        place.home.work = false
        await expect(onScreen: false, home: false, library: false, "the change is saved")
        place.tab = .tools
        await expect(onScreen: false, home: false, library: false, "nothing is unsaved")
    }

    func testAPageThatClosesUnderAnotherTabLetsItsWorkGo() async {
        place.home.work = true
        await expect(onScreen: true, home: false, library: false, "the page is up")
        place.tab = .tools
        await expect(onScreen: false, home: true, library: false, "Tools is in front")
        place.home.path = []
        place.tab = .home
        await expect(onScreen: false, home: false, library: false, "the page is gone")
    }

    /// The song page turns to Song not found when its song is gone, and Edit chart goes with it.
    func testWorkWhoseScreenGivesWayInAnOpenPageIsLetGo() async {
        place.home.work = true
        await expect(onScreen: true, home: false, library: false, "the page is up")
        place.tab = .tools
        await expect(onScreen: false, home: true, library: false, "Tools is in front")
        place.home.isFound = false
        place.tab = .home
        await expect(onScreen: false, home: false, library: false, "Edit chart is gone, its page is not")
    }

    func testTwoPagesOfAKindInTwoTabsAreToldApart() async {
        place.home.work = true
        place.library.work = true
        await expect(onScreen: true, home: false, library: false, "Home's page is up; the Library was not opened yet")
        place.tab = .library
        await expect(onScreen: true, home: true, library: false, "the Library's page is up over Home's")
        place.tab = .home
        await expect(onScreen: true, home: false, library: true, "and the other way round")
    }

    /// Intent (issue #1552): "unsaved work in the Library tab (... Combine) is still there, or asked about", also while another tab is in
    /// front; and it is on no song, so it must not keep a song's page whose song is gone.
    func testPagesOfNoSongAreAskedAboutUnderAnotherTab() async {
        for holder in [LeaveGate.Holder.combine, .importReview] {
            place.library.holder = holder
            place.library.path = [0]
            place.library.work = true
            place.tab = .library
            await expectQuestion(closingHome: true, closingTheLibrary: true, "\(holder) is up")
            place.tab = .tools
            await expectQuestion(closingHome: false, closingTheLibrary: true, "\(holder), and Tools is in front")
            XCTAssertFalse(gate.keepsSongWork(in: .library), "\(holder)")
            place.library.path = []
            place.tab = .library
            await expectQuestion(closingHome: false, closingTheLibrary: false, "\(holder)'s page is gone")
        }
    }

    private func expectQuestion(closingHome: Bool, closingTheLibrary: Bool, _ when: String, line: UInt = #line) async {
        func asks(closing tab: LeaveGate.Tab) -> Bool {
            defer { gate.keepEditing() }
            gate.request(closing: [tab]) {}
            return gate.isAsking
        }
        let wanted = [closingHome, closingTheLibrary]
        let end = Date().addingTimeInterval(3)
        while [asks(closing: .home), asks(closing: .library)] != wanted, Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual([asks(closing: .home), asks(closing: .library)], wanted, "asks to close Home, the Library: \(when)", line: line)
    }

    /// Waits with `await`, as SwiftUI answers a change of tab on the main queue.
    private func expect(onScreen: Bool, home: Bool, library: Bool, _ when: String, line: UInt = #line) async {
        var now: [Bool] { [gate.holdsWork, gate.holdsChartEdit, gate.keepsSongWork(in: .home), gate.keepsSongWork(in: .library)] }
        let wanted = [onScreen, onScreen, home, library]
        let end = Date().addingTimeInterval(3)
        while now != wanted, Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(now, wanted, "asked about, Edit chart on screen, kept in Home, kept in the Library: \(when)", line: line)
    }
}

@MainActor @Observable private final class Place {
    enum Tab { case home, library, tools }
    var tab = Tab.home
    let home = Page()
    let library = Page()
}

@MainActor @Observable private final class Page {
    var path = [0]
    var work = false
    var holder = LeaveGate.Holder.chartEdit
    var isFound = true
}

private struct Tabs: View {
    @Bindable var place: Place

    var body: some View {
        TabView(selection: $place.tab) {
            Tab("Home", systemImage: "house", value: Place.Tab.home) { Stack(page: place.home).environment(\.keptTab, .home) }
            Tab("Library", systemImage: "book", value: Place.Tab.library) { Stack(page: place.library).environment(\.keptTab, .library) }
            Tab("Tools", systemImage: "metronome", value: Place.Tab.tools) { Text("Tools") }
        }
    }
}

private struct Stack: View {
    @Bindable var page: Page
    @Environment(LeaveGate.self) private var gate

    var body: some View {
        NavigationStack(path: $page.path) {
            Text("List").navigationDestination(for: Int.self) { _ in
                if page.isFound { Text("Chart").holdsUnsavedWork(page.holder, page.work, in: gate) } else { Text("Song not found") }
            }
        }
    }
}
