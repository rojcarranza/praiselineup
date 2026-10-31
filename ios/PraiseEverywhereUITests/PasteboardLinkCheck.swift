import XCTest
import notify

/// Intent (task PREB-50's goal): "Pictures taken from a simulator with a keyboard up never show pasteboard text, so none can reach a card
/// or a commit." The scheme's test pre-action closes the link that copies the Mac's clipboard into the simulator
/// (`ios/Tools/close_pasteboard_link.sh`). That script fails silently, and a run without the scheme never runs it, so every UI test fails here
/// when the link's daemon has run since. The test bundle's principal class, so it covers `-only-testing` runs and the picture harnesses too.
final class PasteboardLinkCheck: NSObject, XCTestObservation {
    override init() {
        super.init()
        XCTestObservationCenter.shared.addTestObserver(self)
    }

    func testCaseWillStart(_ testCase: XCTestCase) {
        guard let simulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] else { return }
        var token: Int32 = 0
        var active: UInt64 = 0
        notify_register_check("com.apple.coredevice.pasteboard.active", &token)
        notify_get_state(token, &active)
        notify_cancel(token)
        guard active != 0 else { return }
        testCase.record(XCTIssue(type: .system, compactDescription: "This simulator can receive the Mac's clipboard, so a picture can show its text. Run ios/Tools/close_pasteboard_link.sh \(simulator)."))
    }
}
