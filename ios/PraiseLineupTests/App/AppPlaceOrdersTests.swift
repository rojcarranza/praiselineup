// `AppPlaceOrdersTests` (every order of up to four things a person, the server or the system does, from launch and from an unsaved change in
// an open song, against the rules of one place for both layouts, with the question about unsaved work answered both ways; every order of up to
// four around a removed song brought back, against where the pages open on it go)

import Domain
import XCTest

@testable import PraiseLineup

/// Intent (issue #1261): one navigation model that "checks the open song against the setlist, renamed ids and unsaved edits on every read",
/// with the iPhone's stack and the iPad's columns "pure projections" of it. The rules, each held after every step of every order:
/// 1. A song that is not on the setlist it was opened from, in the group it was opened in, is open on neither layout, unless unsaved edits
///    would be lost with it (issue #1534: also while another tab or Settings is in front, as long as the person is in that group).
/// 2. A song a person opened stays open, on both layouts, until they go back, open another, open a push's page or sign out, or rule 1 closes
///    it. One the iPad picked shows on the iPad alone.
/// 3. Both layouts have the same pages under it.
/// 4. Tools shows the tool last picked, until sign-out.
/// And (issue #1549) an unsaved change in the first tab "is still there, or asked about, when another tab is in front and the person taps a
/// push for a date, opens another group, or the first tab gets another first page":
/// 5. A push that would close a song with unsaved edits asks first, wherever the song is, and moves nothing until it is answered.
/// 6. A song with unsaved edits that comes back to the front has its own group open, where a save belongs. No other move opens a group.
/// 7. Another first page has none of the pages opened over the last one, and waits for unsaved edits.
@MainActor
final class AppPlaceOrdersTests: XCTestCase {
    private enum Step: String, CaseIterable {
        case openHoly, openFountFromTheDate, nextIsFount, padPicksHoly, openSchedule, phoneBack, padColumnBack
        case openPush, openBandsPush, keepEditingAtBandsPush
        case toLibrary, toFirstTab, toSettings, pickTuner, pickMetronome, signOut
        case holyLeaves, fountLeaves, bothReturn, editStarts, editEnds, bandOpens, churchOpens, churchIsLost, firstPageChanges
    }

    /// What the rules read of the rest of the app.
    private struct World {
        var setlist: Set<String> = ["holy", "fount"]
        var bandIsOpen = false
        var isInChurch = true
        var home = LineupHome.thisSunday
        var unsaved = false
        /// Whether the first tab is in front, with nothing of Settings over its song.
        var firstTabIsUp = true
    }

    /// The song the rules say is open, worked out from what happened and never from the place.
    private struct Expected {
        var song: (shown: String, setlist: SongScreen.Setlist, inBand: Bool, picked: Bool)?
        var pages = 0
        var home = LineupHome.thisSunday
        var tool = ToolSegment.metronome
    }

    private var world = World()
    /// The gate as the page tells it of the world's unsaved edits.
    private var gate = LeaveGate()
    private let page = NSObject()
    /// What the step under way did by itself: opened a group, or moved before its question was answered.
    private var openedAGroup = false
    private var movedUnasked = false
    private let church = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    private let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
    private var orders = 0

    private lazy var facts = NavFacts(
        home: { [unowned self] in world.home }, group: { [unowned self] in world.bandIsOpen ? band : church }, nextDate: { "sun-1" },
        currentSongID: { $0 }, songExists: { _ in true },
        // The band's own Sunday holds neither song.
        setlistHolds: { [unowned self] song, date in date == "sun-1" && !world.bandIsOpen && world.setlist.contains(song) },
        holdsSongWork: { [unowned self] in gate.holdsChartEdit }, keepsSongWork: { [unowned self] in gate.keepsSongWork(in: $0) },
        isInGroup: { [unowned self] in $0 == band || world.isInChurch },
        openGroup: { [unowned self] in
            world.bandIsOpen = $0 == band
            openedAGroup = true
        })

    override func setUp() async throws {
        // One broken rule breaks thousands of orders; the first says which steps it takes.
        continueAfterFailure = false
    }

