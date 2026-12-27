// `AppNavTests` (a song taken out of its setlist leaves the iPhone's stack and the iPad's column, on this Sunday and on a date's page, and
// does not come back by itself; unsaved edits keep it, also under another tab of the iPhone, and a song that is deleted; Next and Previous,
// a renamed song and another group; unsaved edits wait for their group and hold back another first page; a trip through the sidebar keeps Tools' pick and the pages; Combine keeps where it opened to add to;
// Settings and the pages read the same on both layouts; a launch route; sign-out)

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1261): "Stop the faults where iPad-only state drifts from iPhone state, by keeping one navigation model per section." Its
/// three faults: "a song taken out of its setlist leaves both the phone path and the pad columns; a sidebar trip keeps the Tools pick; Combine
/// saves where it opened." The tests about Settings, a launch, sign-out and a song that is gone hold what PLS-492 change 31 asked of the
/// layouts' hand-over: turning a large iPhone or resizing an iPad window keeps the page. The place is read here as each layout reads it, over
/// a real store, so no shell is drawn.
@MainActor
final class AppNavTests: XCTestCase {
    private var dir: URL!
    private let gate = LeaveGate()
    private let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
    private let church = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    private let churchSong = "11111111-1111-1111-1111-111111111111"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-nav-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    /// The sample group, whose setlist this Sunday is Holy, Come Thou Fount, Be Thou My Vision, It Is Well and Amazing Grace.
    private func sampleGroup() -> (Store, AppNav) {
        let store = Store(directory: dir)
        return (store, nav(store))
    }
    private func twoGroups() -> (Store, AppNav) {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        return (store, nav(store))
    }
    private func nav(_ store: Store) -> AppNav { AppNav(facts: NavFacts(store: store, gate: gate)) }

    private func setlist(_ songIDs: [String], on dateID: String, _ store: Store) {
        store.saveLineup(Lineup(entries: songIDs.map { LineupEntry(songID: $0) }), for: dateID, publish: true)
    }
    private func pages(_ routes: DateRoute...) -> [PageRoute] { routes.map(PageRoute.lineup) }
    private func pages(_ routes: SettingsRoute...) -> [PageRoute] { routes.map(PageRoute.settings) }

    // MARK: The open song and its setlist

    func testASongTakenOutOfThisSundaysSetlistLeavesTheStackAndTheColumn() {
        let (store, nav) = sampleGroup()
        nav.send(.opened(.song("grace")))
        XCTAssertEqual(nav.phonePath, pages(.song("grace")))
        XCTAssertEqual(nav.padColumns.song?.shown, "grace")

        setlist(["holy", "fount"], on: store.nextDate.id, store)

        XCTAssertEqual(nav.phonePath, [], "the iPhone closes the chart")
        XCTAssertNil(nav.padColumns.song, "and the iPad does")
        XCTAssertTrue(nav.hasPagesThatLeft, "which the root view answers with pagesLeft")
        nav.send(.pagesLeft)
        setlist(["holy", "grace"], on: store.nextDate.id, store)
        XCTAssertEqual(nav.phonePath, [], "a song put back opens no page by itself")
        XCTAssertNil(nav.padColumns.song)
    }

    func testASongTakenOutOfADatesSetlistLeavesAndTheDateStays() {
        let (store, nav) = sampleGroup()
        let date = store.services[2].id
        setlist(["grace", "holy"], on: date, store)
        nav.send(.opened(.date(date)))
        nav.send(.opened(.song("grace", from: .date(date))))
        XCTAssertEqual(nav.phonePath, pages(.date(date), .song("grace", from: .date(date))))

        setlist(["holy"], on: date, store)

        XCTAssertEqual(nav.phonePath, pages(.date(date)), "this Sunday still plays the song, but the chart was opened from the other date")
        XCTAssertEqual(nav.padColumns.pages, pages(.date(date)))
        XCTAssertNil(nav.padColumns.song)
    }

