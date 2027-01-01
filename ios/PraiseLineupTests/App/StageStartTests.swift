// Starting stage mode while the app shows something else (`StageStartTests`: in the iPhone's and the iPad's layout, a set asked for from
// outside the app, as Siri, the widget and a link ask, while a question or a page's own sheet is asked for, comes up or is up, shows and plays; a
// start with no songs says so at the same moments; and a second start leaves the set up)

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
