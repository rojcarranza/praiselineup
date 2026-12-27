import AVFoundation
import SwiftUI
import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PRD section 6.6 rule 12, issue #1504): the tuner's microphone is open only while its page shows. Here the Tools page itself tells the
/// tuner: its two sides, stage mode's cover, and the app going behind another one. What the tuner makes of each order of those
/// is `proofs/cases/R12.sh`. The microphone is a stand-in, so nothing is recorded.
@MainActor
final class ToolsTunerPageTests: XCTestCase {
    private let place = Place()
    private var window: UIWindow?
    private var isOpen = false

    override func setUp() async throws {
        Tuner.microphone = TunerMicrophone(
            ask: { true },
            input: { engine in
                let node = AVAudioMixerNode()
                engine.attach(node)
                return node
            },
            start: { [unowned self] _ in isOpen = true },
            stop: { [unowned self] _ in isOpen = false })
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ToolsTunerPageTests"))
        let store = Store(directory: nil)
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), photosDirectory: nil)
        window.rootViewController = UIHostingController(
            rootView: Page(place: place).environment(DisplaySettings(defaults: defaults)).environment(store).environment(account)
                .environment(PushModel(settings: NotificationSettings(defaults: defaults))))
        window.makeKeyAndVisible()
        self.window = window
        let listens = await becomes(open: true)
        XCTAssertTrue(listens, "the Tuner page listens when it shows")
    }

    override func tearDown() async throws {
        place.segment = .metronome
        _ = await becomes(open: false)
        window?.isHidden = true
        window = nil
        Tuner.microphone = .device
    }

    func testTheMetronomeSideClosesTheMicrophone() async {
        place.segment = .metronome
        let closed = await becomes(open: false)
        XCTAssertTrue(closed)
        place.segment = .tuner
        let opened = await becomes(open: true)
        XCTAssertTrue(opened, "the tuner listens again on return")
    }

    func testStageModeOverToolsClosesTheMicrophone() async {
        place.isCovered = true
        let closed = await becomes(open: false)
        XCTAssertTrue(closed)
        place.isCovered = false
        let opened = await becomes(open: true)
        XCTAssertTrue(opened, "the tuner listens again once stage mode ends")
    }

    func testTheAppBehindAnotherOneClosesTheMicrophone() async {
        place.phase = .inactive
        let closedInactive = await becomes(open: false)
        XCTAssertFalse(closedInactive, "the microphone question itself makes the app inactive, with the page still on screen")
        place.phase = .background
        let closedBehind = await becomes(open: false)
        XCTAssertTrue(closedBehind)
        place.phase = .active
        let openedInFront = await becomes(open: true)
        XCTAssertTrue(openedInFront, "the tuner listens again when the app is back")
    }

    /// Whether the microphone is so within two seconds. It waits with `await`: a run loop spun inside `setUp` holds the main queue, where the
    /// tuner's own work waits.
    private func becomes(open: Bool) async -> Bool {
        let end = Date().addingTimeInterval(2)
        while isOpen != open, Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
        return isOpen == open
    }
}

@MainActor @Observable private final class Place {
    var segment = ToolSegment.tuner
    var isCovered = false
    var phase = ScenePhase.active
}

private struct Page: View {
    @Bindable var place: Place
    @Environment(PushModel.self) private var push
    @State private var walk = MetronomeWalk()

    var body: some View {
        NavigationStack { ToolsScreen(segment: $place.segment, walk: $walk) }
            // As StageRunHost in RootView covers the shell and says so.
            .plFullScreenCover(isPresented: $place.isCovered) { Text("Stage mode") }
            .onChange(of: place.isCovered, initial: true) { _, playing in push.holdsStage = playing }
            .environment(\.scenePhase, place.phase)
    }
}
