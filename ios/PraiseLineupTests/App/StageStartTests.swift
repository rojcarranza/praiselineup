// Starting stage mode while the app shows something else (`StageStartTests`: in the iPhone's and the iPad's layout, a set asked for from
// outside the app, as Siri, the widget and a link ask, while a question or a page's own sheet is asked for, comes up or is up, shows and plays; a
// start with no songs says so at the same moments; a set is up too when a share sheet or a page's own sheet is asked for just after its start,
// goes when it ends, and the next one shows; a set that cannot be shown ends; and a second start leaves the set up)

import XCTest

@testable import PraiseLineup

/// Intent (issue #1689's goal): "A set that Siri, a widget or a link starts while an alert or a sheet is opening or open comes up on the
/// screen, or the start is refused in words; it never counts as playing with nothing shown." In the app's own root view, with each panel at
/// the pace a person sees; `LineupServerGroupUITests` and `StageModeUITests` do the same with the link itself.
@MainActor
final class StageStartTests: XCTestCase {
    /// Where the panel is when the set is asked for. Until SwiftUI has drawn, UIKit does not know of a panel the app has asked for.
    private enum Moment: CaseIterable { case justAskedFor, onItsWayUp, open }
    private static let cases = [false, true].flatMap { wide in Moment.allCases.map { ($0, wide) } }

    func testASetAskedForOverAQuestionShows() async throws {
        for (moment, wide) in Self.cases {
            try await ask(at: moment, wide: wide, over: Self.question) { app in
                try await app.wait("stage mode over the question, \(moment), wide \(wide)") { app.shows("Hold to exit") }
                XCTAssertTrue(app.push.holdsStage, "the set is on the screen and does not count as playing, \(moment), wide \(wide)")
            }
        }
    }

    func testASetAskedForOverAPagesOwnSheetShows() async throws {
        for (moment, wide) in Self.cases {
            try await ask(at: moment, wide: wide, over: Self.sheet) { app in
                try await app.wait("stage mode over the sheet, \(moment), wide \(wide)") { app.shows("Hold to exit") }
                XCTAssertTrue(app.push.holdsStage, "the set is on the screen and does not count as playing, \(moment), wide \(wide)")
            }
        }
    }

    /// Intent (issue 1722's goal): "A set started in the moment after a tap on Share, before iOS shows its share sheet, is on the screen." The
    /// sheet is asked for from just before the start to just before the set begins, as iOS does not say how long it takes, and in the moment
    /// the app shows an empty page to learn whether iOS takes one, which is when it cannot know.
    func testASetAskedForJustAfterATapOnShareShows() async throws {
        for wide in [false, true] {
            for wait in [0, 20, 40, 60] {
                try await play(wide: wide, "a tap on Share after \(wait) ms") { app in
                    try await Task.sleep(for: .milliseconds(wait))
                    app.share()
                }
            }
            try await play(wide: wide, "a tap on Share as the app asks iOS") { app in
                try await app.wait("a page on its way up") { app.isOpeningAPanel }
                app.share()
            }
        }
    }

    /// Intent (the same goal): "the app checks after the start that the set is really on the screen." A page's own sheet that comes just after
    /// the start took the set down, or its place.
    func testASetShowsWhenAPagesOwnSheetIsAskedForJustAfterTheStart() async throws {
        let panel = Self.sheet
        for wide in [false, true] {
            try await play(wide: wide, "a page's own sheet") { app in
                try await app.wait("the start") { app.push.holdsStage }
                try panel(app)
            }
        }
    }

