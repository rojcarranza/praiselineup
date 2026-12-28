// The Tuner page's own part of a finished string: the words VoiceOver says, and the ticks that go with the tuner's session. The order of the page's
// states is `TuningRoundTests`; what each state looks like is `TunerUITests` and the approved pictures.

import SwiftUI
import Testing

@testable import PracticeAudio
@testable import PraiseLineup

@MainActor @Suite(.serialized) struct TunerToolTests {
    /// Intent (the goal of the owner's ask "i know when to move to other string to tune"): "VoiceOver says Low E in tune, next, the A string"; the
    /// approved design adds "All 6 strings in tune", and Chromatic has no next string.
    @Test(arguments: [
        ("guitar.standard", 0, 1, "Low E in tune, next, the A string"), ("guitar.standard", 5, nil, "All 6 strings in tune"),
        ("chromatic", 45, nil, "A in tune"),
    ])
    func voiceOverSaysTheFinishedStringAndTheNext(id: String, string: Int, next: Int?, words: String) throws {
        let tuning = try #require((Tuning.catalog + [.chromatic]).first { $0.id == id })
        #expect(TunerWords.finished(string, next: next, tuning: tuning) == words)
    }

    /// Intent (PRD 7.3 screen 16: the ticks are this visit's): the tuner forgets its string when the page is left or stage mode covers it, and the
    /// page must forget its ticks with it. `ToolsTunerPageTests` shows that the cover makes this same call.
    @Test func theTicksGoWhenTheTunersSessionEnds() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let tuner = Tuner()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: TunerTool(tuner: tuner).padding())
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func picture() -> Data? {
            UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }.pngData()
        }
        func becomes(_ isSo: () -> Bool) async -> Bool {
            let end = Date().addingTimeInterval(60)
            while !isSo(), Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
            return isSo()
        }
        var untouched = picture()
        let isSteady = await becomes {
            defer { untouched = picture() }
            return untouched == picture()
        }
        try #require(isSteady)

        tuner.markListeningForTests()
        for i in 0..<12 { tuner.ingest(PitchReading(frequency: 110), at: Date(timeIntervalSince1970: 1_000 + Double(i) * 0.1)) }
        try #require(tuner.isInTune)
        let showsTheString = await becomes { picture() != untouched }
        try #require(showsTheString)
        // The page holds the tuner to the D only once the A has finished.
        var time = 1_001.2
        let holdsTheNext = await becomes {
            tuner.ingest(PitchReading(frequency: 146.8), at: Date(timeIntervalSince1970: time))
            time += 0.1
            return tuner.lockedString == 2
        }
        try #require(holdsTheNext, "the A string finishes, and the D is next")

        tuner.page(shows: false)
        let isFresh = await becomes { picture() == untouched }
        #expect(isFresh, "the page is as it was before the string was tuned")
    }
}
