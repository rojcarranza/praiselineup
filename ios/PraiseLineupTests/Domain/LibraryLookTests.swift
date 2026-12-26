// the look of Mine, the catalog and the Songbook: saved, sent, kept without a connection, cleared, and drawn

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1270, the owner's answers): every library can wear its own icon and colour, nine colours or any other, kept
/// "with your account, on every device you sign in to"; a pick applies at once, waits while there is no connection and is sent later; signed
/// out it stays on this device until the sign-in; Start over and Delete my account clear the looks. The orders of events are searched in
/// `LibraryLooksTests` (Domain); here the account and the store run them. Server answers are canned in the shape of the real one.
@MainActor
final class LibraryLookTests: XCTestCase {
    private var dir: URL!
    private let anna = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let dove = GroupLook(icon: .dove, color: .violet)
    private let peach = GroupLook(icon: .books, color: .custom(CustomLookColor(hex: "#ff7043")!))

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-library-look-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func phone(token: String? = nil) -> (AccountModel, Store) {
        let store = Store(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: token), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store)
    }

    private func signedInPhone() -> (AccountModel, Store) {
        let (account, store) = phone(token: "tok")
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(uuidString: anna)!, displayName: "Anna", ageConfirmed16: true)))
        return (account, store)
    }

    private func user(_ looks: String) -> String { #"{"ageConfirmed16":true,"displayName":"Anna","id":"\#(anna)","libraryLooks":\#(looks)}"# }

    private func sentBody(_ route: String) -> [String: String]? {
        StubServer.bodies[route].flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] }
    }

    // MARK: With the account

    func testAPickShowsAtOnceAndGoesToTheAccountWithAnyColour() async {
        StubServer.routes = ["PUT me/library-looks/mine": (200, user(##"[{"library":"mine","icon":"books","color":"#ff7043"}]"##))]
        let (account, store) = signedInPhone()
        await account.setLibraryLook(peach, for: .mine)
        XCTAssertEqual(store.mark(of: .mine), .group(peach))
        XCTAssertEqual(sentBody("PUT me/library-looks/mine"), ["icon": "books", "color": "#ff7043"])
        XCTAssertNil(store.libraryLooks.next(for: UUID(uuidString: anna)!), "the server has it")
        XCTAssertEqual(Store(directory: dir).mark(of: .mine), .group(peach), "and it is there after a relaunch")
    }

    func testTheOriginalLookIsAskedForAsNoLook() async {
        let originals: [(LookLibrary, PLLibraryMark.Drawing)] = [
            (.mine, .icon("user", .secondary)), (.catalog, .icon("book-open", .night)), (.songbook, .icon("file-music", .sky)),
        ]
        for (library, original) in originals {
            let path = "me/library-looks/\(library.rawValue)"
            StubServer.reset()
            StubServer.routes = ["PUT \(path)": (200, user("[]")), "DELETE \(path)": (204, "")]
            let (account, store) = signedInPhone()
            await account.setLibraryLook(dove, for: library)
            XCTAssertEqual(store.mark(of: library), .group(dove))
            await account.setLibraryLook(nil, for: library)
            XCTAssertEqual(StubServer.log, ["PUT \(path)", "DELETE \(path)"])
            XCTAssertEqual(store.mark(of: library), original)
        }
    }

    func testAPickMadeWithNoConnectionStaysThroughARelaunchAndIsSentAtTheNextOpening() async {
        StubServer.failsOffline = true
        var (account, store) = signedInPhone()
        await account.setLibraryLook(dove, for: .mine)
        XCTAssertEqual(store.mark(of: .mine), .group(dove))

        StubServer.failsOffline = false
        StubServer.routes = ["GET me": (200, user(#"[{"library":"mine","icon":"folder","color":"gold"}]"#)), "GET churches": (200, "[]")]
        (account, store) = phone(token: "tok")
        await account.restore()
        XCTAssertEqual(store.mark(of: .mine), .group(dove), "the account's older look does not replace a pick the server has not taken")
        StubServer.routes["PUT me/library-looks/mine"] = (200, user("[]"))
        await account.restore()
        XCTAssertEqual(sentBody("PUT me/library-looks/mine"), ["icon": "dove", "color": "violet"])
        StubServer.routes["GET me"] = (200, user(#"[{"library":"mine","icon":"star","color":"teal"}]"#))
        await account.restore()
        XCTAssertEqual(store.mark(of: .mine), .group(GroupLook(icon: .star, color: .teal)), "after that, a pick made on another device arrives")
    }

    func testAnAccountAnswerAskedForBeforeThePickDoesNotReplaceIt() async {
        StubServer.routes = [
            "GET me": (200, user(#"[{"library":"mine","icon":"folder","color":"gold"}]"#)), "GET churches": (200, "[]"),
            "PUT me/library-looks/mine": (200, user("[]")),
        ]
        let (account, store) = signedInPhone()
        StubServer.hold("GET me")
        let opening = Task { await account.restore() }
        await StubServer.waitUntilHeld("GET me")
        await account.setLibraryLook(dove, for: .mine)
        StubServer.release("GET me")
        await opening.value
        XCTAssertEqual(store.mark(of: .mine), .group(dove))
    }

    func testAPickMadeWhileAnotherIsOnItsWayIsSentAfterIt() async {
        StubServer.routes = ["PUT me/library-looks/mine": (200, user("[]"))]
        let (account, store) = signedInPhone()
        StubServer.hold("PUT me/library-looks/mine")
        let first = Task { await account.setLibraryLook(dove, for: .mine) }
        await StubServer.waitUntilHeld("PUT me/library-looks/mine")
        await account.setLibraryLook(peach, for: .mine)
        StubServer.release("PUT me/library-looks/mine")
        await first.value
        XCTAssertEqual(StubServer.log.count, 2)
        XCTAssertEqual(sentBody("PUT me/library-looks/mine"), ["icon": "books", "color": "#ff7043"], "the last pick is the last one sent")
        XCTAssertEqual(store.mark(of: .mine), .group(peach))
    }

    func testAPickTheServerRefusesHoldsUpNoOtherLibrary() async {
        StubServer.routes = [
            "PUT me/library-looks/mine": (400, #"{"reason":"That icon is not one of ours."}"#), "PUT me/library-looks/songbook": (200, user("[]")),
        ]
        let (account, store) = signedInPhone()
        await account.setLibraryLook(dove, for: .mine)
        await account.setLibraryLook(peach, for: .songbook)
        XCTAssertEqual(sentBody("PUT me/library-looks/songbook"), ["icon": "books", "color": "#ff7043"])
        XCTAssertEqual(store.mark(of: .mine), .group(dove), "it stays on this device")
    }

    // MARK: Signed out, and leaving

    func testAPickMadeSignedOutGoesToTheAccountAtTheSignInOnlyWhereTheAccountHasNone() async {
        StubServer.routes = [
            "POST auth/test": (200, #"{"token":"tok","user":\#(user(#"[{"library":"songbook","icon":"star","color":"teal"}]"#))}"#),
            "GET churches": (200, "[]"), "PUT me/library-looks/mine": (200, user("[]")),
        ]
        let (account, store) = phone()
        store.startJustMe()
        await account.setLibraryLook(dove, for: .mine)
        await account.setLibraryLook(peach, for: .songbook)
        XCTAssertEqual(StubServer.log, [], "signed out, nothing is sent")
        await account.signInForTest(id: "anna", name: "Anna")
        XCTAssertEqual(sentBody("PUT me/library-looks/mine"), ["icon": "dove", "color": "violet"])
        XCTAssertFalse(StubServer.log.contains("PUT me/library-looks/songbook"))
        XCTAssertEqual(store.mark(of: .songbook), .group(GroupLook(icon: .star, color: .teal)))
    }

    /// The Songbook switch's own request can take 20 seconds at a sign-in; the app may be closed in that time.
    func testAPickMadeSignedOutIsSentAlsoWhenTheAppIsClosedWhileTheSignInWaits() async {
        StubServer.routes = [
            "POST auth/test": (200, #"{"token":"tok","user":\#(user("[]"))}"#), "PATCH me": (200, user("[]")), "GET me": (200, user("[]")),
            "GET churches": (200, "[]"), "PUT me/library-looks/mine": (200, user("[]")),
        ]
        var (account, store) = phone()
        store.startJustMe()
        store.setShowStarterSongs(false)
        await account.setLibraryLook(dove, for: .mine)
        StubServer.hold("PATCH me")
        let signingIn = Task { [account] in await account.signInForTest(id: "anna", name: "Anna") }
        await StubServer.waitUntilHeld("PATCH me")
        StubServer.stopHolding("PATCH me")

        (account, store) = phone(token: "tok")
        await account.restore()
        XCTAssertEqual(sentBody("PUT me/library-looks/mine"), ["icon": "dove", "color": "violet"])
        XCTAssertEqual(store.mark(of: .mine), .group(dove))
        StubServer.release("PATCH me")
        await signingIn.value
    }

    func testAnAccountDeletedWhileTheAppOpensLeavesNoLook() async {
        for leaving in [LeaveChoice.keepSongs, .erase] {
            StubServer.reset()
            StubServer.routes = [
                "GET me": (200, user(#"[{"library":"mine","icon":"folder","color":"gold"}]"#)), "GET churches": (200, "[]"),
                "PATCH me": (200, user("[]")), "DELETE me": (204, ""),
            ]
            let (account, store) = signedInPhone()
            store.setShowStarterSongs(false)
            StubServer.hold("PATCH me")
            let opening = Task { await account.restore() }
            await StubServer.waitUntilHeld("PATCH me")
            let deleted = await account.deleteAccount(leaving)
            XCTAssertTrue(deleted)
            StubServer.release("PATCH me")
            await opening.value
            XCTAssertEqual(store.mark(of: .mine), .icon("user", .secondary), "\(leaving): the deleted account's look came back")
        }
    }

    func testStartOverAndDeleteMyAccountClearTheLooksAndSigningOutKeepsThem() async {
        for leaving in [LeaveChoice.keepSongs, .erase] {
            StubServer.routes = ["PUT me/library-looks/mine": (200, user("[]")), "DELETE me": (204, "")]
            let (account, store) = signedInPhone()
            await account.setLibraryLook(dove, for: .mine)
            let deleted = await account.deleteAccount(leaving)
            XCTAssertTrue(deleted)
            XCTAssertEqual(store.mark(of: .mine), .icon("user", .secondary), "\(leaving)")
        }
        let (account, store) = signedInPhone()
        await account.setLibraryLook(dove, for: .mine)
        await account.signOut(.keepSongs)
        XCTAssertEqual(store.mark(of: .mine), .group(dove))
        store.wipe()
        XCTAssertEqual(store.mark(of: .mine), .icon("user", .secondary), "Start over")
    }

    // MARK: What the sheet and the lists read

    func testTheSheetNamesTheOtherLibrariesThatWearAColour() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let groups = store.groups
        store.applyLook(GroupLook(icon: .house, color: .violet), to: groups[0].id)
        store.applyLook(peach, to: groups[1].id)
        store.pickLibraryLook(dove, for: .mine)
        XCTAssertEqual(store.names(wearing: .named(.violet), besides: .library(.songbook)), [groups[0].church.name, store.libraryName])
        XCTAssertEqual(store.names(wearing: .named(.violet), besides: .library(.mine)), [groups[0].church.name], "never the one being changed")
        XCTAssertEqual(store.names(wearing: .named(.sky), besides: .library(.mine)), ["Songbook"], "a library in its original look counts")
        XCTAssertEqual(store.look(of: groups[1].id), peach, "a group wears any colour too")
    }

    /// The approved plan: "Two libraries may wear the same color. The sheet says which library already wears it."
    func testTheLineUnderTheColoursNamesTheWearersAndExplainsTheShiftOnlyForAColourSomeonePicked() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let shift = "The app darkens or lightens your color so the icon stays readable."
        let catalog = LookTarget.library(.catalog)
        XCTAssertEqual(store.colorNote(for: store.sheetLook(of: catalog).color, of: catalog), "No other library wears this color.", "nobody picked it")
        XCTAssertEqual(store.colorNote(for: peach.color, of: catalog), shift)
        store.pickLibraryLook(peach, for: .songbook)
        XCTAssertEqual(store.colorNote(for: peach.color, of: catalog), "Songbook wears this color too. " + shift)
        let band = store.groups[1]
        store.applyLook(peach, to: band.id)
        XCTAssertEqual(store.colorNote(for: peach.color, of: .library(.mine)), "\(band.church.name) and Songbook wear this color too. " + shift)
        XCTAssertEqual(store.colorNote(for: .named(.sky), of: .library(.songbook)), "No other library wears this color.")
    }

    func testEveryLibraryShowsItsPickedLookElseItsOriginalMark() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        func mark(_ kind: LibraryEntry.Kind) -> PLLibraryMark.Drawing? { store.libraryEntries.first { $0.kind == kind }?.mark(in: store).drawing }
        XCTAssertEqual(mark(.mine), .icon("user", .secondary))
        XCTAssertEqual(mark(.songbook), .icon("file-music", .sky))
        store.pickLibraryLook(peach, for: .songbook)
        XCTAssertEqual(mark(.songbook), .group(peach))
        XCTAssertEqual(mark(.mine), .icon("user", .secondary))
    }

    /// The share panel runs without the store, so the app hands it the look by its keys.
    func testTheSharePanelIsToldTheLooksOfTheirOwnSongsAndTheirGroups() throws {
        let store = Store(directory: dir)
        store.seedTwoGroups(repro: "leads")
        XCTAssertNil(SharedSongsSnapshot.make(from: store).libraryLook, "the original look")
        store.pickLibraryLook(peach, for: .mine)
        let led = try XCTUnwrap(store.groupsToAddTo.first)
        store.applyLook(peach, to: led.id)
        let snapshot = SharedSongsSnapshot.make(from: store)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try snapshot.write(in: dir)
        let read = try XCTUnwrap(AddToSnapshot.read(in: dir))
        XCTAssertEqual(read.libraryLook, LibraryLookKeys(library: "mine", icon: "books", color: "#ff7043"))
        XCTAssertEqual(read.groups.first { $0.id == led.id }?.color, "#ff7043")
    }
}