    func testASetThatCannotBeShownEnds() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let run = StageRun()
        XCTAssertEqual(run.start(dateID: nil, songIDs: [WholeApp.song], firstRun: false), .none)
        await StageCover().show(run) {}
        XCTAssertFalse(run.isPlaying, "the set plays unseen")
    }

    func testAStartWithNoSongsSaysSoOverAPagesOwnSheet() async throws {
        for (moment, wide) in Self.cases {
            try await ask(at: moment, wide: wide, over: Self.sheet, songs: false) { app in
                try await app.wait("the reason no set starts, \(moment), wide \(wide)") { app.shows("No songs to play yet") }
                XCTAssertFalse(app.push.holdsStage, "a start with no songs counts as playing, \(moment), wide \(wide)")
            }
        }
    }

    /// iOS shows one alert at a time, so the reason comes once the question is answered.
    func testAStartWithNoSongsSaysSoOnceAQuestionIsAnswered() async throws {
        for (moment, wide) in Self.cases {
            try await ask(at: moment, wide: wide, over: Self.question, songs: false) { app in
                try await app.press("Keep theirs")
                try await app.wait("the reason no set starts, \(moment), wide \(wide)") { app.shows("No songs to play yet") }
                XCTAssertFalse(app.push.holdsStage, "a start with no songs counts as playing, \(moment), wide \(wide)")
            }
        }
    }

    /// A set closed by a second start opens again at once, from its first song, so this looks the whole time.
    func testASecondStartLeavesTheSetUp() async throws {
        for wide in [false, true] {
            try await ask(at: .open, wide: wide, over: Self.sheet) { app in
                try await app.wait("stage mode over the sheet, wide \(wide)") { app.shows("Hold to exit") }
                try await app.rest()
                StageRequest.shared.request()
                let end = ContinuousClock.now + .seconds(1.5)
                while app.push.holdsStage, ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
                XCTAssertTrue(app.push.holdsStage && app.shows("Hold to exit"), "a second start closed the set that plays, wide \(wide)")
            }
        }
    }

    /// Starts a set, does `meanwhile`, and looks whether the set is up once nothing moves any more, goes when it ends, and the next one shows.
    private func play(wide: Bool, _ what: String, meanwhile: (WholeApp) async throws -> Void) async throws {
        try SlowTests.pages.skipUnlessAsked()
        let app = try WholeApp(wide: wide)
        do {
            app.nav.send(.opened(.lineupEditor(FormGroup(app.store))))
            try await app.wait("the lineup editor") { !MacSmoke.panels(showing: "AddToLineupSheet").isEmpty }
            try await app.rest()
            app.movesAtItsOwnPace()
            StageRequest.shared.request()
            try await meanwhile(app)
            try await app.wait("stage mode with \(what), wide \(wide)") { app.isAtRest && app.shows("Hold to exit") }
            XCTAssertTrue(app.push.holdsStage, "the set is on the screen and does not count as playing with \(what), wide \(wide)")
            _ = app.run.exit()
            try await app.wait("the page after \(what), wide \(wide)") { app.isAtRest && !app.push.holdsStage && !app.shows("Hold to exit") }
            StageRequest.shared.request()
            try await app.wait("the next set after \(what), wide \(wide)") { app.isAtRest && app.shows("Hold to exit") }
        } catch { XCTFail("\(error)") }
        try await app.close()
    }

    /// A song changed on the server while this phone edited it, which a sync asks about with no tap.
    private static func question(_ app: WholeApp) throws {
        let mine = try XCTUnwrap(app.store.song(WholeApp.song))
        app.store.mutate { $0.sync?.record(SongConflict(mine: mine, theirs: mine, theirsVersion: 2)) }
    }
    private static func sheet(_ app: WholeApp) throws { try XCTUnwrap(MacSmoke.panels(showing: "AddToLineupSheet").first).open() }

    private func ask(
        at moment: Moment, wide: Bool, over panel: (WholeApp) throws -> Void, songs: Bool = true, then: (WholeApp) async throws -> Void
    ) async throws {
        try SlowTests.pages.skipUnlessAsked()
        // A start that fails leaves an app that can open no panel again, so each moment gets an app of its own.
        let app = try WholeApp(wide: wide)
        do {
            if !songs { app.store.mutate { $0.lineups = [:] } }
            app.nav.send(.opened(.lineupEditor(FormGroup(app.store))))
            try await app.wait("the lineup editor") { !MacSmoke.panels(showing: "AddToLineupSheet").isEmpty }
            try await app.rest()
            app.movesAtItsOwnPace()
            try panel(app)
            switch moment {
            case .justAskedFor: break
            case .onItsWayUp: try await app.wait("the panel on its way up") { app.isOpeningAPanel }
            case .open:
                try await app.wait("the panel on its way up") { app.isOpeningAPanel }
                try await app.rest()
            }
            StageRequest.shared.request()
            try await then(app)
        } catch { XCTFail("\(error)") }
        try await app.close()
    }
}