    func testEveryOrderOfFourSteps() {
        walk(AppPlace(), World(), Expected(), [])
        XCTAssertEqual(orders, 25 + 25 * 25 + 25 * 25 * 25 + 25 * 25 * 25 * 25, "each order once")
    }

    /// Leaving the tab, losing the song, coming back and answering is four steps by itself, so these orders start in Edit chart.
    func testEveryOrderOfFourStepsFromAnUnsavedChange() {
        var expected = Expected()
        world.unsaved = true
        let place = take(.openHoly, AppPlace(), &expected)
        walk(place, world, expected, [])
        XCTAssertEqual(orders, 25 + 25 * 25 + 25 * 25 * 25 + 25 * 25 * 25 * 25, "each order once")
    }

    private func walk(_ place: AppPlace, _ start: World, _ expected: Expected, _ done: [Step]) {
        guard done.count < 4 else { return }
        for step in Step.allCases {
            var expected = expected
            world = start
            tellGate()
            (openedAGroup, movedUnasked) = (false, false)
            var next = take(step, place, &expected)
            let order = done + [step]
            checkStep(from: start, expected, order)
            tellGate()
            settle(&expected)
            // Read before the root view answers, as a screen drawn in the same moment does, and after it.
            check(next, expected, order)
            next = move(.pagesLeft, next)
            check(next, expected, order)
            orders += 1
            walk(next, world, expected, order)
        }
    }

    /// To a new gate each time, since a walk goes back to an earlier world.
    private func tellGate() {
        gate = LeaveGate()
        guard world.unsaved else { return }
        if world.firstTabIsUp { gate.hold(.chartEdit, true, by: ObjectIdentifier(page)) } else { gate.keep(.chartEdit, in: .home, by: ObjectIdentifier(page)) }
    }

    /// Rules 1 and 7, for what a step left open.
    private func settle(_ expected: inout Expected) {
        if let song = expected.song, song.inBand != world.bandIsOpen || world.bandIsOpen || !world.setlist.contains(song.shown) {
            let staysForWork = world.unsaved && (world.firstTabIsUp || song.inBand || world.isInChurch)
            if !staysForWork { expected.song = nil }
        }
        if expected.home != world.home, expected.song == nil || !world.unsaved {
            (expected.song, expected.pages, expected.home) = (nil, 0, world.home)
        }
    }

    /// One move as the app makes it, with what it asks of the store.
    private func move(_ event: AppPlace.Event, _ place: AppPlace) -> AppPlace {
        let nav = AppNav(place, facts: facts)
        nav.send(event)
        return nav.place
    }

    /// A tapped push for a date, as the root view takes it: the question first, then its group and its page.
    private func push(forBand: Bool, discards: Bool, _ place: AppPlace, _ expected: inout Expected) -> AppPlace {
        var next = place
        let (asks, bandWasOpen) = (world.unsaved, world.bandIsOpen)
        gate.request(closing: [.home]) { [self] in
            if forBand { world.bandIsOpen = true }
            next = move(.pushed(.date("sun-1"), keepsSong: false), move(.tab(.lineup), next))
        }
        if asks {
            movedUnasked = !gate.isAsking || next != place || world.bandIsOpen != bandWasOpen
            guard discards else {
                if gate.asksAboutHiddenWork == [.home] { next = move(.backToSong, next) }
                gate.keepEditing()
                world.firstTabIsUp = true
                return next
            }
            gate.discard()
            world.unsaved = false
        }
        (expected.pages, expected.song, expected.home) = (1, nil, world.home)
        world.firstTabIsUp = true
        return next
    }

