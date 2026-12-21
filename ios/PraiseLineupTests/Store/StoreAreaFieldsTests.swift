// Every stored field of the saved state belongs to one store area, so a field added later is given an area before it can be written unobserved.

import XCTest

@testable import PraiseLineup

/// Intent (PLS-1091 item 6, second half): each area of `ChurchState` is its own observed value, so every stored field must be listed in
/// `StoreArea.fieldAreas`, or a write to it would redraw no screen. The field names are read from the types themselves (`Mirror`).
@MainActor
final class StoreAreaFieldsTests: XCTestCase {
    private func labels(_ value: Any) -> Set<String> { Set(Mirror(reflecting: value).children.compactMap(\.label)) }

    func testEveryStoredFieldIsGivenAnArea() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-fields-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ChurchStore(directory: dir)
        store.seedTwoGroups()
        let state = store.state
        let group = try XCTUnwrap(state.groups.values.first)
        let sync = try XCTUnwrap(group.rows.sync ?? SyncState(churchID: group.church.id))
        let types: [(String, Any)] = [("ChurchState", state), ("ParkedGroup", group), ("GroupRows", group.rows), ("SyncState", sync)]
        for (name, value) in types {
            let listed = Set(try XCTUnwrap(StoreArea.fieldAreas[name]).keys)
            XCTAssertEqual(labels(value), listed, "\(name): a stored field has no area, or an area names a field that is gone")
        }
    }
}
