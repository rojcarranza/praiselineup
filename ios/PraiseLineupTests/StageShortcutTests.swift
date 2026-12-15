// Moved from ios/README.md, where this suite was described (README line 100):
//
// The Shortcut and widget (`StageShortcutTests`: the `OpenStageIntent` opens stage mode from Shortcuts, Siri,
// Spotlight and the Action button with no setup, the widget shows this Sunday's songs and keys from the app's
// snapshot written to the app group, survives a relaunch with the shared file, shows a just me player's setlist and
// no date, and a service past its time no longer counts as this Sunday).

import XCTest
@testable import PraiseLineup

/// Intent (PLS-125 item 14): a Shortcut opens stage mode, and a This Sunday widget shows this Sunday's songs and opens stage mode
/// when tapped. The widget reads what the app wrote, so these tests cover the app's side of both.
@MainActor
final class StageShortcutTests: XCTestCase {
    private func makeStore() -> ChurchStore {
        ChurchStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-shortcut-\(UUID().uuidString)"))
    }

    func testTheShortcutAsksForStageModeAndTheAppTakesTheRequest() async throws {
        let request = StageRequest.shared
        request.pending = false
        _ = try await OpenStageIntent().perform()
        XCTAssertTrue(request.pending, "the intent leaves a request for the app to open stage mode")
        request.pending = false
    }

    func testOnlyTheStageAddressOpensStageMode() {
        XCTAssertTrue(StageRequest.matches(ThisSundaySnapshot.stageURL))
        XCTAssertTrue(StageRequest.matches(URL(string: "praiselineup://stage")!))
        XCTAssertFalse(StageRequest.matches(URL(string: "praiselineup://other")!))
        XCTAssertFalse(StageRequest.matches(URL(string: "https://example.org/join/ABCD")!))
        XCTAssertFalse(StageRequest.matches(URL(string: "praiselineup-spotify://callback")!))
    }

    func testTheWidgetSnapshotHoldsThisSundaysLineupAndSurvivesTheSharedFile() throws {
        let store = makeStore()
        let snapshot = WidgetSnapshot.make(from: store)
        XCTAssertFalse(snapshot.isPractice)
        XCTAssertEqual(snapshot.date, store.thisSunday.date)
        XCTAssertEqual(snapshot.songs.map(\.title), store.lineup.map(\.title), "the widget lists the songs stage mode plays, in order")
        XCTAssertEqual(snapshot.songs.map(\.key), store.lineup.map(\.key))
        XCTAssertFalse(snapshot.songs.isEmpty, "the sample church has a lineup")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-widget-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertNil(ThisSundaySnapshot.read(in: folder), "nothing is written yet")
        try snapshot.write(in: folder)
        XCTAssertEqual(ThisSundaySnapshot.read(in: folder), snapshot)
    }

    func testAJustMePlayerGetsTheirSetlistAndNoDate() {
        let store = makeStore()
        store.startJustMe()
        let snapshot = WidgetSnapshot.make(from: store)
        XCTAssertTrue(snapshot.isPractice)
        XCTAssertNil(snapshot.date)
        XCTAssertEqual(snapshot.songs.map(\.title), store.setlistSongs.map(\.title))
    }

    func testAServiceThatIsOverNoLongerCountsAsThisSunday() {
        let service = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = ThisSundaySnapshot(groupName: "Band", isPractice: false, date: service, place: "", songs: [])
        XCTAssertFalse(snapshot.isPast(now: service.addingTimeInterval(3600)))
        XCTAssertTrue(snapshot.isPast(now: service.addingTimeInterval(5 * 3600)))
    }
}
