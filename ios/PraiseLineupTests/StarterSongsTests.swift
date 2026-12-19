import XCTest

@testable import PraiseLineup

/// Intent (PLS-21, the captain's words): "remove all the starter songs ... have a way to feature toggle the starter ... so i have
/// option to include it or not in my library ... toggle off by default", and the captain's answer that the switch follows the sign-in.
@MainActor
final class StarterSongsTests: XCTestCase {
    private var dir: URL!
    private let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let starterIDs = SampleChurch.allStarters.map(\.id)

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-starter-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func model(token: String? = nil) -> (AccountModel, ChurchStore) {
        let store = ChurchStore(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: token), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store)
    }

    private func user(_ on: Bool?) -> String {
        #"{"ageConfirmed16":true,"displayName":"Anna","id":"\#(userID)"\#(on.map { #","showStarterSongs":\#($0)"# } ?? "")}"#
    }

    func testAFreshInstallHidesEveryStarterSongFromEveryList() {
        let store = ChurchStore(directory: dir)
        XCTAssertFalse(store.showStarterSongs)
        XCTAssertTrue(store.songs.isEmpty)
    }

    /// PLS-445, the captain's words: "lets remove the old starter song in our list", pointing at Holy, Holy, Holy, Come Thou Fount and
    /// Be Thou My Vision. The eight first starter songs leave the Library and every list that offers songs; the starter library of
    /// PLS-347 is what the switch lists. A setlist saved with one of them before the update still plays it after a relaunch.
    func testTheOldStarterSongsAreInNoListButASetlistThatUsesOneStillPlaysIt() throws {
        let old = Set(SampleChurch.songs.map(\.id))
        let kept = try XCTUnwrap(StarterLibrary.songs.first)
        let store = ChurchStore(directory: dir)
        store.startJustMe(starterSongs: true)
        store.saveSetlist(PersonalSetlist(name: "Sunday at home", songIDs: ["grace", "wayfaring", kept.id]))
        store.setReady(true, for: "grace")

        let again = ChurchStore(directory: dir)
        XCTAssertEqual(again.songs.map(\.id), StarterLibrary.songs.map(\.id), "the Library lists the starter library and nothing else, in its order")
        XCTAssertTrue(again.librarySongs.allSatisfy { !old.contains($0.song.id) }, "no old starter song is listed")
        XCTAssertEqual(again.stageSongs(on: nil).map(\.id), ["grace", "wayfaring", kept.id], "the setlist still plays every song it had")
        XCTAssertEqual(again.song("grace")?.chordPro, SampleChurch.songs.first { $0.id == "grace" }?.chordPro, "with its chart")
        XCTAssertTrue(again.isReady("grace"), "and its ready mark")
    }

    /// PLS-435, the captain's words: "there's no songs so let's all disabled the starter by default now", answered "Turn them on for everyone new".
    /// A start that asks for the Songbook (`starterSongs: true`, as tests and pictures do) lists all of it; a plain new start lists no songs
    /// (PLS-1074, `FirstSongsTests`).
    func testChoosingJustMeTurnsTheStarterSongsOnAndListsAllOfThem() {
        let store = ChurchStore(directory: dir)
        store.startJustMe(starterSongs: true)
        XCTAssertTrue(store.showStarterSongs)
        XCTAssertEqual(Set(store.songs.map(\.id)), Set(starterIDs))
        XCTAssertTrue(ChurchStore(directory: dir).showStarterSongs, "and after a relaunch")
        store.setShowStarterSongs(false)
        XCTAssertTrue(store.songs.isEmpty, "turning the switch off hides them as before")
    }

    func testAnInstallWhoseSwitchIsAlreadySetKeepsItAtJustMe() {
        let store = ChurchStore(directory: dir)
        store.setShowStarterSongs(false)
        store.startJustMe()
        XCTAssertFalse(store.showStarterSongs, "an off that was chosen stays off")
    }

    func testLaunchStartsKeepTheirListsAsTheyWere() {
        let store = ChurchStore(directory: dir)
        store.startJustMe(starterSongs: false)
        XCTAssertTrue(store.songs.isEmpty)
    }

    private func stubSignIn(_ on: Bool?) {
        StubServer.routes = ["POST auth/test": (200, #"{"user":\#(user(on)),"token":"tok"}"#), "PATCH me": (200, user(true)), "GET churches": (200, "[]")]
    }

    /// The device's switch at a Just me player's sign-in goes to the account, so the songs do not vanish when the server's value is off.
    func testAJustMePlayersSwitchWinsAtTheirSignIn() async {
        stubSignIn(false)
        let (account, store) = model()
        store.startJustMe(starterSongs: true)
        await account.signInForTest(id: "anna", name: "Anna")
        XCTAssertNotNil(account.snapshot, "the sign-in went through")
        XCTAssertTrue(store.showStarterSongs, "the server's off does not replace it")
        XCTAssertEqual(try? JSONSerialization.jsonObject(with: StubServer.bodies["PATCH me"] ?? Data()) as? [String: Bool], ["showStarterSongs": true])
        XCTAssertFalse(store.starterSongsUnsent)
    }

    func testAFreshAccountTakesTheServersSwitchAtSignIn() async {
        stubSignIn(true)
        let (account, store) = model()
        await account.signInForTest(id: "anna", name: "Anna")
        XCTAssertNotNil(account.snapshot, "the sign-in went through")
        XCTAssertTrue(store.showStarterSongs, "a new band or church account the server starts on shows the songs")
        XCTAssertFalse(StubServer.log.contains("PATCH me"), "no value was ever set here, so there is nothing to carry")
    }

    func testSwitchingOnListsThemAndStageAndSetlistsFindThemEitherWay() {
        let store = ChurchStore(directory: dir)
        store.startJustMe()
        store.saveSetlist(PersonalSetlist(name: "x", songIDs: ["river-pray", "grace"]))
        XCTAssertEqual(store.stageSongs(on: nil).map(\.id), ["river-pray", "grace"], "a setlist still plays a hidden starter song")
        XCTAssertNotNil(store.song("holy"), "a Sunday finds a hidden starter song by id")
        XCTAssertNotNil(store.song("mighty-fortress"), "and so does a song of the larger starter library")
        XCTAssertFalse(store.lineup.isEmpty, "the sample Sunday keeps its lineup")
        store.setShowStarterSongs(true)
        XCTAssertEqual(Set(store.songs.map(\.id)), Set(starterIDs))
        store.setShowStarterSongs(false)
        XCTAssertTrue(store.songs.isEmpty)
    }

    func testOwnAndChurchSongsStayWhileStarterSongsAreHidden() {
        let store = ChurchStore(directory: dir)
        store.add(Song(id: "mine", title: "Mine", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La"))
        XCTAssertEqual(store.songs.map(\.id), ["mine"])
    }

    /// An edit to a starter song made while signed out is the song every page then opens: the bundled one does not hide it.
    func testAStarterEditedWhileSignedOutOpensAsEdited() throws {
        let store = ChurchStore(directory: dir)
        var abide = try XCTUnwrap(store.song("abide"))
        XCTAssertFalse(abide.chordPro.contains("{x_beats: 2 4 4}"))
        abide.chordPro = "{x_beats: 2 4 4}\n" + abide.chordPro
        XCTAssertTrue(store.add(abide))
        XCTAssertEqual(store.song("abide")?.chordPro, abide.chordPro)
        XCTAssertEqual(ChurchStore(directory: dir).song("abide")?.chordPro, abide.chordPro, "and after a relaunch")
        store.setShowStarterSongs(true)
        XCTAssertEqual(store.songs.filter { $0.id == "abide" }.count, 1, "the list shows it once")
    }

    func testTheSettingSurvivesARelaunch() {
        let store = ChurchStore(directory: dir)
        store.setShowStarterSongs(true)
        XCTAssertTrue(ChurchStore(directory: dir).showStarterSongs)
    }

    func testSignedInTheSwitchGoesToTheServerAndAnotherDeviceFollowsIt() async {
        StubServer.routes = ["PATCH me": (200, user(true)), "GET me": (200, user(true)), "GET churches": (200, "[]")]
        let (account, store) = model(token: "tok")
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(uuidString: userID)!, displayName: "Anna", ageConfirmed16: true)))
        await account.setStarterSongs(true)
        XCTAssertTrue(store.showStarterSongs)
        XCTAssertEqual(StubServer.log.filter { $0 == "PATCH me" }.count, 1)
        XCTAssertEqual(try? JSONSerialization.jsonObject(with: StubServer.bodies["PATCH me"] ?? Data()) as? [String: Bool], ["showStarterSongs": true])
        XCTAssertFalse(store.starterSongsUnsent)

        // A second device that never turned it on signs in as the same person and restores.
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("pl-starter-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: other) }
        let secondStore = ChurchStore(directory: other)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let second = AccountModel(
            store: secondStore, storage: MemorySessionStorage(token: "tok"), baseURL: URL(string: "https://pe.test")!,
            session: URLSession(configuration: config))
        secondStore.setAccount(AccountSnapshot(user: UserDTO(id: UUID(uuidString: userID)!, displayName: "Anna", ageConfirmed16: true)))
        XCTAssertFalse(secondStore.showStarterSongs)
        await second.restore()
        XCTAssertTrue(secondStore.showStarterSongs, "the second device follows the account")

        // And turning it off on the second device reaches the first.
        StubServer.routes["PATCH me"] = (200, user(false))
        StubServer.routes["GET me"] = (200, user(false))
        await second.setStarterSongs(false)
        await account.restore()
        XCTAssertFalse(store.showStarterSongs)
    }

    func testAChangeThatCouldNotBeSentIsKeptAndSentOnTheNextRestore() async {
        StubServer.routes = ["GET me": (200, user(false)), "GET churches": (200, "[]")]
        let (account, store) = model(token: "tok")
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(uuidString: userID)!, displayName: "Anna", ageConfirmed16: true)))
        await account.setStarterSongs(true)  // no PATCH route: the server is unreachable
        XCTAssertTrue(store.showStarterSongs)
        XCTAssertTrue(store.starterSongsUnsent)
        await account.restore()
        XCTAssertTrue(store.showStarterSongs, "the server's old answer does not overwrite a change it has not heard")
        StubServer.routes["PATCH me"] = (200, user(true))
        await account.restore()
        XCTAssertTrue(StubServer.log.contains("PATCH me"))
        XCTAssertFalse(store.starterSongsUnsent)
    }

    /// Library fixes (PLS-492 starter-switch-stale-send): flip off, then on; the server's answer for the earlier flip must not clear the unsent mark.
    func testAnAnswerForAnEarlierFlipLeavesTheLastFlipUnsent() {
        let store = ChurchStore(directory: dir)
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(uuidString: userID)!, displayName: "Anna", ageConfirmed16: true)))
        store.setShowStarterSongs(false)
        store.setShowStarterSongs(true)
        store.starterSongsSent(false)
        XCTAssertTrue(store.starterSongsUnsent, "on is not sent yet")
        store.starterSongsSent(true)
        XCTAssertFalse(store.starterSongsUnsent)
    }

    /// Intent (PLS-699, the captain's words): the Songbook tab and its row badge wear a sheet music icon. The Library tab and the badge
    /// both draw the "file-music" name, so it must reach a real symbol: an unknown name draws nothing.
    func testTheSongbookIconIsASheetMusicSymbol() {
        XCTAssertNotNil(UIImage(systemName: PLIcon.symbols["file-music"] ?? ""), "the symbol exists in the system's set")
    }
}
