import SwiftUI
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (the ask in full): "Nothing saved from a date's page, setlist or Roles sheet ever changes another group than the one the page was
/// opened for." The group a screen was opened for goes while the screen is up, and New Life Church is open in its place.
/// The setlist editor saves each letter as it is typed, and a letter can arrive after the other group has opened and before the editor is
/// drawn again: it must go nowhere, from the editor of one date and from the one of a group's next date. A role typed
/// in the Roles sheet stays there.
@MainActor
final class LostGroupDateScreensTests: XCTestCase {
    private let newLife = GroupDTO(id: UUID(), name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .leader)
    private let riverside = GroupDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: .leader)

    func testALetterTypedInTheSetlistAfterItsGroupIsLostIsSavedToNoOtherGroup() throws {
        try type("Pray after the second song", in: { LineupEditorScreen(subject: .date($0.nextDate.id)) })
        try type("Pray after the second song", in: { LineupEditorScreen(subject: .nextDate(FormGroup($0))) })
    }

    /// Intent (the owner's ruling of December 2026: "What someone types stays when its page closes for any reason").
    func testARoleTypedInTheRolesSheetStaysWhenItsGroupIsLost() throws {
        let store = riversideOpen()
        var closed = 0
        let window = try show(PartsListSheet(onClose: { closed += 1 }), of: store)
        defer { window.isHidden = true }
        spin(until: { self.first(UITextField.self, in: window) != nil })
        let role = try XCTUnwrap(first(UITextField.self, in: window), "the sheet offers no new role")
        XCTAssertTrue(role.becomeFirstResponder())
        role.insertText("Saxophone")
        let before = store.state.groups.mapValues(\.rows)
        let turn = expectation(description: "the sheet is drawn for the lost group")
        store.reconcileGroups([newLife])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { turn.fulfill() }
        wait(for: [turn], timeout: 30)
        XCTAssertEqual(store.churchName, "New Life Church")
        XCTAssertEqual(closed, 0, "the sheet closed with the role typed in it")
        XCTAssertEqual(first(UITextField.self, in: window)?.text, "Saxophone")
        XCTAssertEqual(store.state.groups[newLife.id]?.rows, before[newLife.id], "the role changed New Life Church")
    }

    private func type(_ words: String, in editor: (Store) -> LineupEditorScreen, line: UInt = #line) throws {
        let store = riversideOpen()
        let window = try show(NavigationStack { editor(store) }, of: store)
        defer { window.isHidden = true }
        spin(until: { self.first(UITextView.self, in: window) != nil })
        let note = try XCTUnwrap(first(UITextView.self, in: window), "the editor shows no script note", line: line)
        XCTAssertTrue(note.becomeFirstResponder(), line: line)
        note.insertText(words)
        XCTAssertEqual(store.lineup(for: store.nextDate.id).scriptNote, words, "typing saves to Riverside while it is open", line: line)

        store.reconcileGroups([newLife])
        XCTAssertEqual(store.churchName, "New Life Church")
        let before = store.state.groups.mapValues(\.rows)
        note.insertText(".")
        spin(until: { self.first(UITextView.self, in: window) == nil })
        XCTAssertEqual(store.state.groups.mapValues(\.rows), before, "the letter changed New Life Church", line: line)
        XCTAssertNil(first(UITextView.self, in: window), "the editor is still drawn for a group that is gone", line: line)
    }

    /// Ruth leads both churches, neither has a date yet, and Riverside is open.
    private func riversideOpen() -> Store {
        let store = Store(directory: nil)
        store.setAccount(
            AccountSnapshot(
                user: UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true), church: riverside, teamID: UUID(), teamName: "Riverside band"))
        store.reconcileGroups([newLife, riverside])
        for group in [newLife, riverside] {
            store.open(group: group.id)
            store.syncChurch(group.id, isLeader: true)
        }
        return store
    }

    private func show(_ screen: some View, of store: Store) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: screen.environment(store))
        window.makeKeyAndVisible()
        return window
    }

    private func first<Field: UIView>(_ kind: Field.Type, in view: UIView) -> Field? {
        (view as? Field) ?? view.subviews.lazy.compactMap { self.first(kind, in: $0) }.first
    }

    private func spin(until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(30)
        while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }
}
