// Moved from ios/README.md, where this suite was described (README line 99):
//
// `ShellCarryTests` (the iPhone's Sunday stack read back in push order and rebuilt, Settings and the Sunday pages
// carried between the iPhone and iPad shells, Settings left open on Sunday leaving a person on another tab where they
// are, a launch route to Settings opening from Sunday on the phone, sign-out leaving Sunday with no page open, and a
// page of a song the group no longer has dropped)
//
// `ReviewListRequestTests` (a tapped report push waits for Members and the review list before it scrolls, and ends on
// another segment)

import SwiftUI
import XCTest
@testable import PraiseLineup

/// Intent (PLS-492 change 31, shell-place): turning a large iPhone or resizing an iPad window keeps the page, Settings and its pages come
/// across, sign-out leaves nothing open, and a page of a song the group no longer has is dropped. The shells stay out of it: these are the rules
/// the root view applies.
final class ShellCarryTests: XCTestCase {
    private func phonePath(_ sunday: [SundayRoute], settings: [SettingsRoute] = []) -> NavigationPath {
        var path = NavigationPath()
        for route in sunday { path.append(route) }
        for route in settings { path.append(route) }
        return path
    }

    // The phone's stack is type-erased; the carry reads it back through its coded form, so this pins that form on the system in use.
    func testAPhoneStackReadsBackInTheOrderItWasPushed() {
        let path = phonePath([.schedule, .date("d1")], settings: [.root, .notifications, .group(.forms)])
        XCTAssertEqual(ShellCarry.stack(of: path), ShellCarry.Stack(sunday: [.schedule, .date("d1")], settings: [.root, .notifications, .group(.forms)]))
        XCTAssertEqual(ShellCarry.stack(of: NavigationPath()), ShellCarry.Stack())
    }

    func testAStackAnotherTypeIsInGetsNothingCarried() {
        var path = NavigationPath()
        path.append(SundayRoute.schedule)
        path.append(42)
        XCTAssertNil(ShellCarry.stack(of: path), "a page this does not know is not guessed at")
    }

    func testAStackRebuildsAsTheSamePath() {
        let stack = ShellCarry.Stack(sunday: [.date("d1")], settings: [.root, .stageFocus])
        XCTAssertEqual(ShellCarry.stack(of: ShellCarry.path(of: stack)), stack)
    }

    func testSettingsOpenOnThePhoneOpensAsTheSettingsSectionOnThePad() {
        let stack = ShellCarry.Stack(sunday: [.song("s1"), .schedule], settings: [.root, .notifications])
        let place = ShellCarry.toPad(stack, section: .sunday, settingsPath: [])
        XCTAssertEqual(place.section, .settings)
        XCTAssertEqual(place.settingsPath, [.notifications], "the root is the section itself, not a page pushed on it")
        XCTAssertEqual(place.sundayPath, [.song("s1"), .schedule], "one song at the front, then the pages over This Sunday")
    }

    func testThePhonesSundayPagesGoToThePadColumn() {
        let place = ShellCarry.toPad(ShellCarry.Stack(sunday: [.date("d1")]), section: .library, settingsPath: [])
        XCTAssertEqual(place.section, .library, "the tab the person was on stays")
        XCTAssertEqual(place.sundayPath, [.date("d1")])
    }

    func testTheSettingsSectionOnThePadOpensFromSundayOnThePhone() {
        let moved = ShellCarry.toPhone(section: .settings, settingsPath: [.gallery], sundayPath: [])
        XCTAssertEqual(moved.section, .sunday)
        XCTAssertEqual(moved.stack, ShellCarry.Stack(settings: [.root, .gallery]))
    }

    func testThePadsChosenSongIsNotPushedOnThePhone() {
        let moved = ShellCarry.toPhone(section: .sunday, settingsPath: [], sundayPath: [.song("s1"), .schedule])
        XCTAssertEqual(moved.stack, ShellCarry.Stack(sunday: [.schedule]), "the pad picks the first song by itself; nobody opened it")
    }

