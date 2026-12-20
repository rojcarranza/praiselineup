import XCTest

@testable import PraiseLineup

/// Intent (PLS-374, machine 4, "First-run flow"): one page value picks first run's page and its way out, and a group that is made
/// but not loaded retries instead of trapping the person. Each test names the audit's fault it covers.
final class FirstRunFlowTests: XCTestCase {
    private let group = UUID(uuidString: "E982D215-C45E-4CA3-89E8-7E19F253B3B7")!
    private let otherGroup = UUID(uuidString: "5B0C6E0A-6B57-4E43-9B0F-0D2B8C4F2A11")!
    private let code = "RT4-MWL"

    private func newInstall(signedIn: Bool = false) -> FirstRunFlow {
        FirstRunFlow(route: nil, identity: false, signedIn: signedIn)
    }
    private func inApp() -> FirstRunFlow { FirstRunFlow(route: nil, identity: true, signedIn: false) }

    func testLaunchShowsTheRightPageForWhoThePhoneKnows() {
        XCTAssertEqual(newInstall().page, .welcome)
        XCTAssertEqual(newInstall(signedIn: true).page, .choose, "signed in with no group goes on to choose")
        XCTAssertEqual(inApp().page, .closed)
        XCTAssertEqual(FirstRunFlow(route: .join, identity: false, signedIn: false).page, .join(code: ""))
        XCTAssertEqual(
            FirstRunFlow(route: nil, identity: false, signedIn: false, inviteCode: code).page, .join(code: code), "a link that opened the app lands on Join")
    }

    func testBackWalksTowardWelcomeOnANewInstallAndClosesWhenOpenedFromTheApp() {
        var flow = newInstall()
        flow.handle(.chose(.choose))
        flow.handle(.chose(.create))
        XCTAssertEqual(flow.page, .create(.church))
        flow.handle(.back)
        XCTAssertEqual(flow.page, .choose)
        flow.handle(.back)
        XCTAssertEqual(flow.page, .welcome)

        flow = inApp()
        flow.handle(.opened(.choose))
        XCTAssertEqual(flow.page, .choose)
        flow.handle(.chose(.band))
        XCTAssertEqual(flow.page, .create(.band))
        flow.handle(.back)
        XCTAssertEqual(flow.page, .closed, "Back from inside the app closes first run")
    }

    func testJustMeAsksWhatYouPlayOnANewInstallAndStartsAtOnceFromInsideTheApp() {
        var flow = newInstall()
        flow.handle(.chose(.choose))
        XCTAssertEqual(flow.handle(.justMe), [])
        XCTAssertEqual(flow.page, .instrument)
        XCTAssertEqual(flow.handle(.justMe), [.startJustMe])
        XCTAssertEqual(flow.page, .closed)

        flow = inApp()
        flow.handle(.opened(.choose))
        XCTAssertEqual(flow.handle(.justMe), [.startJustMe])
        XCTAssertEqual(flow.page, .closed)
    }

    // Fault 1: Create succeeds, loading fails, and nothing leaves first run.
    func testAGroupMadeButNotLoadedStaysOnMadeUntilItLoadsAndIsNeverATrap() {
        var flow = newInstall(signedIn: true)
        flow.handle(.chose(.create))
        flow.handle(.groupMade(group))
        flow.handle(.loadFailed)
        XCTAssertEqual(flow.page, .made(group), "the failed load keeps Try again up")
        flow.handle(.groupMade(group))
        flow.handle(.loadFailed)
        XCTAssertEqual(flow.page, .made(group))

        flow.handle(.groupLoaded)
        XCTAssertEqual(flow.page, .invite(group))
        flow.handle(.done)
        XCTAssertEqual(flow.page, .closed)
    }

