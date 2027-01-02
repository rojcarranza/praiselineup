// What Icon and color says after Save for a group the server took the person out of (`LookSheetTests`)

import XCTest

@testable import PraiseLineup

/// Intent: a leader takes somebody out of a group, and their phone has not heard yet. They pick an icon for it and tap Save: the sheet must not
/// close as if the pick was kept. What each answer of the server means for a pick is `GroupLookTests`, and what the sheet does when the
/// phone hears of a lost group by itself is `OpenWorkTableTests`.
@MainActor
final class LookSheetTests: XCTestCase {
    func testSaveForAGroupTheServerTookThePersonOutOfKeepsTheSheetAndSaysWhy() async throws {
        let app = try WholeApp()
        do {
            // The server answers every address of a group the person is not in with 404, as the stub does on its own.
            SyncStub.routes["GET churches"] = { _ in
                (200, #"[{"id":"\#(WholeApp.band)","name":"The Wanderers","role":"leader","country":"","kind":"band"}]"#)
            }
            app.nav.send(.tab(.team))
            app.nav.send(.groupPage(false))
            try await app.open(panel: "LookSheet")
            try await app.press("Heart")
            try await app.press("Save")
            try await app.wait("why it cannot be saved") { app.shows("You are no longer in New Life Church, so this can't be saved.") }
            try await app.rest()
            XCTAssertTrue(app.isPicked("Heart"), "the pick stays on the sheet. On screen: \(app.labels)")
        } catch { XCTFail("\(error)") }
        try await app.close()
    }
}
