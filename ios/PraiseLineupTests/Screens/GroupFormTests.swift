import SwiftUI
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (the ask: a form begun for one group is never saved into another): a sheet keeps the group it was opened for though the screen
/// that presents it draws it again after another group opened, it is given the reason its Save is locked, and one that closes itself is told.
@MainActor
final class GroupFormTests: XCTestCase {
    func testASheetKeepsItsGroupAndLocksWhenThatGroupIsLost() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-group-form-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let newLife = GroupDTO(id: UUID(), name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .leader)
        let riverside = GroupDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: .leader)
        let store = Store(directory: dir)
        store.setAccount(
            AccountSnapshot(
                user: UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true), church: riverside, teamID: UUID(), teamName: "Riverside band"))
        store.reconcileGroups([newLife, riverside])

        let seen = Seen()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Presenter(store: store, seen: seen))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        spin(until: { seen.forms.last != nil })
        XCTAssertEqual(seen.forms.last, Seen.Form(presenter: "New Life Church, Riverside Church", group: "Riverside Church", lock: nil))

        store.reconcileGroups([newLife])
        spin(until: { seen.lost > 0 })
        XCTAssertEqual(
            seen.forms.last,
            Seen.Form(presenter: "New Life Church", group: "Riverside Church", lock: "You are no longer in Riverside Church, so this can't be saved."))
        XCTAssertEqual(seen.lost, 1)
    }

    private func spin(until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(30)
        while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }
}

@MainActor private final class Seen {
    struct Form: Equatable { var presenter: String, group: String, lock: String? }
    var forms: [Form] = []
    var lost = 0
}

/// Draws the sheet again whenever the person's groups change, as the group's page does.
private struct Presenter: View {
    let store: Store
    let seen: Seen

    var body: some View {
        let groups = store.groups.map(\.church.name).joined(separator: ", ")
        GroupForm(store, onLost: count) { Form(presenter: groups, group: $0, seen: seen) }
    }

    private func count() { seen.lost += 1 }

    private struct Form: View {
        let presenter: String
        let group: FormGroup
        let seen: Seen
        @Environment(\.plSheetLock) private var lock

        var body: some View {
            seen.forms.append(Seen.Form(presenter: presenter, group: group.name, lock: lock))
            return Text(group.name)
        }
    }
}
