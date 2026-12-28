// `AppPlaceOrdersTests` (every order of up to four things a person, the server or the system does, from launch and from an unsaved change in
// an open song, against the rules of one place for both layouts)

import XCTest

@testable import PraiseLineup

/// Intent (issue #1261): one navigation model that "checks the open song against the setlist, renamed ids and unsaved edits on every read",
/// with the iPhone's stack and the iPad's columns "pure projections" of it. The rules, each held after every step of every order:
/// 1. A song that is not on the setlist it was opened from, in the group it was opened in, is open on neither layout, unless unsaved edits
///    would be lost with it (issue #1534: also while another tab or Settings is in front, as long as the group it was opened in is open).
/// 2. A song a person opened stays open, on both layouts, until they go back, open another, open a push's page or sign out, or rule 1 closes
///    it. One the iPad picked shows on the iPad alone.
/// 3. Both layouts have the same pages under it.
/// 4. Tools shows the tool last picked, until sign-out.
@MainActor
final class AppPlaceOrdersTests: XCTestCase {
    private enum Step: String, CaseIterable {
        case openHoly, openFountFromTheDate, nextIsFount, padPicksHoly, openSchedule, openPush, phoneBack, padColumnBack
        case toLibrary, toFirstTab, toSettings, pickTuner, pickMetronome, signOut
        case holyLeaves, fountLeaves, bothReturn, editStarts, editEnds, bandOpens, churchOpens
    }

    /// What the rules read of the rest of the app.
    private struct World {
        var setlist: Set<String> = ["holy", "fount"]
        var bandIsOpen = false
        var unsaved = false
        /// Whether the first tab is in front, with nothing of Settings over its song.
        var firstTabIsUp = true
    }

    /// The song the rules say is open, worked out from what happened and never from the place.
    private struct Expected {
        var song: (shown: String, setlist: SongScreen.Setlist, inBand: Bool, picked: Bool)?
        var pages = 0
        var tool = ToolSegment.metronome
    }

    private var world = World()
    private let church = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    private let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
    private var orders = 0

    private lazy var facts = NavFacts(
        home: { .thisSunday }, group: { [unowned self] in world.bandIsOpen ? band : church }, nextDate: { "sun-1" }, currentSongID: { $0 },
        songExists: { _ in true },
        // The band's own Sunday holds neither song.
        setlistHolds: { [unowned self] song, date in date == "sun-1" && !world.bandIsOpen && world.setlist.contains(song) },
        holdsSongWork: { [unowned self] in world.unsaved && world.firstTabIsUp },
        keepsSongWork: { [unowned self] tab in tab == .home && world.unsaved && !world.firstTabIsUp })

    override func setUp() async throws {
        // One broken rule breaks thousands of orders; the first says which steps it takes.
        continueAfterFailure = false
    }

    func testEveryOrderOfFourSteps() {
        walk(AppPlace(), World(), Expected(), [])
        XCTAssertEqual(orders, 21 + 21 * 21 + 21 * 21 * 21 + 21 * 21 * 21 * 21, "each order once")
    }

    /// Leaving the tab, losing the song, coming back and answering is four steps by itself, so these orders start in Edit chart.
    func testEveryOrderOfFourStepsFromAnUnsavedChange() {
        var expected = Expected()
        world.unsaved = true
        let place = take(.openHoly, AppPlace(), &expected)
        walk(place, world, expected, [])
        XCTAssertEqual(orders, 21 + 21 * 21 + 21 * 21 * 21 + 21 * 21 * 21 * 21, "each order once")
    }

    private func walk(_ place: AppPlace, _ start: World, _ expected: Expected, _ done: [Step]) {
        guard done.count < 4 else { return }
        for step in Step.allCases {
            var expected = expected
            world = start
            var next = take(step, place, &expected)
            if let song = expected.song, song.inBand != world.bandIsOpen || world.bandIsOpen || !world.setlist.contains(song.shown) {
                let staysForWork = world.unsaved && (world.firstTabIsUp || song.inBand == world.bandIsOpen)
                if !staysForWork { expected.song = nil }
            }
            let order = done + [step]
            // Read before the root view answers, as a screen drawn in the same moment does, and after it.
            check(next, expected, order)
            next = next.after(.pagesLeft, facts)
            check(next, expected, order)
            orders += 1
            walk(next, world, expected, order)
        }
    }

