import AVFoundation
import SwiftUI
import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PRD section 6.6 rule 12, issue #1504): the tuner's microphone is open only while its page shows. Here the Tools page itself tells the
/// tuner: its two sides, a full-screen cover as stage mode's, and the app going behind another one. What the tuner makes of each order of those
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
            rootView: Page(place: place).environment(DisplaySettings(defaults: defaults)).environment(store).environment(account))
        window.makeKeyAndVisible()
        self.window = window
        XCTAssertTrue(becomes(open: true), "the Tuner page listens when it shows")
    }

    override func tearDown() async throws {
        place.segment = .metronome
        _ = becomes(open: false)
        window?.isHidden = true
        window = nil
        Tuner.microphone = .device
    }

    func testTheMetronomeSideClosesTheMicrophone() {
        place.segment = .metronome
        XCTAssertTrue(becomes(open: false))
        place.segment = .tuner
        XCTAssertTrue(becomes(open: true), "the tuner listens again on return")
    }

    func testAFullScreenCoverAsStageModesClosesTheMicrophone() {
        place.isCovered = true
        XCTAssertTrue(becomes(open: false))
        place.isCovered = false
        XCTAssertTrue(becomes(open: true), "the tuner listens again once the cover is gone")
    }

    func testTheAppBehindAnotherOneClosesTheMicrophone() {
        place.phase = .inactive
        XCTAssertFalse(becomes(open: false), "the microphone question itself makes the app inactive, with the page still on screen")
        place.phase = .background
        XCTAssertTrue(becomes(open: false))
        place.phase = .active
        XCTAssertTrue(becomes(open: true), "the tuner listens again when the app is back")
    }

    /// Whether the microphone is so within two seconds.
    private func becomes(open: Bool) -> Bool {
        let end = Date().addingTimeInterval(2)
        while isOpen != open, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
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
    @State private var walk = MetronomeWalk()

    var body: some View {
        NavigationStack { ToolsScreen(segment: $place.segment, walk: $walk) }
            .plFullScreenCover(isPresented: $place.isCovered) { Text("Stage mode") }
            .environment(\.scenePhase, place.phase)
    }
}
