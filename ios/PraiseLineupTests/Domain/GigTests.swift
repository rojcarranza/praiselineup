import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-4 piece 9, PRD M "Gigs, rehearsals and sets"): a date has a kind, a place and sets with a typed length;
/// a lineup's songs sit in those sets; stage mode says "Set 1 · Song 1 of 5"; older stores and servers without these fields still read.
@MainActor
final class GigTests: XCTestCase {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-gig-\(UUID().uuidString)")
    private func makeStore() -> Store { Store(directory: dir) }
    private let twoSets = [GigSet(name: "Set 1", minutes: 45), GigSet(name: "Set 2", minutes: 40)]

    func testADateSavedBeforeGigsStillReadsAsAService() throws {
        let old = #"{"id":"s-1","date":0,"assignments":{"Leader":"Anna Visser"},"lineup":"none"}"#
        let service = try JSONDecoder().decode(GroupDate.self, from: Data(old.utf8))
        XCTAssertEqual(service.kind, .service)
        XCTAssertEqual(service.place, "")
        XCTAssertEqual(service.setCount, 1, "a date with no sets has one")
        XCTAssertFalse(service.isGig)
    }

    func testPlanningAGigKeepsPlaceAndSetsAcrossARelaunch() {
        let store = makeStore()
        let start = Date.now.addingTimeInterval(86400 * 10)
        let gig = store.planDate(kind: .gig, date: start, place: "  The Pavilion ", sets: twoSets, assignments: [:])
        XCTAssertEqual(gig.place, "The Pavilion")
        let again = Store(directory: dir)
        let read = again.service(gig.id)
        XCTAssertEqual(read?.kind, DateKind.gig)
        XCTAssertEqual(read?.sets, twoSets)
        XCTAssertEqual(read?.setName(1), "Set 2")
        XCTAssertEqual(read?.setMinutes(0), 45)
    }

    func testTwoDatesAtTheSameTimeGetOwnIDs() {
        let store = makeStore()
        let when = Date.now.addingTimeInterval(86400 * 3)
        let a = store.planDate(kind: .rehearsal, date: when, place: "", sets: [], assignments: [:])
        let b = store.planDate(kind: .gig, date: when, place: "", sets: [], assignments: [:])
        XCTAssertNotEqual(a.id, b.id)
    }

    func testStagePlacesCountSongsPerSetAndStayEmptyForOneSet() {
        let store = makeStore()
        let when = Date.now.addingTimeInterval(86400 * 4)
        let gig = store.planDate(kind: .gig, date: when, place: "", sets: twoSets, assignments: [:])
        let ids = Array(SampleGroup.lineup.prefix(3))
        var lineup = Lineup()
        lineup.entries = [LineupEntry(songID: ids[0], set: 0), LineupEntry(songID: ids[1], set: 1), LineupEntry(songID: ids[2], set: 1)]
        store.saveLineup(lineup, for: gig.id, publish: false)
        let places = store.stagePlaces(for: gig.id)
        XCTAssertEqual(places.map(\.set), [1, 2, 2])
        XCTAssertEqual(places.map(\.number), [1, 1, 2])
        XCTAssertEqual(places.map(\.count), [1, 2, 2])
        XCTAssertEqual(places[1].setName, "Set 2")
        XCTAssertEqual(places[1].setCount, 2)

        store.updateDate(gig.id, kind: .gig, date: when, place: "", sets: [twoSets[0]])
        XCTAssertTrue(store.stagePlaces(for: gig.id).isEmpty, "one set shows plain 'Song 1 of 3'")
        XCTAssertEqual(store.lineup(for: gig.id).entries.compactMap(\.set).filter { $0 > 0 }.count, 0, "songs from a removed set move into the last set left")
    }

    /// Intent (PLS-886): practising a passed band date keeps its "Set 1 · Song 2 of 5" lines, though a passed date is off the shown list.
    func testStagePlacesStayForAPassedTwoSetDate() {
        let store = makeStore()
        let gig = store.planDate(kind: .gig, date: Date.now.addingTimeInterval(-86400 * 9), place: "", sets: twoSets, assignments: [:])
        let ids = Array(SampleGroup.lineup.prefix(3))
        var lineup = Lineup()
        lineup.entries = [LineupEntry(songID: ids[0], set: 0), LineupEntry(songID: ids[1], set: 1), LineupEntry(songID: ids[2], set: 1)]
        store.saveLineup(lineup, for: gig.id, publish: false)
        // On a synced group the shown list drops the date once it has passed, though it is still stored.
        let church = GroupDTO(id: UUID(), name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .churchAdmin, kind: .band)
        store.mutate {
            $0.account = AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Ruth", ageConfirmed16: true), church: church)
            $0.sync = SyncState(churchID: church.id)
        }
        XCTAssertFalse(store.services.contains { $0.id == gig.id }, "the passed date is off the shown list")
        let places = store.stagePlaces(for: gig.id)
        XCTAssertEqual(places.map(\.set), [1, 2, 2])
        XCTAssertEqual(places.map(\.number), [1, 1, 2])
    }

    func testSundayBodyCarriesTheGigFieldsToTheServer() throws {
        let store = makeStore()
        let when = Date.now.addingTimeInterval(86400 * 6)
        let gig = store.planDate(kind: .gig, date: when, place: "Café Noord", sets: twoSets, assignments: [:])
        let body = store.state.sundayBody(gig)
        XCTAssertEqual(body.kind, "gig")
        XCTAssertEqual(body.place, "Café Noord")
        XCTAssertEqual((body.sets ?? []).map(\.minutes), [45, 40])
    }

    /// Intent (PLS-529 change D): a church leader's date form sends only what the server takes, a service with no sets; a band's form keeps Gig and Rehearsal.
    func testAGroupsDatesTakeOnlyTheKindsItsServerTakes() {
        XCTAssertEqual(DateKind.allowed(in: .church), [.service])
        XCTAssertEqual(DateKind.allowed(in: .band), [.gig, .rehearsal])
        XCTAssertFalse(DateKind.service.takesSets)
        XCTAssertTrue(DateKind.gig.takesSets)
        XCTAssertTrue(DateKind.rehearsal.takesSets)
    }

    func testAKindTheGroupDoesNotTakeOpensAsTheGroupsUsualOne() {
        XCTAssertEqual(DateKind.gig.resolved(in: .church), .service, "a church date saved as a gig heals on its next save")
        XCTAssertEqual(DateKind.service.resolved(in: .band), .gig, "a band date stored as a service opens as a gig")
        XCTAssertEqual(DateKind.rehearsal.resolved(in: .band), .rehearsal)
        XCTAssertEqual(DateKind.service.resolved(in: .church), .service)
    }
}
