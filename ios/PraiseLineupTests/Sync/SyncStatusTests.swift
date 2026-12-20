import XCTest

@testable import PraiseLineup

/// PLS-492 change 5: how the last round ended stays while the next round runs, so the Update the app banner and the Offline line do not blink.
final class SyncStatusTests: XCTestCase {
    func testARoundRunningKeepsHowTheLastOneEnded() {
        for ended in [SyncStatus.Outcome.offline, .updateRequired("1.2"), .failed("The server is busy.")] {
            var status = SyncStatus()
            status.after(.roundEnded(ended))
            status.after(.roundStarted)
            XCTAssertTrue(status.isRunning)
            XCTAssertEqual(status.outcome, ended, "a round that has only started changes nothing about the outcome")
            status.after(.roundEnded(.idle))
            XCTAssertFalse(status.isRunning)
            XCTAssertEqual(status.outcome, .idle, "the next round's end replaces it")
        }
    }
}