    /// Issue #1261: the open song is checked against "unsaved edits on every read".
    func testUnsavedEditsKeepASongThatLeftItsSetlistOpenUntilTheyAreGone() {
        for holder in [LeaveGate.Holder.chartEdit, .songEditor] {
            let (store, nav) = sampleGroup()
            setlist(["grace"], on: store.nextDate.id, store)
            nav.send(.opened(.song("grace")))
            gate.hold(holder, true)

            setlist(["holy"], on: store.nextDate.id, store)

            XCTAssertEqual(nav.phonePath, pages(.song("grace")), "\(holder)")
            XCTAssertEqual(nav.padColumns.song?.shown, "grace", "\(holder)")
            gate.hold(holder, false)
            XCTAssertEqual(nav.phonePath, [], "\(holder)")
            XCTAssertNil(nav.padColumns.song, "\(holder)")
        }
    }

    /// Issue #1534: "An unsaved change in Edit chart is still there ... when a teammate removed the song while the person was on another tab
    /// of the iPhone app", for each way a song goes and each tab that keeps its pages.
    func testUnsavedEditsUnderAnotherTabKeepTheirPageHoweverItsSongGoes() {
        for way in WayOut.allCases {
            let gate = LeaveGate()
            let store = Store(directory: dir.appendingPathComponent("\(way)", isDirectory: true))
            let nav = AppNav(facts: NavFacts(store: store, gate: gate))
            var songPages: Int { way == .deletedInTheLibrary ? nav.libraryStack.count : nav.phonePath.count }
            let (tab, otherTab): (LeaveGate.Tab, LeaveGate.Tab) = way == .deletedInTheLibrary ? (.library, .home) : (.home, .library)
            let (page, otherPage) = (NSObject(), NSObject())
            open(way, store, nav)
            XCTAssertEqual(songPages, 1, "\(way)")
            gate.keep(.chartEdit, in: tab, by: ObjectIdentifier(page))

            take(way, store)

            XCTAssertEqual(songPages, 1, "\(way): the unsaved change waits")
            XCTAssertFalse(nav.hasPagesThatLeft, "\(way)")
            gate.keep(.chartEdit, in: nil, by: ObjectIdentifier(page))
            gate.keep(.chartEdit, in: otherTab, by: ObjectIdentifier(otherPage))
            XCTAssertEqual(songPages, 0, "\(way): work in another tab keeps no page here")
        }
    }

    private enum WayOut: CaseIterable { case offThisSunday, offADate, deletedInPractice, deletedInTheLibrary }