    private func take(_ step: Step, _ place: AppPlace, _ expected: inout Expected) -> AppPlace {
        func move(_ event: AppPlace.Event) -> AppPlace { self.move(event, place) }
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
        case .openPush: return push(forBand: false, discards: true, place, &expected)
        case .openBandsPush: return push(forBand: true, discards: true, place, &expected)
        case .keepEditingAtBandsPush: return push(forBand: true, discards: false, place, &expected)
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
        case .churchOpens: world.bandIsOpen = !world.isInChurch
        case .churchIsLost: (world.isInChurch, world.bandIsOpen) = (false, true)
        case .firstPageChanges: world.home = world.home == .thisSunday ? .severalGroups : .thisSunday
        }
        return place
    }

    /// Rules 5 and 6, before the rules on what is open take away what the step left.
    private func checkStep(from start: World, _ expected: Expected, _ order: [Step], line: UInt = #line) {
        var steps: String { order.map(\.rawValue).joined(separator: ", ") }
        if movedUnasked { XCTFail("\(steps): the push moved before its question was answered", line: line) }
        let comesBack = world.firstTabIsUp && !start.firstTabIsUp && world.unsaved
        if comesBack, let song = expected.song, song.inBand || world.isInChurch {
            if song.inBand != world.bandIsOpen { XCTFail("\(steps): the unsaved song came back with another group open", line: line) }
        } else if openedAGroup {
            XCTFail("\(steps): a group opened by itself", line: line)
        }
    }

    private func check(_ place: AppPlace, _ expected: Expected, _ order: [Step], line: UInt = #line) {
        let pad = place.lineup.padColumns(facts)
        let phone = place.phonePath(facts).compactMap(\.lineup)
        let phoneSongs = phone.filter(\.isSong)
        let holds =
            pad.song?.shown == expected.song?.shown && pad.song?.setlist == expected.song?.setlist
            && phoneSongs == (expected.song.map { $0.picked ? [] : pad.song.map { [.song($0.opened, from: $0.setlist)] } ?? [] } ?? [])
            && phone.filter { !$0.isSong } == pad.pages.compactMap(\.lineup) && pad.pages.count == expected.pages
            && place.lineup.settled(facts).home == expected.home && place.tools.segment == expected.tool
        guard !holds else { return }
        XCTFail(
            """
            \(order.map(\.rawValue).joined(separator: ", ")): expected \(expected.song?.shown ?? "no song") over \(expected.pages) pages of \(expected.home) and \(expected.tool); \
            it is \(place.lineup.settled(facts).home), the iPhone has \(phone), the iPad \(pad.pages.count) pages and \(pad.song?.shown ?? "no song"), Tools \(place.tools.segment)
            """, line: line)
    }
}

/// Intent: "After Bring mine back on a song a teammate archived, the open song page shows the person's version that came back, not the removed
/// song." The rule, held for Home's song page and the Library's after every step of every order: from the moment the song comes back, a page that
/// showed the removed song shows the new one, by whatever id the server gives it, until the person moves the page or leaves it; a page on another
/// song stays; and a page opened on the removed song afterwards, as from a past date, shows that song.
@MainActor
final class BroughtBackOrdersTests: XCTestCase {
    private enum Step: String, CaseIterable {
        case openRemoved, openOther, nextIsOther, previousIsRemoved, back
        case libraryRemoved, libraryOther, libraryNextIsOther, libraryPreviousIsRemoved, libraryBack
        case broughtBack, serverAnswers, deletedForGood, editStarts, editEnds, signOut
    }

    /// The songs by what they are, never by the ids a place holds.
    private enum Shows { case removed, other, cameBack }

    private struct World {
        var cameBack = false
        var answered = false
        var deleted = false
        var unsaved = false
    }

    private var world = World()
    private var orders = 0

    private lazy var facts = NavFacts(
        home: { .practice }, group: { nil }, nextDate: { "sun-1" },
        currentSongID: { [unowned self] in $0 == "new" && world.answered ? "new-on-server" : $0 },
        songExists: { [unowned self] in $0 == "removed" ? !world.deleted : true }, setlistHolds: { _, _ in false },
        holdsSongWork: { [unowned self] in world.unsaved }, keepsSongWork: { _ in false }, isInGroup: { _ in true }, openGroup: { _ in })

    override func setUp() async throws { continueAfterFailure = false }

    func testEveryOrderOfFourStepsAroundASongBroughtBack() {
        walk(AppPlace(), World(), (nil, nil), [])
        // Again with both pages on the removed song, so four steps reach what would take six.
        world = World()
        let open = [AppPlace.Event.opened(.song("removed", from: nil)), .libraryOpened(.song("removed"), onTop: false)]
        walk(open.reduce(AppPlace()) { $0.after($1, facts) }, World(), (.removed, .removed), [])
        XCTAssertGreaterThan(orders, 2 * 14 * 14 * 14 * 14, "14 of the 16 steps can be taken at any time")
    }