    func testALaunchRouteToSettingsOpensItFromSundayOnThePhone() {
        let moved = ShellCarry.launchOnPhone(section: .settings, settingsPath: [.notifications])
        XCTAssertEqual(moved?.section, .sunday)
        XCTAssertEqual(moved?.stack, ShellCarry.Stack(settings: [.root, .notifications]))
        XCTAssertNil(ShellCarry.launchOnPhone(section: .library, settingsPath: []))
    }

    func testSettingsLeftOpenOnSundayDoesNotMoveAPersonOnAnotherTab() {
        let stack = ShellCarry.Stack(sunday: [.date("d1")], settings: [.root, .notifications])
        let place = ShellCarry.toPad(stack, section: .library, settingsPath: [])
        XCTAssertEqual(place.section, .library, "the person was reading Library, not Settings")
        XCTAssertEqual(place.sundayPath, [.date("d1")])
        let back = ShellCarry.toPhone(section: place.section, settingsPath: place.settingsPath, sundayPath: place.sundayPath)
        XCTAssertEqual(back.section, .library, "turning back lands on Library again")
    }

    func testSignOutLeavesTheAppOnSundayWithNoPageOpen() {
        let filled = ShellCarry.Place(section: .settings, settingsPath: [.notifications], sundayPath: [.song("s1"), .schedule],
                                      libraryPath: [.song("s1"), .combine],
                                      phoneStack: ShellCarry.Stack(sunday: [.date("d1")], settings: [.root, .gallery]))
        let place = ShellCarry.signedOut(filled)
        XCTAssertEqual(place.section, .sunday)
        XCTAssertEqual(place.settingsPath, [])
        XCTAssertEqual(place.sundayPath, [])
        XCTAssertEqual(place.libraryPath, [], "a Library song page does not wait for the next account")
        XCTAssertEqual(place.phoneStack, ShellCarry.Stack(), "nor does the phone's Settings stack")
    }

    func testAPageOfASongTheGroupNoLongerHasIsDropped() {
        let has: (String) -> Bool = { $0 == "kept" }
        XCTAssertEqual(ShellCarry.pruned([.song("gone"), .schedule, .song("kept")], songExists: has), [.schedule, .song("kept")])
        XCTAssertEqual(ShellCarry.pruned([LibraryRoute.song("gone"), .combine], songExists: has), [.combine])
        let stack = ShellCarry.Stack(sunday: [.song("gone")], settings: [.root])
        XCTAssertEqual(ShellCarry.pruned(stack, songExists: has), ShellCarry.Stack(sunday: [], settings: [.root]), "Settings is not about a group")
    }
}

/// Intent (PLS-492 page-requests): a tapped report push scrolls Members to the review list even when the reports arrive after the push.
final class ReviewListRequestTests: XCTestCase {
    func testTheScrollWaitsForTheListInsteadOfBeingSpentOnTheFirstTry() {
        let request = ReviewListRequest.idle.after(.asked)
        XCTAssertEqual(request.after(.shown(segment: .members, listShown: false)), .waiting, "no reports yet: nothing to scroll to")
        XCTAssertEqual(request.after(.shown(segment: .members, listShown: true)), .idle, "the reports arrived: scroll now")
        XCTAssertEqual(ReviewListRequest.idle.after(.shown(segment: .members, listShown: true)), .idle, "once: nothing asked, no scroll")
    }

    func testTheRequestEndsWhenThePersonMovesToAnotherSegment() {
        let request = ReviewListRequest.idle.after(.asked)
        XCTAssertEqual(request.after(.shown(segment: .feed, listShown: true)), .waiting)
        XCTAssertEqual(request.after(.segmentChanged(.members)), .waiting)
        XCTAssertEqual(request.after(.segmentChanged(.feed)), .idle, "a later visit to Members is not the push's")
    }
}
