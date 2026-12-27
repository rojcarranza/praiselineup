import StoreKit
import StoreKitTest
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.2 N: Plus is built and switched off; section 9): with the payment switch on, a purchase, a restore and a refund each change
/// Plus; with it off, every signed-in person's songs sync without Plus. The App Store is StoreKit's own test store (Plus.storekit), bought
/// from through `TestStoreStorefront`; the server is replaced by canned answers in the shapes `PlusTests` in the backend checks.
@MainActor
final class PlusTests: XCTestCase {
    private var dir: URL!
    private var session: SKTestSession!
    private var models: [PlusModel] = []

    override func setUp() async throws {
        Payments.enabled = true  // these tests drive the purchase code, which only a payment-on build runs (PLS-320)
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-plus-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
        SyncStub.reset()
        let url = try XCTUnwrap(Bundle(for: PlusTests.self).url(forResource: "Plus", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        // The test store takes a moment to answer for the new configuration.
        for _ in 0..<50 where (try? await Product.products(for: [PlusProduct.id]))?.isEmpty != false { try await Task.sleep(for: .milliseconds(100)) }
    }
    override func tearDown() async throws {
        Payments.enabled = false
        for model in models { model.stop() }
        models = []
        session.clearTransactions()
        try? FileManager.default.removeItem(at: dir)
    }

    /// A device of Sam's. `server` answers its requests: `StubServer`'s canned answers, or `SyncStub` where a test serves songs.
    private func device(_ name: String = "iphone", server: URLProtocol.Type = StubServer.self) -> (PlusModel, AccountModel, Store) {
        let store = Store(directory: dir.appendingPathComponent(name))
        store.startJustMe()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [server]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        let model = PlusModel(store: store, account: account, storefront: TestStoreStorefront(session: session))
        models.append(model)
        return (model, account, store)
    }

    private func song(_ n: Int) -> Song {
        Song(
            id: "mine-\(n)", title: "Song \(n)", artist: "Me", key: "G", time: "4/4", bpm: 90,
            chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la\n{end_of_verse}")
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

    /// Intent (PLS-320): PraiseLineup is free for now. With payment off, a signed-in person syncs their own songs with no purchase,
    /// and launch never asks the App Store about Plus.
    func testWithPaymentOffEverySignedInPersonSyncsTheirSongsWithoutPlus() async {
        Payments.enabled = false
        let (phone, account, store) = device("free")
        stubSignedInServer()
        await account.signInForTest(id: "sam", name: "Sam")
        XCTAssertFalse(store.hasPlus)
        store.add(song(1))
        await phone.start()
        XCTAssertEqual(phone.status, .idle, "no App Store check at launch")
        XCTAssertFalse(store.hasPlus, "nothing grants Plus")
        let uploaded = try? JSONDecoder.iso.decode([OwnSongDTO].self, from: StubServer.bodies["PUT plus/songs"] ?? Data())
        XCTAssertEqual(uploaded?.map(\.id), ["mine-1"], "the song reached the server with no purchase")
    }

    func testWithPaymentOffASignedOutPersonSendsNothing() async {
        Payments.enabled = false
        let (phone, _, store) = device("free-out")
        stubSignedInServer()
        store.add(song(1))
        await phone.syncSongs()
        XCTAssertNil(StubServer.bodies["PUT plus/songs"])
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
        var older = song(1)
        older.title = "Old words"
        var newer = song(1)
        newer.title = "New words"
        func dto(_ s: Song, at date: Date) -> OwnSongDTO {
            OwnSongDTO(id: s.id, body: String(decoding: try! JSONEncoder().encode(s), as: UTF8.self), updatedAt: date, deleted: false)
        }
        store.mergeOwnSongs([dto(older, at: mine.updatedAt.addingTimeInterval(-60))])
        XCTAssertEqual(store.song("mine-1")?.title, "Song 1", "an older copy from the server is ignored")
        store.mergeOwnSongs([dto(newer, at: mine.updatedAt.addingTimeInterval(60))])
        XCTAssertEqual(store.song("mine-1")?.title, "New words")
    }

    // MARK: However many songs (issue #78)

    /// Intent (issue #78): "A Plus member's own songs reach the server and their other devices however many songs they have."
    /// The iPhone holds 600 songs of its own, charted like the starter hymns: more than the server takes in one request.
    func testEveryOwnSongReachesTheServerAndTheIPadHoweverManyThereAre() async throws {
        let server = OwnSongServer()
        server.serve()
        let (phone, phoneAccount, phoneStore) = device("iphone", server: SyncStub.self)
        await phoneAccount.signInForTest(id: "sam", name: "Sam")
        phoneStore.grantPlus()
        let mine = (1...600).map { n in
            var song = SampleGroup.songs[n % SampleGroup.songs.count]
            song.id = "mine-\(n)"
            song.title += " \(n)"
            song.starter = false
            song.own = true
            song.changedAt = Date(timeIntervalSince1970: 1_800_000_000 + Double(n))
            return song
        }
        phoneStore.mutate { $0.customSongs = mine }
        await phone.syncSongs()
        XCTAssertNil(phone.syncProblem)
        XCTAssertGreaterThan(server.requests, 1, "600 songs go in more than one request")
        XCTAssertEqual(Set(server.songs.keys), Set(mine.map(\.id)), "every song is on the server")

        let (pad, padAccount, padStore) = device("ipad", server: SyncStub.self)
        await padAccount.signInForTest(id: "sam", name: "Sam")
        padStore.grantPlus()
        await pad.syncSongs()
        XCTAssertEqual(padStore.ownSongCount, 600, "the iPad has every song")
        XCTAssertEqual(padStore.song("mine-600")?.chordPro, mine.last?.chordPro)
    }

    /// Intent (issue #78): "a refused sync shows the person a message instead of failing silently." The refusals are the answers
    /// a local server from praiselineup-backend gave on 8 November 2026. No network is not a refusal; the next round that goes through
    /// clears the message.
    func testARefusedSyncSaysWhyAndTheNextGoodRoundClearsIt() async {
        let server = OwnSongServer()
        server.serve()
        let (plus, account, store) = device(server: SyncStub.self)
        await account.signInForTest(id: "sam", name: "Sam")
        store.grantPlus()
        store.add(song(1))
        SyncStub.routes["PUT plus/songs"] = { _ in (402, #"{"error":true,"reason":"Plus is needed to sync your songs"}"#) }
        await plus.syncSongs()
        XCTAssertEqual(plus.syncProblem?.contains("Restore purchase"), true, "the server has no purchase: \(plus.syncProblem ?? "no message")")
        SyncStub.routes["PUT plus/songs"] = { _ in (413, #"{"error":true,"reason":"Payload Too Large"}"#) }
        await plus.syncSongs()
        XCTAssertEqual(plus.syncProblem?.contains("too large"), true, "the server refused the size: \(plus.syncProblem ?? "no message")")
        SyncStub.offline = true
        await plus.syncSongs()
        XCTAssertEqual(plus.syncProblem?.contains("too large"), true, "no network leaves the last refusal as it was")
        SyncStub.offline = false
        server.serve()
        await plus.syncSongs()
        XCTAssertNil(plus.syncProblem)
        XCTAssertEqual(Array(server.songs.keys), ["mine-1"])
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

/// The app's own StoreKit storefront, except that buying is the test session's `buyProduct`.
///
/// Intent: the unit suite finishes on a simulator that has never signed in to an Apple Account. On such a simulator,
/// `Product.purchase()` in the app launch that first loads `Plus.storekit` goes to the sandbox App Store, not the test store:
/// it shows "Sign in to Apple Account" and waits for an answer that never comes. Only a later launch buys from the test store.
/// The unit tests load the configuration in the launch they run in, so they buy with `buyProduct`, which stays in the test store,
/// and hand its transaction to the same `StoreKitStorefront.accept` a purchase in the app goes through.
private struct TestStoreStorefront: PlusStorefront {
    let session: SKTestSession
    private let store = StoreKitStorefront()

    func price() async throws -> String? { try await store.price() }
    func purchase() async throws -> PlusPurchaseResult {
        let bought = try await session.buyProduct(identifier: PlusProduct.id)
        // `buyProduct` returns before the app's view of the store has the transaction: `Transaction.latest` was seen to answer
        // nil straight after it. Syncing with the store, as Restore purchase does, brings that view up to date first.
        try await AppStore.sync()
        guard let verification = await Transaction.latest(for: PlusProduct.id), verification.unsafePayloadValue.id == bought.id,
            let receipt = await StoreKitStorefront.accept(verification)
        else { throw StoreProblem(message: "The test store did not return the transaction it just made.") }
        return .bought(receipt)
    }
    func current() async -> PlusReceipt? { await store.current() }
    func latest() async -> PlusReceipt? { await store.latest() }
    func restore() async throws -> PlusReceipt? { try await store.restore() }
    func updates() -> AsyncStream<PlusReceipt> { store.updates() }
}

/// Stands in for praiselineup-backend's own-song routes on `SyncStub`, as built: the test server's sign-in, and `PUT plus/songs`
/// keeping the newest copy of each song and answering every song it holds. Like the server it answers 413 to a request over 1 MB
/// (its `ownSongsRequestLimit`) or over 500 songs (`putOwnSongs`).
private final class OwnSongServer: @unchecked Sendable {
    private(set) var songs: [String: OwnSongDTO] = [:]
    private(set) var requests = 0

    func serve() {
        let user = #"{"ageConfirmed16":true,"displayName":"Sam","id":"3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"}"#
        SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(user),"token":"tok"}"#) }
        SyncStub.routes["GET churches"] = { _ in (200, "[]") }
        SyncStub.routes["PUT plus/songs"] = { [self] body in
            requests += 1
            guard body.count <= 1_048_576, let sent = try? JSONDecoder.iso.decode([OwnSongDTO].self, from: body), sent.count <= 500 else {
                return (413, #"{"error":true,"reason":"Payload Too Large"}"#)
            }
            for song in sent where song.updatedAt > songs[song.id]?.updatedAt ?? .distantPast { songs[song.id] = song }
            let held = songs.values.sorted { $0.updatedAt < $1.updatedAt }
            return (200, String(decoding: (try? JSONEncoder.iso.encode(held)) ?? Data(), as: UTF8.self))
        }
    }
}

extension JSONDecoder {
    fileprivate static var iso: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
extension JSONEncoder {
    fileprivate static var iso: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }
}