    private func open(_ way: WayOut, _ store: Store, _ nav: AppNav) {
        let own = Song(id: "mine", title: "Mine", artist: "Ruth", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello")
        switch way {
        case .offThisSunday: nav.send(.opened(.song("grace")))
        case .offADate:
            setlist(["grace"], on: store.services[2].id, store)
            nav.send(.opened(.song("grace", from: .date(store.services[2].id))))
        case .deletedInPractice:
            store.startJustMe()
            store.add(own)
            nav.send(.opened(.song("mine", from: nil)))
        case .deletedInTheLibrary:
            store.startJustMe()
            store.add(own)
            nav.send(.libraryOpened(.song("mine"), onTop: true))
        }
    }

    private func take(_ way: WayOut, _ store: Store) {
        switch way {
        case .offThisSunday: setlist(["holy"], on: store.nextDate.id, store)
        case .offADate: setlist(["holy"], on: store.services[2].id, store)
        case .deletedInPractice, .deletedInTheLibrary: store.removeSong("mine")
        }
    }

    /// Issue #1261: "Next and Previous write the model."
    func testNextMovesTheOpenSongOnBothLayoutsAndTheSongShownIsTheOneChecked() {
        let (store, nav) = sampleGroup()
        nav.send(.opened(.song("holy")))
        nav.send(.moved("fount"))
        XCTAssertEqual(nav.padColumns.song?.shown, "fount")
        XCTAssertEqual(nav.openSong?.shown, "fount")
        XCTAssertEqual(nav.phonePath, pages(.song("holy")), "the same page: a stack tells its pages apart by their first song")

        setlist(["fount", "grace"], on: store.nextDate.id, store)
        XCTAssertEqual(nav.openSong?.shown, "fount", "the song it was opened as may leave the setlist")
        setlist(["grace"], on: store.nextDate.id, store)
        XCTAssertNil(nav.openSong)
        XCTAssertEqual(nav.phonePath, [])
    }

    func testASongTheServerRenamedKeepsItsPage() {
        let (store, nav) = twoGroups()
        store.mutate {
            $0.customSongs.append(Song(id: "new-hymn", title: "New Hymn", artist: "Anna", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello"))
        }
        setlist(["new-hymn", churchSong], on: "sun-1", store)
        nav.send(.opened(.song("new-hymn", from: .date("sun-1"))))

        store.mutate { $0.renameSong("new-hymn", to: "33333333-3333-3333-3333-333333333333") }

        XCTAssertNil(store.state.customSongs.first { $0.id == "new-hymn" }, "the song goes by the server's id now")
        XCTAssertEqual(nav.phonePath, pages(.song("new-hymn", from: .date("sun-1"))))
        XCTAssertNotNil(nav.padColumns.song)
        XCTAssertTrue(nav.showsSong("33333333-3333-3333-3333-333333333333", from: .date("sun-1")), "its row lights and a tap keeps the page")
    }

    func testAnotherGroupClosesTheOpenSong() {
        let (store, nav) = twoGroups()
        setlist([churchSong], on: "sun-1", store)
        nav.send(.opened(.song(churchSong, from: .date("sun-1"))))
        XCTAssertNotNil(nav.openSong)

        store.open(group: band)

        XCTAssertNil(nav.openSong)
        XCTAssertEqual(nav.phonePath, [])
    }

    /// Issue #1549: "An unsaved change in Edit chart in the first tab is still there ... when another tab is in front and the person ... opens
    /// another group." A save goes to the open group, so the song's own is open again when the person is back.
    func testUnsavedEditsUnderAnotherTabWaitWhileAnotherGroupIsOpen() {
        let (store, nav) = twoGroups()
        let page = openUnsaved(in: store, nav)

        store.open(group: band)

        XCTAssertEqual(nav.phonePath, pages(.song(churchSong, from: .date("sun-1"))), "the unsaved change waits")
        XCTAssertFalse(nav.hasPagesThatLeft)
        XCTAssertFalse(nav.openGroupHoldsHiddenWork, "leaving the band would not close it")
        nav.send(.tab(.library))
        XCTAssertEqual(store.account?.church?.id, band, "another tab reads the group the person chose")
        nav.send(.tab(.lineup))
        XCTAssertEqual(store.account?.church?.id, church)
        withExtendedLifetime(page) {}
    }

    /// The rows of a group the person left are gone from the phone, and a save would have nowhere to go.
    func testUnsavedEditsGoWithAGroupThePersonLeft() {
        let (store, nav) = twoGroups()
        let page = openUnsaved(in: store, nav)
        XCTAssertTrue(nav.openGroupHoldsHiddenWork, "so leaving it asks first")

        store.removeGroup(church)

        XCTAssertEqual(nav.phonePath, [])
        nav.send(.pagesLeft)
        nav.send(.tab(.lineup))
        XCTAssertEqual(store.account?.church?.id, band)
        withExtendedLifetime(page) {}
    }

    /// Issue #1549: "... or the first tab gets another first page", which its stack is made again for: here the person's other group is gone.
    func testAnotherFirstPageWaitsForUnsavedEdits() {
        for isHidden in [true, false] {
            let gate = LeaveGate()
            let store = Store(directory: dir.appendingPathComponent("\(isHidden)", isDirectory: true))
            store.seedTwoGroups()
            let nav = AppNav(facts: NavFacts(store: store, gate: gate))
            let page = NSObject()
            setlist([churchSong], on: "sun-1", store)
            nav.send(.opened(.song(churchSong, from: .date("sun-1"))))
            if isHidden { gate.keep(.chartEdit, in: .home, by: ObjectIdentifier(page)) } else { gate.hold(.chartEdit, true, by: ObjectIdentifier(page)) }

            store.removeGroup(band)

            XCTAssertEqual(nav.lineupHome, .severalGroups, "hidden: \(isHidden)")
            XCTAssertEqual(nav.phonePath, pages(.song(churchSong, from: .date("sun-1"))), "hidden: \(isHidden)")
            if isHidden { gate.keep(.chartEdit, in: nil, by: ObjectIdentifier(page)) } else { gate.hold(.chartEdit, false, by: ObjectIdentifier(page)) }
            XCTAssertEqual(nav.lineupHome, .thisSunday, "hidden: \(isHidden)")
            XCTAssertEqual(nav.phonePath, [], "hidden: \(isHidden)")
        }
    }

    /// A song of the church's Sunday with an unsaved change, and Groups in front of it. The caller keeps the page it returns.
    private func openUnsaved(in store: Store, _ nav: AppNav) -> NSObject {
        let page = NSObject()
        setlist([churchSong], on: "sun-1", store)
        nav.send(.opened(.song(churchSong, from: .date("sun-1"))))
        nav.send(.tab(.team))
        gate.keep(.chartEdit, in: .home, by: ObjectIdentifier(page))
        return page
    }

    // MARK: Sections

    func testATripThroughTheSidebarKeepsToolsPickAndThePagesOfTheFirstTabAndTheLibrary() {
        let (_, nav) = sampleGroup()
        nav.send(.opened(.schedule))
        nav.send(.section(.tools))
        nav.send(.toolSegment(.tuner))
        nav.send(.section(.library))
        nav.send(.libraryOpened(.song("grace"), onTop: false))
        // The split view empties the stack of the section that was left.
        nav.send(.column([]))
        nav.send(.section(.settings))

        nav.send(.section(.tools))
        XCTAssertEqual(nav.tools.segment, .tuner)
        nav.send(.section(.lineup))
        XCTAssertEqual(nav.padColumns.pages, pages(.schedule))
        nav.send(.section(.library))
        XCTAssertEqual(nav.libraryStack, [.song("grace")])
    }

    func testCombineKeepsWhereItOpenedToAddTo() {
        let (store, nav) = twoGroups()
        store.addTarget = .group(band)
        nav.send(.libraryOpened(.combine(store.addTarget), onTop: false))

        store.addTarget = .mine

        XCTAssertEqual(nav.libraryStack, [.combine(.group(band))], "Add song's Add to changed beside the open page, on an iPad")
    }

    func testASongPageGoesWhenNoGroupHasTheSongAndOtherPagesStay() {
        let store = Store(directory: dir)
        store.startJustMe()
        store.add(Song(id: "mine", title: "Mine", artist: "Ruth", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello"))
        let nav = nav(store)
        nav.send(.opened(.song("mine", from: nil)))
        nav.send(.libraryOpened(.combine(.mine), onTop: true))
        nav.send(.libraryOpened(.song("mine"), onTop: true))
        XCTAssertEqual(nav.phonePath.count, 1)
        XCTAssertEqual(nav.libraryStack.count, 2)

        store.removeSong("mine")

        XCTAssertEqual(nav.phonePath, [], "Practice's song has no setlist, so it stays only while the song exists")
        XCTAssertEqual(nav.libraryStack, [.combine(.mine)])
    }

    // MARK: Both layouts read one place

    func testSettingsOpenOnThePhoneIsTheSettingsSectionOnThePad() {
        let (_, nav) = sampleGroup()
        nav.send(.opened(.schedule))
        nav.send(.opened(.song("grace")))
        nav.send(.stack(nav.phonePath + pages(.root, .notifications), on: .phone))
        XCTAssertEqual(nav.phonePath, pages(.schedule, .song("grace")) + pages(.root, .notifications), "in the order they were pushed")

        XCTAssertEqual(nav.section(on: .pad), .settings)
        XCTAssertEqual(nav.settings, [.notifications], "Settings' first page is the section itself, not a page pushed on it")
        XCTAssertEqual(nav.padColumns.pages, pages(.schedule))
        XCTAssertEqual(nav.padColumns.song?.opened, "grace")
    }

    func testTheSettingsSectionOnThePadOpensOverTheFirstTabOnThePhone() {
        let (_, nav) = sampleGroup()
        nav.send(.section(.settings))
        nav.send(.settingsPages(pages(.gallery)))

        XCTAssertEqual(nav.section(on: .phone), .lineup)
        XCTAssertEqual(nav.phonePath, pages(.root, .gallery))
    }

    func testTheSongThePadPickedIsNotPushedOnThePhoneUntilAPersonWantsIt() {
        let (_, nav) = sampleGroup()
        nav.send(.picked("holy"))
        XCTAssertEqual(nav.padColumns.song?.shown, "holy")
        XCTAssertEqual(nav.phonePath, [], "the iPad picks the first song by itself; nobody opened it")
        let page = nav.padColumns.song?.page

        nav.send(.opened(.song("holy")))

        XCTAssertEqual(nav.phonePath, pages(.song("holy")))
        XCTAssertEqual(nav.padColumns.song?.page, page, "its row was tapped: the chart that shows it stays as it is")
    }

    func testALaunchToSettingsOpensItOverTheFirstTabOnThePhone() {
        let facts = NavFacts(store: Store(directory: dir), gate: gate)
        let settings = AppPlace(LaunchRoute(section: .settings, settingsPath: [.notifications]), facts: facts)
        XCTAssertEqual(settings.section(on: .phone), .lineup)
        XCTAssertEqual(settings.phonePath(facts), pages(.root, .notifications))
        XCTAssertEqual(settings.section(on: .pad), .settings)
        let library = AppPlace(LaunchRoute(section: .library, libraryPath: [.song("grace")]), facts: facts)
        XCTAssertEqual(library.section(on: .phone), .library)
        XCTAssertEqual(library.phonePath(facts), [])
    }

    func testSettingsLeftOpenOnTheFirstTabDoesNotMoveAPersonOnAnotherTab() {
        let (_, nav) = sampleGroup()
        nav.send(.tab(.settings))
        nav.send(.tab(.library))
        XCTAssertEqual(nav.section(on: .pad), .library, "the person was reading Library, not Settings")
        XCTAssertEqual(nav.section(on: .phone), .library)
        XCTAssertEqual(nav.phonePath, pages(.root), "and it is still there under the first tab")
    }

    func testSignOutLeavesTheFirstTabWithNoPageOpenAnywhere() {
        let (_, nav) = sampleGroup()
        nav.send(.opened(.schedule))
        nav.send(.opened(.song("grace")))
        nav.send(.libraryOpened(.song("grace"), onTop: true))
        nav.send(.toolSegment(.tuner))
        nav.send(.tab(.settings))

        nav.send(.signedOut)

        XCTAssertEqual(nav.section(on: .phone), .lineup)
        XCTAssertEqual(nav.section(on: .pad), .lineup)
        XCTAssertEqual(nav.phonePath, [])
        XCTAssertEqual(nav.padColumns.pages, [])
        XCTAssertNil(nav.padColumns.song)
        XCTAssertEqual(nav.libraryStack, [], "a Library song page does not wait for the next account")
        XCTAssertEqual(nav.tools.segment, .metronome)
    }
}