    private func take(_ step: Step, _ place: AppPlace, _ expected: inout Expected) -> AppPlace {
        func move(_ event: AppPlace.Event) -> AppPlace { place.after(event, facts) }
        func open(_ id: String, _ setlist: SongScreen.Setlist) -> AppPlace {
            // A tap on the song that is open already keeps its page, and so the group it was opened in.
            let open = expected.song.flatMap { $0.shown == id && $0.setlist == setlist ? $0 : nil }
            expected.song = (id, setlist, open?.inBand ?? world.bandIsOpen, false)
            return move(.opened(.song(id, from: setlist)))
        }
        switch step {
        case .openHoly: return open("holy", .nextDate)
        case .openFountFromTheDate: return open("fount", .date("sun-1"))
        case .nextIsFount:
            if expected.song != nil { (expected.song!.shown, expected.song!.picked) = ("fount", false) }
            return move(.moved("fount"))
        case .padPicksHoly:
            if expected.song == nil { expected.song = ("holy", .nextDate, world.bandIsOpen, true) }
            return move(.picked("holy"))
        case .openSchedule:
            expected.pages += 1
            return move(.opened(.schedule))
        case .openPush:
            (expected.pages, expected.song) = (1, nil)
            defer { world.firstTabIsUp = true }
            return move(.pushed(.date("sun-1"), keepsSong: false))
        case .phoneBack:
            let path = place.phonePath(facts)
            if place.settings != nil {
                defer { world.firstTabIsUp = true }
                return move(.stack(path.dropLast(), on: .phone))
            }
            if expected.song?.picked == false { expected.song = nil } else { expected.pages = max(0, expected.pages - 1) }
            return path.isEmpty ? place : move(.stack(path.dropLast(), on: .phone))
        case .padColumnBack:
            if place.section(on: .pad) == .lineup { expected.pages = max(0, expected.pages - 1) }
            return move(.column(place.lineup.padColumns(facts).pages.dropLast()))
        case .toLibrary:
            defer { world.firstTabIsUp = false }
            return move(.section(.library))
        case .toFirstTab:
            defer { world.firstTabIsUp = true }
            return move(.section(.lineup))
        case .toSettings:
            defer { world.firstTabIsUp = false }
            return move(.section(.settings))
        case .pickTuner:
            expected.tool = .tuner
            return move(.toolSegment(.tuner))
        case .pickMetronome:
            expected.tool = .metronome
            return move(.toolSegment(.metronome))
        case .signOut:
            expected = Expected()
            defer { world.firstTabIsUp = true }
            return move(.signedOut)
        case .holyLeaves: world.setlist.remove("holy")
        case .fountLeaves: world.setlist.remove("fount")
        case .bothReturn: world.setlist = ["holy", "fount"]
        case .editStarts: world.unsaved = true
        case .editEnds: world.unsaved = false
        case .bandOpens: world.bandIsOpen = true
        case .churchOpens: world.bandIsOpen = false
        }
        return place
    }

    private func check(_ place: AppPlace, _ expected: Expected, _ order: [Step], line: UInt = #line) {
        let pad = place.lineup.padColumns(facts)
        let phone = place.phonePath(facts).compactMap(\.lineup)
        let phoneSongs = phone.filter(\.isSong)
        let holds =
            pad.song?.shown == expected.song?.shown && pad.song?.setlist == expected.song?.setlist
            && phoneSongs == (expected.song.map { $0.picked ? [] : pad.song.map { [.song($0.opened, from: $0.setlist)] } ?? [] } ?? [])
            && phone.filter { !$0.isSong } == pad.pages.compactMap(\.lineup) && pad.pages.count == expected.pages
            && place.tools.segment == expected.tool
        guard !holds else { return }
        XCTFail(
            """
            \(order.map(\.rawValue).joined(separator: ", ")): expected \(expected.song?.shown ?? "no song") over \(expected.pages) pages and \(expected.tool); \
            the iPhone has \(phone), the iPad \(pad.pages.count) pages and \(pad.song?.shown ?? "no song"), Tools \(place.tools.segment)
            """, line: line)
    }
}
