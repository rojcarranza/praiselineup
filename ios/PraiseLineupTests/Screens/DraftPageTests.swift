// `DraftPageTests` (a page on a draft in the system's own tabs and stacks: the question knows of its words while it is on screen and only then,
// and the words are on the page again after another tab, and after the page closed; two pages in two tabs)

import Domain
import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (the owner's approved ruling of December 2026): "What someone types stays when its page closes for any reason. A draft stays until
/// they save or discard it", and "Keep the question before a person's own Discard". SwiftUI's own tabs and stacks draw the pages here, as
/// `PhoneShell` does; which pages the model then keeps is `AppPlaceOrdersTests` and `AppNavTests`.
@MainActor
final class DraftPageTests: XCTestCase {
    private let gate = LeaveGate()
    private let drafts = Drafts()
    private let place = Place()
    private var window: UIWindow?

    override func setUp() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Tabs(place: place).environment(gate).environment(drafts))
        window.makeKeyAndVisible()
        self.window = window
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
    }

    func testWordsAreAskedAboutOnScreenOnlyAndStayWhateverIsInFront() async {
        await type("Bm", on: "home")
        await expect(asks: true, shows: "Bm", "the page is up")
        place.tab = .tools
        await expect(asks: false, shows: nil, "Tools is in front")
        place.tab = .home
        await expect(asks: true, shows: "Bm", "the page is back")
    }

    func testAPageThatClosedAndOpensAgainShowsItsWords() async {
        await type("Bm", on: "home")
        place.home = []
        await expect(asks: false, shows: nil, "the page is gone")
        XCTAssertEqual(drafts.held, [DraftKey(.form("home"))])
        place.home = [0]
        await expect(asks: true, shows: "Bm", "it opens again")
    }

    func testAPageOpenedAfterDiscardChangesStartsAfresh() async {
        await type("Bm", on: "home")
        await expect(asks: true, shows: "Bm", "the page is up")
        gate.request { self.place.home = [] }
        gate.discard()
        await expect(asks: false, shows: nil, "the page is gone")
        place.home = [0]
        await expect(asks: false, shows: "saved", "it opens again")
    }

    func testTwoPagesInTwoTabsAreToldApart() async {
        await type("Bm", on: "home")
        place.tab = .library
        await expect(asks: false, shows: "saved", "the Library's page holds nothing yet")
        await type("Em", on: "library")
        await expect(asks: true, shows: "Em", "the Library's page is up")
        gate.request {}
        gate.discard()
        XCTAssertEqual(drafts.held, [DraftKey(.form("home"))], "the answer was about the page on screen")
        place.tab = .home
        await expect(asks: true, shows: "Bm", "Home's page is back")
    }

    private func type(_ words: String, on page: String) async {
        await until { self.place.fields[page] != nil }
        place.fields[page]?.wrappedValue = words
    }

    private func until(_ done: () -> Bool) async {
        let end = Date().addingTimeInterval(3)
        while !done(), Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
    }

    /// Waits with `await`, as SwiftUI answers a change of tab on the main queue.
    private func expect(asks: Bool, shows words: String?, _ when: String, line: UInt = #line) async {
        await until { self.gate.holdsWork == asks && self.place.shown == words }
        XCTAssertEqual(gate.holdsWork, asks, "asks: \(when)", line: line)
        XCTAssertEqual(place.shown, words, "on screen: \(when)", line: line)
    }
}

@MainActor @Observable private final class Place {
    enum Tab { case home, library, tools }
    var tab = Tab.home
    var home = [0]
    var library = [0]
    /// The words each page on screen shows.
    var words: [String: String] = [:]
    @ObservationIgnored var fields: [String: Binding<String>] = [:]
    var shown: String? { words[tab == .home ? "home" : tab == .library ? "library" : "tools"] }
}

private struct Tabs: View {
    @Bindable var place: Place

    var body: some View {
        TabView(selection: $place.tab) {
            Tab("Home", systemImage: "house", value: Place.Tab.home) { stack($place.home, "home") }
            Tab("Library", systemImage: "book", value: Place.Tab.library) { stack($place.library, "library") }
            Tab("Tools", systemImage: "metronome", value: Place.Tab.tools) { Text("Tools") }
        }
    }

    private func stack(_ path: Binding<[Int]>, _ name: String) -> some View {
        NavigationStack(path: path) {
            Text("List").navigationDestination(for: Int.self) { _ in Page(place: place, name: name).showsDraft(DraftKey(.form(name))) }
        }
    }
}

private struct Page: View {
    let place: Place
    let name: String
    @Drafted("words") private var words = "saved"

    var body: some View {
        TextField("Words", text: $words)
            .onChange(of: words, initial: true) { place.words[name] = words }
            .onAppear {
                place.fields[name] = $words
                place.words[name] = words
            }
            .onDisappear {
                place.fields[name] = nil
                place.words[name] = nil
            }
    }
}
