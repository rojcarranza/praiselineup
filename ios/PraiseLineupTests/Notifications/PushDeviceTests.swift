import XCTest

@testable import PraiseLineup

/// The moves of one phone's push registration: a mute changed offline, a sign-out that cannot reach the server, a deleted account
/// and a quick sign-in again. `after(_:)` is pure, so each test drives it with no server.
final class PushDeviceTests: XCTestCase {
    private let token = "ab12"

    /// Runs the events in order; `answers` is what the server said to each call, in order.
    private func run(_ events: [PushDevice.Event], from start: PushDevice = PushDevice()) -> (PushDevice, [PushDevice.Call]) {
        var device = start
        var calls: [PushDevice.Call] = []
        for event in events {
            let (next, made) = device.after(event)
            device = next
            calls += made
        }
        return (device, calls)
    }

    private func sent() -> PushDevice { run([.token(token), .signedIn, .putDone(token: token, muted: [])]).0 }

    func testAMuteChangedOfflineGoesAgainWhenTheAppComesBack() {
        let (failed, first) = run([.mutesChanged(["rota"]), .putFailed(token: token, muted: ["rota"])], from: sent())
        XCTAssertEqual(failed.phase, .failed)
        XCTAssertEqual(first, [.put(token: token, muted: ["rota"])])
        let (again, calls) = failed.after(.appActive)
        XCTAssertEqual(again.phase, .sending)
        XCTAssertEqual(calls, [.put(token: token, muted: ["rota"])])
    }

    func testTheSameTokenAndMutesAreSentOnce() {
        let (device, calls) = run([.token(token), .signedIn, .token(token), .mutesChanged([]), .appActive, .putDone(token: token, muted: []), .appActive])
        XCTAssertEqual(device.phase, .sent)
        XCTAssertEqual(calls, [.put(token: token, muted: [])])
    }

    func testAChangeWhileOneRegisterIsOnItsWayWaitsForIt() {
        let (device, calls) = run([.token(token), .signedIn, .mutesChanged(["rota"]), .putDone(token: token, muted: [])])
        XCTAssertEqual(calls, [.put(token: token, muted: []), .put(token: token, muted: ["rota"])], "never two registers at once")
        XCTAssertEqual(device.phase, .sending)
    }

    func testSigningOutOfflineKeepsTheUnregisterUntilThePhoneIsOnline() {
        let (queued, calls) = run([.signedOut(session: "old"), .deleteFailed(retry: true)], from: sent())
        XCTAssertEqual(calls, [.delete(token: token, session: "old")])
        XCTAssertEqual(queued.phase, .removing)
        let (again, retry) = queued.after(.appActive)
        XCTAssertEqual(retry, [.delete(token: token, session: "old")])
        let (done, none) = again.after(.deleteDone)
        XCTAssertEqual(done.phase, .unsent)
        XCTAssertEqual(none, [])
        XCTAssertEqual(done.removals, [])
    }

    func testARefusedUnregisterIsNotTriedAgain() {
        let (device, _) = run([.signedOut(session: "old"), .deleteFailed(retry: false)], from: sent())
        XCTAssertEqual(device.removals, [])
        XCTAssertEqual(device.phase, .unsent)
    }

    func testAnEndedSessionOrADeletedAccountUnregistersNothingAndTheNextSignInRegisters() {
        let (gone, calls) = run([.sessionGone], from: sent())
        XCTAssertEqual(calls, [])
        XCTAssertEqual(gone.phase, .unsent)
        let (again, next) = gone.after(.signedIn)
        XCTAssertEqual(again.phase, .sending)
        XCTAssertEqual(next, [.put(token: token, muted: [])])
    }

    func testSigningInAgainWhileTheUnregisterIsOnItsWayRegistersAfterIt() {
        let (device, calls) = run([.signedOut(session: "old"), .signedIn, .deleteDone], from: sent())
        XCTAssertEqual(calls, [.delete(token: token, session: "old"), .put(token: token, muted: [])], "the register goes after the unregister")
        XCTAssertEqual(device.phase, .sending)
    }

    func testARegisterThatLandsDropsAnUnregisterQueuedOffline() {
        let queued = run([.signedOut(session: "old"), .deleteFailed(retry: true)], from: sent()).0
        let (device, calls) = run([.signedIn, .putDone(token: token, muted: [])], from: queued)
        XCTAssertEqual(calls, [.put(token: token, muted: [])], "the register moves the phone to the new person; the old unregister must not undo it")
        XCTAssertEqual(device.removals, [])
    }

    /// SignOutStops in `docs/state-machines/PushRegistration.tla` (issue #1352): a lost register takes nothing over.
    func testAnUnregisterQueuedOfflineIsStillOwedWhenTheNextPersonsRegisterFails() {
        let queued = run([.signedOut(session: "old"), .deleteFailed(retry: true)], from: sent()).0
        let (_, calls) = run(
            [
                .signedIn, .putFailed(token: token, muted: []), .signedOut(session: "new"),
                .deleteDone, .deleteDone,
            ], from: queued)
        XCTAssertEqual(calls, [.put(token: token, muted: []), .delete(token: token, session: "new"), .delete(token: token, session: "old")])
    }

    func testSigningOutWhileARegisterIsOnItsWayUnregistersAfterItLands() {
        let (device, calls) = run([.token(token), .signedIn, .signedOut(session: "old"), .putDone(token: token, muted: [])])
        XCTAssertEqual(calls, [.put(token: token, muted: []), .delete(token: token, session: "old")])
        XCTAssertEqual(device.phase, .removing)
    }
}