    func testBackJoinAndSignedOutAllLeaveAMadeGroup() {
        var flow = newInstall(signedIn: true)
        flow.handle(.groupMade(group))
        flow.handle(.back)
        XCTAssertEqual(flow.page, .choose, "Back is not blocked")

        flow = newInstall(signedIn: true)
        flow.handle(.groupMade(group))
        flow.handle(.joined(otherGroup))
        XCTAssertEqual(flow.page, .made(group), "a join that worked elsewhere does not drop the made group's retry")
        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .welcome)
    }

    func testAnOpenGroupEndsFirstRunExceptWhileItsInviteOrRetryIsUp() {
        var flow = newInstall(signedIn: true)
        flow.handle(.joined(group))
        XCTAssertEqual(flow.page, .closed)

        flow = newInstall(signedIn: true)
        flow.handle(.groupMade(group))
        flow.handle(.groupLoaded)
        flow.handle(.joined(group))
        XCTAssertEqual(flow.page, .invite(group), "the invite stays up until Done")
    }

    /// Intent (PLS-492, Launch fixes, "First run still reads the session"): the launch refresh loads a group whose first load failed, so Try again has nothing left to load.
    func testTheLaunchRefreshOpeningTheMadeGroupMovesItsRetryToTheInvite() {
        var flow = newInstall(signedIn: true)
        flow.handle(.groupMade(group))
        flow.handle(.loadFailed)
        flow.handle(.joined(group))
        XCTAssertEqual(flow.page, .invite(group))
    }

    /// Intent (same): a person still signed in whose open group goes away on the server keeps the Create or Join page and what they typed.
    func testALateSignedOutKeepsAnOpenCreateOrJoinPage() {
        var flow = inApp()
        flow.handle(.opened(.create))
        flow.handle(.signedOut(signedIn: true))
        XCTAssertEqual(flow.page, .create(.church))
        flow.handle(.back)
        XCTAssertEqual(flow.page, .choose, "with no group to close back to, Back goes to Choose")

        flow = inApp()
        flow.handle(.inviteLink(code))
        flow.handle(.signedOut(signedIn: true))
        XCTAssertEqual(flow.page, .join(code: code))
        var back = flow
        back.handle(.back)
        XCTAssertNotEqual(back.page, .closed, "with no group to close back to, Back stays in the first-run pages")

        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .join(code: code), "with a code waiting, home is Join")
        flow = inApp()
        flow.handle(.opened(.create))
        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .welcome, "a person who is signed out has no form to keep")
    }

    /// Intent (same): Sign out here sends the flow nothing (no group was open); signing in to another account then opens its groups, or goes on to Choose from Join and keeps a Create form.
    func testSigningInAfterSignOutHereMovesOnToChooseOrOpensTheGroups() {
        var flow = newInstall(signedIn: true)
        flow.handle(.chose(.join))
        flow.handle(.signedIn(hasGroups: false))
        XCTAssertEqual(flow.page, .choose)

        flow = newInstall(signedIn: true)
        flow.handle(.chose(.create))
        flow.handle(.signedIn(hasGroups: false))
        XCTAssertEqual(flow.page, .create(.church), "the form being filled stays for an account with no group")
        flow.handle(.signedIn(hasGroups: true))
        XCTAssertEqual(flow.page, .closed, "an account with groups opens them")
    }

    // Fault 3: a Just me player taps an invite link and nothing happens.
    func testAnInviteLinkOpensJoinForAPersonAlreadyInsideTheApp() {
        var flow = inApp()
        flow.handle(.inviteLink(code))
        XCTAssertEqual(flow.page, .join(code: code))
        flow.handle(.joined(group))
        XCTAssertEqual(flow.page, .closed)
        XCTAssertNil(flow.waitingCode)
    }

    // Fault 4: a second link while Join is open leaves the old code in the field.
    func testASecondInviteLinkReplacesTheCodeOnJoin() {
        var flow = newInstall()
        flow.handle(.inviteLink("AAA-AAA"))
        flow.handle(.inviteLink("BBB-BBB"))
        XCTAssertEqual(flow.page, .join(code: "BBB-BBB"))
    }

    func testALinkTappedWhileCreatingOrOnTheInviteWaitsForDone() {
        var flow = newInstall(signedIn: true)
        flow.handle(.chose(.create))
        flow.handle(.inviteLink(code))
        XCTAssertEqual(flow.page, .create(.church), "a form being filled is not taken over")
        flow.handle(.groupMade(group))
        flow.handle(.groupLoaded)
        flow.handle(.done)
        XCTAssertEqual(flow.page, .join(code: code), "Done then opens Join with the waiting code")
    }

    // Fault 5: Back from Join never clears the code, so a later first run opens Join with it.
    func testBackFromJoinForgetsTheCodeSoASignOutLaterStartsAtWelcome() {
        var flow = newInstall()
        flow.handle(.inviteLink(code))
        flow.handle(.back)
        XCTAssertNil(flow.waitingCode)
        XCTAssertEqual(flow.page, .welcome)
        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .welcome, "no old code brings Join back")

        flow = inApp()
        flow.handle(.inviteLink(code))
        flow.handle(.back)
        XCTAssertEqual(flow.page, .closed)
        XCTAssertNil(flow.waitingCode)
    }

    func testSigningOutStartsFirstRunOverAndAWaitingLinkStillOpensJoin() {
        var flow = inApp()
        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .welcome)
        XCTAssertEqual(flow.entry, .newInstall)
        flow.handle(.inviteLink(code))
        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .join(code: code), "a code that was never left stays")
    }

    // Fault 5, every other way out: a code is never kept once first run closes, so a later sign-out starts at Welcome.
    func testAJustMePlayerWhoCameByALinkLaterSignsOutToWelcome() {
        var flow = newInstall()
        flow.handle(.inviteLink(code))
        flow.handle(.signedIn(hasGroups: false))
        XCTAssertEqual(flow.page, .choose)
        flow.handle(.justMe)
        XCTAssertEqual(flow.page, .instrument)
        XCTAssertEqual(flow.handle(.justMe), [.startJustMe])
        XCTAssertEqual(flow.page, .closed)
        XCTAssertNil(flow.waitingCode)
        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .welcome, "the old link's code does not bring Join back")

        flow = inApp()
        flow.handle(.inviteLink(code))
        flow.handle(.chose(.choose))
        flow.handle(.back)
        XCTAssertEqual(flow.page, .closed, "Back from Choose opened from the app closes it")
        flow.handle(.signedOut(signedIn: false))
        XCTAssertEqual(flow.page, .welcome)
    }

    func testSigningOutOrDeletingTheAccountPartWayThroughANewInstallReturnsToWelcome() {
        for pages in [[FirstRunFlow.Event](), [.chose(.create)], [.chose(.join)], [.chose(.create), .groupMade(group), .loadFailed]] {
            var flow = newInstall()
            flow.handle(.signedIn(hasGroups: false))
            for page in pages { flow.handle(page) }
            XCTAssertNotEqual(flow.page, .welcome)
            flow.handle(.signedOut(signedIn: false))
            XCTAssertEqual(flow.page, .welcome, "no signed-out person is left on \(pages)")
        }
    }

    func testAPersonStillSignedInWhoseLastGroupWentAwayLandsOnChoose() {
        var flow = inApp()
        flow.handle(.signedOut(signedIn: true))
        XCTAssertEqual(flow.page, .choose, "no Sign in button for a person who is signed in")
        flow.handle(.back)
        XCTAssertEqual(flow.page, .welcome)
    }

    func testSigningInFindsGroupsOrGoesOnToChoose() {
        var flow = newInstall()
        flow.handle(.signedIn(hasGroups: false))
        XCTAssertEqual(flow.page, .choose)
        flow.handle(.signedIn(hasGroups: true))
        XCTAssertEqual(flow.page, .closed)

        flow = newInstall()
        flow.handle(.chose(.create))
        flow.handle(.signedIn(hasGroups: false))
        XCTAssertEqual(flow.page, .create(.church), "signing in to create stays on the form")
        flow.handle(.signedIn(hasGroups: true))
        XCTAssertEqual(flow.page, .closed, "groups found on sign-in open, nothing is created")
    }
}
