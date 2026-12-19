import XCTest
import notify

/// Intent (task PREB-50's goal): "Pictures taken from a simulator with a keyboard up never show pasteboard text, so none can reach a card
/// or a commit." The scheme's test pre-action closes the link that keeps the simulator's pasteboard and the Mac's clipboard in step
/// (`ios/Tools/close_pasteboard_link.sh`). That script fails silently, and a run without the scheme never runs it, so every UI test fails here
/// when the link's daemon has run since. The test bundle's principal class, so it covers `-only-testing` runs and the picture harnesses too.
final class PasteboardLinkCheck: NSObject, XCTestObservation {
    private let simulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"]
    private let uiTestCaseCheck = UITestCaseCheck()

    private var daemonHasRun: Bool {
        var token: Int32 = 0
        var active: UInt64 = 0
        notify_register_check("com.apple.coredevice.pasteboard.active", &token)
        notify_get_state(token, &active)
        notify_cancel(token)
        return active != 0
    }

    override init() {
        super.init()
        XCTestObservationCenter.shared.addTestObserver(self)
        // As the principal class it also adds the check that every UI test case is a UITestCase (UITestCase.swift).
        XCTestObservationCenter.shared.addTestObserver(uiTestCaseCheck)
    }

    func testBundleWillStart(_ testBundle: Bundle) {
        // Whatever came across before the link closed. Only once it has: an open link would carry this to the Mac's clipboard and every other simulator.
        guard simulator != nil, !daemonHasRun, UIPasteboard.general.numberOfItems > 0 else { return }
        UIPasteboard.general.items = []
    }

    func testCaseWillStart(_ testCase: XCTestCase) {
        guard let simulator, daemonHasRun else { return }
        testCase.record(
            XCTIssue(
                type: .system,
                compactDescription:
                    "This simulator can receive the Mac's clipboard, so a picture can show its text. Run ios/Tools/close_pasteboard_link.sh \(simulator)."))
    }
}
