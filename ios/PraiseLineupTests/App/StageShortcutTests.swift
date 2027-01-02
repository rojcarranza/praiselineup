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
    private func makeStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-shortcut-\(UUID().uuidString)"))
    }

    func testTheShortcutAsksForStageModeAndTheAppTakesTheRequest() async throws {
        let request = StageRequest.shared
        request.pending = false
        _ = try await OpenStageIntent().perform()
        XCTAssertTrue(request.pending, "the intent leaves a request for the app to open stage mode")
        request.pending = false
    }

    func testOnlyTheStageAddressOpensStageMode() {
        XCTAssertTrue(StageRequest.matches(NextDateSnapshot.stageURL))
        XCTAssertTrue(StageRequest.matches(URL(string: "praiselineup://stage")!))
        XCTAssertFalse(StageRequest.matches(URL(string: "praiselineup://other")!))
        XCTAssertFalse(StageRequest.matches(URL(string: "https://example.org/join/ABCD")!))
        XCTAssertFalse(StageRequest.matches(URL(string: "praiselineup-spotify://callback")!))
    }

    func testTheWidgetSnapshotHoldsThisSundaysLineupAndSurvivesTheSharedFile() throws {
        let store = makeStore()
        let snapshot = WidgetSnapshot.make(from: store)
        XCTAssertFalse(snapshot.isPractice)
        XCTAssertEqual(snapshot.date, store.nextDate.date)
        XCTAssertEqual(snapshot.songs.map(\.title), store.lineup.map(\.title), "the widget lists the songs stage mode plays, in order")
        XCTAssertEqual(snapshot.songs.map(\.key), store.lineup.map(\.key))
        XCTAssertFalse(snapshot.songs.isEmpty, "the sample church has a lineup")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-widget-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertNil(NextDateSnapshot.read(in: folder), "nothing is written yet")
        try snapshot.write(in: folder)
        XCTAssertEqual(NextDateSnapshot.read(in: folder), snapshot)
    }

    func testAJustMePlayerGetsTheirSetlistAndNoDate() {
        let store = makeStore()
        store.startJustMe()
        let snapshot = WidgetSnapshot.make(from: store)
        XCTAssertTrue(snapshot.isPractice)
        XCTAssertNil(snapshot.date)
        XCTAssertEqual(snapshot.songs.map(\.title), store.setlistSongs.map(\.title))
    }

    func testTheWidgetNamesTheDateInTheGroupsWords() throws {
        var snapshot = NextDateSnapshot(groupName: "The Wanderers", isPractice: false, date: nil, place: "", songs: [], isBand: true)
        XCTAssertEqual(snapshot.heading, "Next gig")
        snapshot.isBand = false
        XCTAssertEqual(snapshot.heading, "This Sunday")
        // A file an older version wrote has no kind.
        let saved = Data(#"{"groupName":"Sunday band","isPractice":false,"place":"","songs":[]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(NextDateSnapshot.self, from: saved).heading, "This Sunday")
    }

    func testAServiceThatIsOverNoLongerCountsAsThisSunday() {
        let service = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = NextDateSnapshot(groupName: "Band", isPractice: false, date: service, place: "", songs: [])
        XCTAssertFalse(snapshot.isPast(now: service.addingTimeInterval(3600)))
        XCTAssertTrue(snapshot.isPast(now: service.addingTimeInterval(5 * 3600)))
    }
}
