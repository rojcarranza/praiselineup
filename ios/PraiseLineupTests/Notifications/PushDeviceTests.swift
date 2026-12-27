import Testing

@testable import PraiseLineup

/// The moves of one phone's push registration: a mute changed offline, a sign-out that cannot reach the server, a deleted account,
/// a quick sign-in again and an app opened again. `after(_:)` is pure, so each test drives it with no server.
struct PushDeviceTests {
    private let token = "ab12"

    /// Runs the events in order and answers every call they asked for.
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

    @Test func aMuteChangedOfflineGoesAgainWhenTheAppComesBack() {
        let (failed, first) = run([.mutesChanged(["rota"]), .putFailed(token: token, muted: ["rota"])], from: sent())
        #expect(failed.phase == .failed)
        #expect(first == [.put(token: token, muted: ["rota"])])
        let (again, calls) = failed.after(.appActive)
        #expect(again.phase == .sending)
        #expect(calls == [.put(token: token, muted: ["rota"])])
    }

    @Test func theSameTokenAndMutesAreSentOnce() {
        let (device, calls) = run([.token(token), .signedIn, .token(token), .mutesChanged([]), .appActive, .putDone(token: token, muted: []), .appActive])
        #expect(device.phase == .sent)
        #expect(calls == [.put(token: token, muted: [])])
    }

    @Test func aChangeWhileOneRegisterIsOnItsWayWaitsForIt() {
        let (device, calls) = run([.token(token), .signedIn, .mutesChanged(["rota"]), .putDone(token: token, muted: [])])
        #expect(calls == [.put(token: token, muted: []), .put(token: token, muted: ["rota"])], "never two registers at once")
        #expect(device.phase == .sending)
    }

    /// Issue #1498: the server takes the unregister only with the old session, so that session is not ended before it lands.
    @Test func signingOutOfflineKeepsTheUnregisterAndItsSessionUntilThePhoneIsOnline() {
        let (queued, calls) = run([.signedOut(session: "old"), .deleteFailed(retry: true)], from: sent())
        #expect(calls == [.delete(token: token, session: "old")])
        #expect(queued.phase == .removing)
        let (again, retry) = queued.after(.appActive)
        #expect(retry == [.delete(token: token, session: "old")])
        let (done, last) = again.after(.deleteDone)
        #expect(done.phase == .unsent)
        #expect(last == [.endSession("old")])
        #expect(done.removals == [])
    }

    @Test func aRefusedUnregisterIsNotTriedAgain() {
        let (device, calls) = run([.signedOut(session: "old"), .deleteFailed(retry: false), .appActive], from: sent())
        #expect(calls == [.delete(token: token, session: "old"), .endSession("old")])
        #expect(device.phase == .unsent)
    }

    @Test func anEndedSessionOrADeletedAccountUnregistersNothingAndTheNextSignInRegisters() {
        let (gone, calls) = run([.sessionGone], from: sent())
        #expect(calls == [])
        #expect(gone.phase == .unsent)
        let (again, next) = gone.after(.signedIn)
        #expect(again.phase == .sending)
        #expect(next == [.put(token: token, muted: [])])
    }

    @Test func signingInAgainWhileTheUnregisterIsOnItsWayRegistersAfterIt() {
        let (device, calls) = run([.signedOut(session: "old"), .signedIn, .deleteDone], from: sent())
        #expect(calls == [.delete(token: token, session: "old"), .put(token: token, muted: []), .endSession("old")], "the register goes after the unregister")
        #expect(device.phase == .sending)
    }

    @Test func aRegisterThatLandsDropsAnUnregisterQueuedOffline() {
        let queued = run([.signedOut(session: "old"), .deleteFailed(retry: true)], from: sent()).0
        let (device, calls) = run([.signedIn, .putDone(token: token, muted: [])], from: queued)
        #expect(
            calls == [.put(token: token, muted: []), .endSession("old")],
            "the register moves the phone to the new person; the old unregister must not undo it")
        #expect(device.removals == [])
    }

    /// R10 in `proofs/tla/PushRegistration.tla` (issue #1352): a lost register takes nothing over.
    @Test func anUnregisterQueuedOfflineIsStillOwedWhenTheNextPersonsRegisterFails() {
        let queued = run([.signedOut(session: "old"), .deleteFailed(retry: true)], from: sent()).0
        let (_, calls) = run(
            [
                .signedIn, .putFailed(token: token, muted: []), .signedOut(session: "new"),
                .deleteDone, .deleteDone,
            ], from: queued)
        #expect(
            calls == [
                .put(token: token, muted: []), .delete(token: token, session: "new"), .delete(token: token, session: "old"), .endSession("new"),
                .endSession("old"),
            ])
    }

    @Test func signingOutWhileARegisterIsOnItsWayUnregistersAfterItLands() {
        let (device, calls) = run([.token(token), .signedIn, .signedOut(session: "old"), .putDone(token: token, muted: [])])
        #expect(calls == [.put(token: token, muted: []), .delete(token: token, session: "old")])
        #expect(device.phase == .removing)
    }

    @Test func signingOutBeforeThisPhoneHasATokenEndsTheSessionAtOnce() {
        let (device, calls) = run([.signedIn, .signedOut(session: "old")])
        #expect(calls == [.endSession("old")], "the server holds nothing for this phone to unregister")
        #expect(device.phase == .noToken)
    }

    /// Issue #1498: an app opened again signs out before Apple gives this launch the token.
    @Test func signingOutInAnAppOpenedAgainUnregistersTheTokenItKept() {
        let opened = PushDevice(token: token)
        let (device, calls) = run([.signedIn, .putDone(token: token, muted: []), .signedOut(session: "old")], from: opened)
        #expect(calls == [.put(token: token, muted: []), .delete(token: token, session: "old")])
        #expect(device.phase == .removing)
    }
}
