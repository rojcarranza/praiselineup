import XCTest

@testable import PraiseLineup

/// Captain's ask (PLS-125 item 6): the server names the oldest app it still serves, and the app says "update the app", not "offline".
/// The 426 body is the shape the backend's `MinimumVersionTests` pins.
@MainActor
final class SyncUpdateRequiredTests: SyncTestCase {
    func testAnAppTheServerNoLongerServesIsToldToUpdateNotOfflineAndKeepsItsQueue() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        let tooOld: (Data) -> (Int, String) = { _ in
            (426, #"{"reason":"This version of PraiseLineup is too old. Update the app to keep syncing.","minimumAppVersion":"1.2"}"#)
        }
        for key in SyncStub.routes.keys { SyncStub.routes[key] = tooOld }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = tooOld
        store.setReady(true, for: song)
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .updateRequired("1.2"))
        XCTAssertEqual(store.outbox, [.ready(sunday, song)], "an update answer is not a refusal: the change stays queued")
        XCTAssertNil(store.lastRefusal)

        stubChurch(role: "member")
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (204, "") }
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle, "once the server serves this app again, the queue goes up")
        XCTAssertEqual(store.outbox, [])
    }

    func testEveryRequestNamesTheAppVersion() async {
        let (_, _, engine) = await signedIn()
        SyncStub.log.removeAll()
        await engine.syncNow()
        let shown = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        XCTAssertNotNil(shown)
        XCTAssertFalse(SyncStub.log.isEmpty)
        XCTAssertTrue(SyncStub.log.allSatisfy { $0.appVersion == shown })
    }
}