    private func walk(_ place: AppPlace, _ start: World, _ expected: (home: Shows?, library: Shows?), _ done: [Step]) {
        guard done.count < 4 else { return }
        for step in Step.allCases {
            // A song comes back once, and only then can the server answer its first save.
            if step == .broughtBack, start.cameBack { continue }
            if step == .serverAnswers, !start.cameBack || start.answered { continue }
            var expected = expected
            world = start
            var next = take(step, place, &expected)
            if world.deleted, !world.unsaved {
                if expected.home == .removed { expected.home = nil }
                if expected.library == .removed { expected.library = nil }
            }
            let order = done + [step]
            check(next, expected, order)
            next = next.after(.pagesLeft, facts)
            check(next, expected, order)
            orders += 1
            walk(next, world, expected, order)
        }
    }

    private func take(_ step: Step, _ place: AppPlace, _ expected: inout (home: Shows?, library: Shows?)) -> AppPlace {
        func move(_ event: AppPlace.Event) -> AppPlace { place.after(event, facts) }
        switch step {
        case .openRemoved:
            expected.home = .removed
            return move(.opened(.song("removed", from: nil)))
        case .openOther:
            expected.home = .other
            return move(.opened(.song("other", from: nil)))
        case .nextIsOther, .previousIsRemoved:
            let to = step == .nextIsOther ? Shows.other : .removed
            if expected.home != nil { expected.home = to }
            return move(.moved(to == .other ? "other" : "removed"))
        case .back:
            expected.home = nil
            return move(.stack([], on: .phone))
        case .libraryRemoved:
            expected.library = .removed
            return move(.libraryOpened(.song("removed"), onTop: false))
        case .libraryOther:
            expected.library = .other
            return move(.libraryOpened(.song("other"), onTop: false))
        case .libraryNextIsOther, .libraryPreviousIsRemoved:
            // Only a page that is open has a Next.
            guard expected.library != nil else { return place }
            expected.library = step == .libraryNextIsOther ? .other : .removed
            return move(.libraryMoved(step == .libraryNextIsOther ? "other" : "removed"))
        case .libraryBack:
            expected.library = nil
            return move(.libraryStack([]))
        case .broughtBack:
            world.cameBack = true
            if expected.home == .removed { expected.home = .cameBack }
            if expected.library == .removed { expected.library = .cameBack }
            return move(.songBroughtBack(removed: "removed", as: "new"))
        case .signOut:
            expected = (nil, nil)
            return move(.signedOut)
        case .serverAnswers: world.answered = true
        case .deletedForGood: world.deleted = true
        case .editStarts: world.unsaved = true
        case .editEnds: world.unsaved = false
        }
        return place
    }

    private func check(_ place: AppPlace, _ expected: (home: Shows?, library: Shows?), _ order: [Step], line: UInt = #line) {
        func id(_ shows: Shows?) -> String? {
            switch shows {
            case .removed: "removed"
            case .other: "other"
            case .cameBack: world.answered ? "new-on-server" : "new"
            case nil: nil
            }
        }
        let column = place.lineup.padColumns(facts).song
        let home = column.map { facts.currentSongID($0.shown) }
        let stack = place.phonePath(facts).compactMap(\.lineup)
        var library: String?
        if case .song(let opened)? = place.library.stack(facts).last { library = facts.currentSongID(place.library.moved ?? opened) }
        let stackHolds = stack == (column.map { [.song($0.opened, from: nil)] } ?? [])
        guard home != id(expected.home) || !stackHolds || library != id(expected.library) else { return }
        XCTFail(
            """
            \(order.map(\.rawValue).joined(separator: ", ")): expected \(id(expected.home) ?? "no page") on Home and \(id(expected.library) ?? "no page") in the \
            Library; Home has \(home ?? "no page"), its stack \(stack), the Library \(library ?? "no page")
            """, line: line)
    }
}
