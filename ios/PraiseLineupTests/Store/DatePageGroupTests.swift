import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (the ask in full): "Nothing saved from a date's page, setlist or Roles sheet ever changes another group than the one the page was
/// opened for, also when both groups have a date that starts at the same time." A page keeps its date's id, and any group can be the open one
/// when a save is made, so an id has to name a date of one group. Checked over every order of up to two group changes between opening the
/// page and the save, for every way two groups come to a date that starts at the same time.
@MainActor
final class DatePageGroupTests: XCTestCase {
    private let me = UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true)
    /// By name, as the app orders them: the first one opens when the open group goes. The page is opened for Riverside.
    private let newLife = GroupDTO(id: UUID(), name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .leader)
    private let riverside = GroupDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: .leader)
    private let wanderers = GroupDTO(id: UUID(), name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .leader, kind: .band)

    /// How a group came to the date.
    private enum Made: CaseIterable {
        /// The empty Sunday a group with no date shows, a date planned for that same time, and one the server has given its own id.
        case empty, planned, sent
        /// Add service on the Schedule, a week later, and a date planned for that time.
        case added, plannedLater

        var laterWeek: Bool { self == .added || self == .plannedLater }
    }

    private enum Move: CaseIterable {
        /// The server's list comes without the group; the person leaves it on this phone.
        case riversideRemoved, riversideLeft, newLifeRemoved
        /// A tapped notification opens a group.
        case opensRiverside, opensNewLife, opensWanderers
        /// The person joins Riverside again, which opens it.
        case joinsRiversideAgain
    }

    /// Every list of up to `length` moves, the empty one included.
    private func orders(_ length: Int) -> [[Move]] {
        guard length > 0 else { return [[]] }
        return [[]] + orders(length - 1).flatMap { rest in Move.allCases.map { [$0] + rest } }
    }

    private func make(_ move: Move, in store: Store) {
        let listed = store.groups.map(\.church)
        switch move {
        case .riversideRemoved: store.reconcileGroups(listed.filter { $0.id != riverside.id })
        case .riversideLeft: store.removeGroup(riverside.id)
        case .newLifeRemoved: store.reconcileGroups(listed.filter { $0.id != newLife.id })
        case .opensRiverside: store.open(group: riverside.id)
        case .opensNewLife: store.open(group: newLife.id)
        case .opensWanderers: store.open(group: wanderers.id)
        case .joinsRiversideAgain:
            store.reconcileGroups(listed.filter { $0.id != riverside.id } + [riverside])
            store.open(group: riverside.id)
        }
    }

    /// The date in the group that is open, as the person's screens make it. All but the empty one hold a setlist and a player.
    private func date(_ made: Made, in store: Store) -> GroupDate {
        let sunday = store.nextDate
        let later = Calendar.current.date(byAdding: .day, value: 7, to: sunday.date)!
        let date: GroupDate
        switch made {
        case .empty: return sunday
        case .planned, .sent: date = store.planDate(kind: .service, date: sunday.date, place: "", sets: [], assignments: [:])
        case .added: date = store.addService()
        case .plannedLater: date = store.planDate(kind: .service, date: later, place: "", sets: [], assignments: [:])
        }
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: date.id)
        store.assign(["Drums": .name("Opa")], to: date.id)
        guard made == .sent else { return date }
        let id = UUID().uuidString
        store.renameService(date.id, to: id)
        return store.service(id)!
    }

    /// Every save a date's page, the setlist editor, the Schedule and a chart opened from the setlist make, by the id they hold.
    private let saves: [(name: String, run: @MainActor (Store, GroupDate) -> Void)] = [
        ("edit", { $0.updateDate($1.id, kind: .service, date: $1.date, place: "De Kroeg", sets: []) }),
        ("assign", { $0.assign(["Keys": .name("Ben")], to: $1.id) }),
        ("setlist", { $0.saveLineup(Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "vision")]), for: $1.id) }),
        ("publish", { $0.saveLineup($0.lineup(for: $1.id), for: $1.id, publish: true) }),
        ("sets", { $0.updateDate($1.id, kind: .gig, date: $1.date, place: "De Kroeg", sets: [GigSet(name: "Set 1", minutes: 45)]) }),
        ("team key", { $0.setLineupKey("D", for: "holy", on: $1.id) }),
        ("team tempo", { $0.saveTeamTempo(99, for: "holy", from: .date($1.id)) }),
        ("can't make it", { $0.setCantMake(true, for: $1) }),
        ("remove", { $0.removeService($1.id) }),
    ]

    func testASaveFromADatesPageChangesOnlyItsOwnGroupAfterEveryOrderOfMoves() {
        var wrong: [String: Int] = [:]
        var tried = 0
        for made in Made.allCases {
            for theirs in Made.allCases where theirs.laterWeek == made.laterWeek {
                let store = Store(directory: nil)
                store.setAccount(AccountSnapshot(user: me, church: riverside, teamID: UUID(), teamName: "Riverside band"))
                store.reconcileGroups([newLife, riverside, wanderers])
                var page: GroupDate!
                for (group, how) in [(newLife, theirs), (wanderers, theirs), (riverside, made)] {
                    store.open(group: group.id)
                    store.syncChurch(group.id, isLeader: true)
                    page = date(how, in: store)
                }
                XCTAssertEqual(store.churchName, "Riverside Church")
                let opened = store.state
                // Many orders end in the same groups with the same one open, and a save reads nothing else: it is tried once on each.
                var ends: [(open: UUID?, rows: [String: GroupRows])] = []
                for order in orders(2) {
                    store.mutate { $0 = opened }
                    tried += 1
                    for move in order { make(move, in: store) }
                    let end = (open: store.state.openGroupID, rows: store.state.groups.mapValues(\.rows))
                    guard !ends.contains(where: { $0.open == end.open && $0.rows == end.rows }) else { continue }
                    ends.append(end)

                    for save in saves {
                        let before = store.state.groups.mapValues(\.rows)
                        save.run(store, page)
                        let changed = store.state.groups.filter { $0.value.rows != before[$0.key] }.map(\.value.church.name).sorted()
                        if order.isEmpty { XCTAssertEqual(changed, ["Riverside Church"], "\(save.name) on a date \(made) saves nothing") }
                        for name in changed where name != "Riverside Church" || store.churchName != name {
                            wrong["\(save.name), page \(made), theirs \(theirs): \(name)", default: 0] += 1
                        }
                    }
                }
            }
        }
        // 1 + 7 + 49 orders, for each of the 9 + 4 pairs of dates that start together.
        XCTAssertEqual(tried, 57 * 13)
        XCTAssertEqual(wrong.map { "\($0) (\($1) times)" }.sorted(), [], "a save changed another group than its page's")
    }

    /// The owner's rule for a sync fault: test the same rule for every kind of saved thing and every move. The page of an event, and a post's
    /// menu, hold an id too: with New Life Church open, a delete or a report made there must not wait to be sent to New Life Church.
    func testADeleteOrReportOfAnotherGroupsEventOrPostLeavesNothingInTheOpenGroup() {
        let store = Store(directory: nil)
        store.setAccount(AccountSnapshot(user: me, church: riverside, teamID: UUID(), teamName: "Riverside band"))
        store.reconcileGroups([newLife, riverside])
        for group in [newLife, riverside] {
            store.open(group: group.id)
            store.syncChurch(group.id, isLeader: true)
        }
        let event = UUID().uuidString
        let post = UUID().uuidString
        let picnic = store.addGroupEvent(title: "Picnic", startsAt: store.nextDate.date, endsAt: nil, place: "Park", note: "")!.id
        let coffee = store.post(.post, body: "Coffee after the service").id
        store.mutate {
            $0.renameEvent(picnic, to: event)
            $0.renamePost(coffee, to: post)
        }
        let opened = store.state
        let taps: [(name: String, run: @MainActor () -> Void)] = [
            ("edit the event", { store.updateGroupEvent(event, title: "Walk", startsAt: store.nextDate.date, endsAt: nil, place: "Park", note: "") }),
            ("delete the event", { store.deleteGroupEvent(event) }),
            ("report the post", { store.report(post) }),
            ("remove the post", { store.remove(post) }),
            ("remove the post by the id it had before", { store.remove(coffee) }),
        ]
        for tap in taps {
            store.mutate { $0 = opened }
            tap.run()
            XCTAssertNotEqual(store.state.groups.mapValues(\.rows), opened.groups.mapValues(\.rows), "\(tap.name) does nothing in its own group")
            store.mutate { $0 = opened }
            store.open(group: newLife.id)
            let before = store.state.groups.mapValues(\.rows)
            tap.run()
            XCTAssertEqual(store.state.groups.mapValues(\.rows), before, "\(tap.name) changed New Life Church")
        }
    }

    /// The same fault inside one group: the first date's id must not come back for a second date that starts at the same time, once the server
    /// has given the first its own id, or once the first is removed.
    func testASecondDateAtTheSameTimeNeverTakesTheFirstOnesPlace() {
        for removed in [false, true] {
            let store = Store(directory: nil)
            store.setAccount(AccountSnapshot(user: me, church: riverside, teamID: UUID(), teamName: "Riverside band"))
            store.reconcileGroups([riverside])
            store.syncChurch(riverside.id, isLeader: true)
            let gig = store.planDate(kind: .gig, date: store.nextDate.date, place: "De Kroeg", sets: [], assignments: [:])
            store.renameService(gig.id, to: UUID().uuidString)
            if removed { store.removeService(gig.id) }
            let rehearsal = store.planDate(kind: .rehearsal, date: gig.date, place: "Studio", sets: [], assignments: [:])
            XCTAssertEqual(store.service(rehearsal.id)?.place, "Studio", "the new date's page opens another date")
            store.updateDate(rehearsal.id, kind: .rehearsal, date: rehearsal.date, place: "Studio 4", sets: [])
            XCTAssertEqual(store.service(rehearsal.id)?.place, "Studio 4")
            XCTAssertEqual(store.service(gig.id)?.place, removed ? nil : "De Kroeg", "a save for the second date changed the first")
        }
    }
}
