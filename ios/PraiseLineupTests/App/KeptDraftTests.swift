// `KeptDraftTests` (work on a song that no library can take when the server ends the sign-in: the question says so and offers no Save; work in
// Combine whose group is lost keeps the names of its sections; an account deletion or a linked sign-in refused as the sign-in ended says so
// before the work is asked about; and work whose page closed is on the page again when the person opens it, for a form, a note, Edit chart, the text editor and
// an import review)

import Domain
import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (the owner's approved ruling of December 2026: "What someone types stays when its page closes for any reason. A draft stays until
/// they save or discard it"), in the app's own root view. What becomes of each page's work at each change is `OpenWorkTableTests`.
@MainActor
final class KeptDraftTests: XCTestCase {
    private let typed = OpenWorkTableTests.typed
    private let cannotSave = "you cannot add songs to its group"

    // MARK: Work no library can take

    /// Intent: "the Save your changes question never offers a Save that saves nothing: it says the words cannot be saved in the group".
    func testTextNoLibraryCanTakeIsNeverOfferedASave() async throws {
        try await inApp { app in
            app.nav.send(.tab(.library))
            app.nav.send(.libraryOpened(.songEditor(WholeApp.song), onTop: true))
            try await app.type(typed, in: "John Newton")
            try await loseTheSong(app)
        }
    }

    func testAChartNoLibraryCanTakeIsNeverOfferedASave() async throws {
        try await inApp(SongLaunch(songID: WholeApp.song, edit: "all")) { app in
            app.nav.send(.tab(.library))
            app.nav.send(.libraryOpened(.song(WholeApp.song), onTop: true))
            try await app.act("Edit chord")
            try await app.press("Remove chord")
            try await loseTheSong(app)
        }
    }

    /// The song is removed, the person no longer leads the group, and then the server ends their sign-in.
    private func loseTheSong(_ app: WholeApp) async throws {
        try await app.rest()
        app.store.mutate {
            $0.customSongs.removeAll { $0.id == WholeApp.song }
            $0.account?.church?.role = .member
        }
        try await app.rest()
        app.account.signOut()
        try await app.wait("the question") { app.shows("Discard changes") }
        XCTAssertTrue(app.shows(cannotSave), "it says why. On screen: \(app.labels)")
        XCTAssertFalse(app.labels.contains("Save"), "it offers no Save. On screen: \(app.labels)")
    }

    /// Intent (the same ruling): the order a person made in Combine still says what it is made of once its group is lost.
    func testCombineStillNamesItsSectionsOnceItsGroupIsLost() async throws {
        try await inApp { app in
            app.nav.send(.tab(.library))
            app.nav.send(.libraryOpened(.combine(.group(WholeApp.church)), onTop: true))
            try await app.type(typed)
            try await app.rest()
            let sections = app.labels.filter { $0.hasPrefix("Remove ") }
            XCTAssertEqual(sections.count, 4, "On screen: \(app.labels)")
            app.store.reconcileGroups([])
            try await app.wait("the reason it cannot be saved") { app.shows("can't be saved") }
            try await app.rest()
            XCTAssertEqual(app.labels.filter { $0.hasPrefix("Remove ") }, sections, "On screen: \(app.labels)")
        }
    }

    // MARK: A deletion or a link the server refused

    /// Intent: "When Delete my account fails because the server has already ended the sign-in, the person is told ... that the account was not
    /// deleted". The refusal signs the person out, so Settings is gone; unsaved work in the Library is asked about once they have read it.
    func testADeletionRefusedAsTheSignInEndedSaysSoBeforeTheWorkIsAskedAbout() async throws {
        try await inApp { app in
            SyncStub.routes["DELETE me"] = { _ in (401, #"{"error":true,"reason":"Unauthorized","code":"signedOut"}"#) }
            app.nav.send(.tab(.library))
            app.nav.send(.libraryOpened(.songEditor(WholeApp.song), onTop: true))
            try await app.type(typed, in: "John Newton")
            app.nav.send(.section(.settings))
            try await app.press("Delete my account")
            try await app.press("Delete and erase this")
            try await app.wait("the reason") { app.shows("Could not delete your account") }
            try await app.rest()
            XCTAssertTrue(app.shows("Your sign-in has ended"), "On screen: \(app.labels)")
            XCTAssertFalse(app.shows("Save your changes?"), "On screen: \(app.labels)")
            try await app.press("OK")
            try await app.wait("the question about the work") { app.shows("Save your changes?") }
            XCTAssertFalse(app.shows("Could not delete your account"), "On screen: \(app.labels)")
        }
    }

    /// Intent: "linking a sign-in that is refused because the sign-in has ended shows a message instead of nothing", in the same order.
    func testALinkRefusedAsTheSignInEndedSaysSoBeforeTheWorkIsAskedAbout() async throws {
        let testSignIn = SignInRequest.testSignIn
        SignInRequest.testSignIn = (id: "other", name: nil)
        defer { SignInRequest.testSignIn = testSignIn }
        try await inApp { app in
            SyncStub.routes["POST me/links/test"] = { _ in (401, #"{"error":true,"reason":"Unauthorized","code":"signedOut"}"#) }
            app.nav.send(.tab(.library))
            app.nav.send(.libraryOpened(.songEditor(WholeApp.song), onTop: true))
            try await app.type(typed, in: "John Newton")
            app.nav.send(.section(.settings))
            try await app.press("Link Google sign-in")
            try await app.wait("the reason") { app.shows("Could not link the sign-in") }
            try await app.rest()
            XCTAssertTrue(app.shows("Your sign-in has ended"), "On screen: \(app.labels)")
            XCTAssertFalse(app.shows("Save your changes?"), "On screen: \(app.labels)")
            try await app.press("OK")
            try await app.wait("the question about the work") { app.shows("Save your changes?") }
            XCTAssertFalse(app.shows("Could not link the sign-in"), "On screen: \(app.labels)")
        }
    }

    // MARK: A page that closed, opened again

    func testAPostPutAwayInAnotherGroupIsThereInItsOwn() async throws {
        try await inApp { app in
            try await self.openThePost(app)
            try await app.type(typed)
            app.push.opened = .reports(team: WholeApp.bandTeam)
            try await app.wait("the reason it cannot be posted") { app.shows("can't be saved") }
            try await app.press("Close")
            try await app.wait("the form's end") { !app.shows(typed) }
            app.store.open(group: WholeApp.church)
            try await self.openThePost(app)
            XCTAssertTrue(app.shows(typed), "On screen: \(app.labels)")
        }
    }

    func testALineNoteIsThereOnItsLine() async throws {
        try await reopened { app in
            app.nav.send(.libraryOpened(.song(WholeApp.song), onTop: true))
            try await app.arrive { try await app.act("Add a note to this line") }
        } work: {
            try await $0.type(self.typed)
        }
    }

    func testTheTextEditorIsThereWithItsWords() async throws {
        try await reopened { app in
            app.nav.send(.libraryOpened(.songEditor(WholeApp.song), onTop: true))
        } work: {
            try await $0.type(self.typed, in: "John Newton")
        }
    }

    func testAnImportReviewIsThereBehindItsBar() async throws {
        let read = ImportReview(
            songs: [ImportSong(song: Song(id: "read", title: typed, artist: "", key: "D", time: "4/4", bpm: 70, chordPro: "[D]La"), files: ["a.pdf"])],
            fileCount: 1)
        try await inApp { app in
            app.nav.send(.tab(.library))
            app.nav.send(.libraryOpened(.importReview(read, .group(WholeApp.church)), onTop: true))
            try await app.wait("the review") { app.shows(typed) }
            try await app.rest()
            app.nav.send(.libraryStack([]))
            try await app.wait("the import's bar") { app.shows("Your import is ready to review") }
            try await app.press("Review")
            try await app.wait("the review again") { app.shows(typed) }
        }
    }

    func testEditChartIsThereWithItsChange() async throws {
        try await inApp(SongLaunch(songID: WholeApp.song, edit: "all")) { app in
            app.nav.send(.tab(.library))
            app.nav.send(.libraryOpened(.song(WholeApp.song), onTop: true))
            try await app.act("Edit chord")
            try await app.press("Remove chord")
            try await app.wait("a change to save") { app.shows("Edit as text") && !app.shows("No changes") }
            try await app.rest()
            app.nav.send(.libraryStack([]))
            try await app.wait("the page's end") { !app.shows("Edit as text") }
            app.nav.send(.libraryOpened(.song(WholeApp.song), onTop: true))
            try await app.wait("Edit chart") { app.shows("Edit as text") }
            try await app.rest()
            XCTAssertFalse(app.shows("No changes"), "On screen: \(app.labels)")
        }
    }

    private func openThePost(_ app: WholeApp) async throws {
        app.nav.send(.tab(.team))
        app.nav.send(.groupPage(true))
        try await app.open(panel: "NewPostSheet")
    }

    /// Opens a page in the Library, does the work, closes the page as a swipe back does, and opens it again.
    private func reopened(_ open: @escaping (WholeApp) async throws -> Void, work: @escaping (WholeApp) async throws -> Void) async throws {
        try await inApp { app in
            app.nav.send(.tab(.library))
            try await open(app)
            try await work(app)
            try await app.rest()
            app.nav.send(.libraryStack([]))
            try await app.wait("the page's end") { !app.shows(typed) }
            try await app.rest()
            try await open(app)
            try? await app.wait("the words again") { app.shows(typed) }
            XCTAssertTrue(app.shows(typed), "On screen: \(app.labels)")
        }
    }

    private func inApp(_ launch: SongLaunch = SongLaunch(), _ body: (WholeApp) async throws -> Void) async throws {
        try SlowTests.pages.skipUnlessAsked()
        let app = try WholeApp(launch: launch)
        do { try await body(app) } catch { XCTFail("\(error)") }
        try await app.close()
    }
}
