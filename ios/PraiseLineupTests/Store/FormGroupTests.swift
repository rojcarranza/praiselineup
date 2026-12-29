import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (the ask in full): "A date, church event or post begun for one group is never saved into another group when the first one is left
/// or removed before Save." The rule, over every order of up to three moves between opening the form and Save: what a form saves is in
/// the group it was opened for, or nowhere, and it is saved whenever that group is the open one.
@MainActor
final class FormGroupTests: XCTestCase {
    private let me = UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true)
    /// By name, as the app orders them: the first one opens when the open group goes. The form is opened for Riverside.
    private let newLife = GroupDTO(id: UUID(), name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .leader)
    private let riverside = GroupDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: .leader)
    private let wanderers = GroupDTO(id: UUID(), name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .leader, kind: .band)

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

    /// The names of the groups the person is in and of the open one, worked out from the moves alone.
    private struct Expected {
        var mine: Set = ["New Life Church", "Riverside Church", "The Wanderers"]
        var open = "Riverside Church"

        mutating func after(_ move: Move) {
            switch move {
            case .riversideRemoved, .riversideLeft: lose("Riverside Church")
            case .newLifeRemoved: lose("New Life Church")
            case .opensRiverside: show("Riverside Church")
            case .opensNewLife: show("New Life Church")
            case .opensWanderers: show("The Wanderers")
            case .joinsRiversideAgain:
                mine.insert("Riverside Church")
                show("Riverside Church")
            }
        }
        private mutating func lose(_ name: String) {
            mine.remove(name)
            if open == name { open = mine.min()! }
        }
        private mutating func show(_ name: String) { if mine.contains(name) { open = name } }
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

    func testWhatAFormSavesIsInItsOwnGroupOrNowhereAfterEveryOrderOfMoves() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-form-group-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let at = PLClock.now.addingTimeInterval(9 * 86_400)
        var saved = 0
        // 1 + 7 + 49 + 343 orders.
        let orders = Set(orders(3))
        XCTAssertEqual(orders.count, 400)
        for (n, order) in orders.enumerated() {
            let store = Store(directory: dir.appendingPathComponent("\(n)", isDirectory: true))
            store.setAccount(AccountSnapshot(user: me, church: riverside, teamID: UUID(), teamName: "Riverside band"))
            store.reconcileGroups([newLife, riverside, wanderers])
            let form = FormGroup(store)
            var expected = Expected()
            for move in order {
                make(move, in: store)
                expected.after(move)
            }
            XCTAssertEqual(store.churchName, expected.open, "\(order)")
            let opens = expected.open == "Riverside Church"

            form.save(in: store) { store.post(.post, body: "Bring a coat") }
            form.save(in: store) { store.addGroupEvent(title: "Picnic", startsAt: at, endsAt: nil, place: "", note: "") }
            form.save(in: store) { store.planDate(kind: .service, date: at, place: "", sets: [], assignments: [:]) }
            form.save(in: store) { store.setParts(store.parts + ["Harp"]) }
            var askedOf: [String] = []
            let answered = await form.ask(in: store) {
                askedOf.append(store.churchName)
                return true
            }

            for group in [newLife, riverside, wanderers] {
                let held = kindsSaved(in: group.id, of: store, at: at)
                let wanted = group.id == riverside.id && opens ? ["post", "event", "date", "roles"] : []
                XCTAssertEqual(held, wanted, "\(group.name) after \(order)")
            }
            XCTAssertEqual(askedOf, opens ? ["Riverside Church"] : [], "\(order)")
            XCTAssertEqual(answered, opens, "\(order)")
            XCTAssertEqual(form.lock(in: store)?.contains("Riverside Church"), opens ? nil : true, "\(order)")
            saved += opens ? 1 : 0
        }
        XCTAssertTrue((1..<orders.count).contains(saved), "orders that save and orders that do not were both tried")
    }

    /// Which of the four things the test saves a group holds; nothing for a group that is not on the phone.
    private func kindsSaved(in id: UUID, of store: Store, at date: Date) -> [String] {
        let read: (Store) -> [String] = { store in
            [
                store.team.posts.contains { $0.body == "Bring a coat" } ? "post" : nil,
                store.churchEvents.contains { $0.title == "Picnic" } ? "event" : nil,
                store.services.contains { $0.date == date } ? "date" : nil,
                store.parts.contains("Harp") ? "roles" : nil,
            ].compactMap { $0 }
        }
        return store.account?.church?.id == id ? read(store) : store.inGroup(id, read) ?? []
    }

    /// The two reasons a form gives: the group is no longer theirs, or another one is open.
    func testTheReasonSaysWhetherTheGroupIsStillTheirs() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-form-group-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = Store(directory: dir)
        store.setAccount(AccountSnapshot(user: me, church: riverside, teamID: UUID(), teamName: "Riverside band"))
        store.reconcileGroups([newLife, riverside, wanderers])
        let form = FormGroup(store)
        XCTAssertNil(form.lock(in: store))
        store.open(group: wanderers.id)
        XCTAssertEqual(form.lock(in: store), "Another group is open now, so this can't be saved to Riverside Church.")
        store.removeGroup(riverside.id)
        XCTAssertEqual(form.lock(in: store), "You are no longer in Riverside Church, so this can't be saved.")
    }
}
