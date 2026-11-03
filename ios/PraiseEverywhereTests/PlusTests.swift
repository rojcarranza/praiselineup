import StoreKit
import StoreKitTest
import XCTest
@testable import PraiseEverywhere

/// Intent (PRD 6.2 N, piece 6 acceptance): "StoreKit tests: a purchase, a restore and a refund each change Plus as expected" and
/// "With Plus, a song added on iPhone appears on iPad". The App Store is StoreKit's own test store (Plus.storekit); the server is
/// replaced by canned answers in the shapes `PlusTests` in the backend checks.
@MainActor
final class PlusTests: XCTestCase {
    private var dir: URL!
    private var session: SKTestSession!
    private var models: [PlusModel] = []

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-plus-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
        let url = try XCTUnwrap(Bundle(for: PlusTests.self).url(forResource: "Plus", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        // The test store takes a moment to answer for the new configuration.
        for _ in 0..<50 where (try? await Product.products(for: [PlusProduct.id]))?.isEmpty != false { try await Task.sleep(for: .milliseconds(100)) }
    }
    override func tearDown() async throws {
        models.forEach { $0.stop() }
        models = []
        session.clearTransactions()
        try? FileManager.default.removeItem(at: dir)
    }

    private func device(_ name: String = "iphone") -> (PlusModel, AccountModel, ChurchStore) {
        let store = ChurchStore(directory: dir.appendingPathComponent(name))
        store.startJustMe()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        let model = PlusModel(store: store, account: account)
        models.append(model)
        return (model, account, store)
    }

    private func song(_ n: Int) -> Song {
        Song(id: "mine-\(n)", title: "Song \(n)", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la\n{end_of_verse}")
    }

    private func stubSignedInServer(songs: String = "[]") {
        let user = #"{"ageConfirmed16":true,"displayName":"Sam","id":"3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"}"#
        StubServer.routes = [
            "POST auth/test": (200, #"{"user":\#(user),"token":"tok"}"#),
            "GET churches": (200, "[]"),
            "POST plus/purchase": (200, #"{"plus":true}"#),
            "PUT plus/songs": (200, songs),
        ]
    }

    func testThePriceComesFromTheAppStoreAndNoPurchaseMeansNoPlus() async {
        let (plus, _, store) = device()
        await plus.start()
        XCTAssertEqual(plus.price, "$14.99")
        XCTAssertFalse(store.hasPlus)
    }

    func testAPurchaseTurnsPlusOnAndLiftsTheThirtySongLimit() async {
        let (plus, account, store) = device()
        for n in 1...30 { store.add(song(n)) }
        XCTAssertFalse(store.canAddOwnSong)
        stubSignedInServer()
        await account.signInForTest(id: "sam", name: "Sam")
        await plus.buy(signIn: { true })
        XCTAssertEqual(plus.status, .bought)
        XCTAssertTrue(store.hasPlus)
        XCTAssertTrue(store.add(song(31)), "the 31st song saves with Plus")
        XCTAssertTrue(StubServer.log.contains("POST plus/purchase"), "the signed transaction goes to the server")
        let sent = String(decoding: StubServer.bodies["POST plus/purchase"] ?? Data(), as: UTF8.self)
        XCTAssertTrue(sent.contains("signedTransaction"), sent)
    }

    func testBuyingAsksForSignInFirstAndStopsWhenThePersonCancelsIt() async {
        let (plus, _, store) = device()
        await plus.buy(signIn: { false })
        XCTAssertEqual(plus.status, .idle)
        XCTAssertFalse(store.hasPlus, "no sign-in, no purchase")
    }

    func testARefundTurnsPlusOffAndTheSongsStay() async throws {
        let (plus, account, store) = device()
        stubSignedInServer()
        await account.signInForTest(id: "sam", name: "Sam")
        await plus.start()
        await plus.buy(signIn: { true })
        XCTAssertTrue(store.hasPlus)
        for n in 1...31 { store.add(song(n)) }
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: UInt(transaction.identifier))
        // Whether StoreKit's update reaches the listener or the app was closed at the time, the next launch finds the refund.
        for _ in 0..<20 where store.hasPlus { try await Task.sleep(for: .milliseconds(100)) }
        await plus.start()
        XCTAssertFalse(store.hasPlus, "Apple took the purchase back")
        XCTAssertEqual(store.ownSongCount, 31, "the songs stay on the device")
        XCTAssertFalse(store.canAddOwnSong)
    }

    func testRestoreOnANewDeviceBringsPlusBackAndNothingToRestoreSaysSo() async {
        let (first, account, firstStore) = device("old")
        stubSignedInServer()
        await account.signInForTest(id: "sam", name: "Sam")
        await first.buy(signIn: { true })
        XCTAssertTrue(firstStore.hasPlus)

        let (second, _, secondStore) = device("new")
        XCTAssertFalse(secondStore.hasPlus)
        await second.restore(signIn: { true })
        XCTAssertTrue(secondStore.hasPlus, "the same Apple ID gets Plus back")
        XCTAssertEqual(second.status, .bought)

        session.clearTransactions()
        let (third, _, thirdStore) = device("empty")
        await third.restore(signIn: { true })
        XCTAssertFalse(thirdStore.hasPlus)
        XCTAssertEqual(third.status, .nothingToRestore)
    }

    func testASongAddedOnTheIPhoneAppearsOnTheIPad() async {
        let (phone, phoneAccount, phoneStore) = device("iphone")
        stubSignedInServer()
        await phoneAccount.signInForTest(id: "sam", name: "Sam")
        await phone.buy(signIn: { true })
        phoneStore.add(song(1))
        await phone.syncSongs()
        let uploaded = try? JSONDecoder.iso.decode([OwnSongDTO].self, from: StubServer.bodies["PUT plus/songs"] ?? Data())
        XCTAssertEqual(uploaded?.map(\.id), ["mine-1"])

        // The iPad asks the server and gets what the iPhone sent.
        let answer = String(decoding: (try? JSONEncoder.iso.encode(uploaded ?? [])) ?? Data(), as: UTF8.self)
        stubSignedInServer(songs: answer)
        let (pad, padAccount, padStore) = device("ipad")
        await padAccount.signInForTest(id: "sam", name: "Sam")
        await pad.restore(signIn: { true })
        XCTAssertEqual(padStore.song("mine-1")?.title, "Song 1")
        XCTAssertEqual(padStore.song("mine-1")?.own, true)
    }

    func testTheNewestCopyOfAnOwnSongWins() {
        let (_, _, store) = device()
        store.grantPlus()
        store.add(song(1))
        let mine = store.ownSongsForSync()[0]
        var older = song(1); older.title = "Old words"
        var newer = song(1); newer.title = "New words"
        func dto(_ s: Song, at date: Date) -> OwnSongDTO {
            OwnSongDTO(id: s.id, body: String(decoding: try! JSONEncoder().encode(s), as: UTF8.self), updatedAt: date, deleted: false)
        }
        store.mergeOwnSongs([dto(older, at: mine.updatedAt.addingTimeInterval(-60))])
        XCTAssertEqual(store.song("mine-1")?.title, "Song 1", "an older copy from the server is ignored")
        store.mergeOwnSongs([dto(newer, at: mine.updatedAt.addingTimeInterval(60))])
        XCTAssertEqual(store.song("mine-1")?.title, "New words")
    }

    func testAPurchaseAnotherAccountOwnsTurnsPlusBackOffWithAnExplanation() async {
        let (plus, account, store) = device()
        stubSignedInServer()
        StubServer.routes["POST plus/purchase"] = (409, #"{"error":true,"reason":"This purchase belongs to another account"}"#)
        await account.signInForTest(id: "sam", name: "Sam")
        await plus.buy(signIn: { true })
        XCTAssertFalse(store.hasPlus)
        if case .failed(let words) = plus.status { XCTAssertTrue(words.contains("another account")) } else { XCTFail("expected a failure, got \(plus.status)") }
    }
}

private extension JSONDecoder {
    static var iso: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}
private extension JSONEncoder {
    static var iso: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
}
