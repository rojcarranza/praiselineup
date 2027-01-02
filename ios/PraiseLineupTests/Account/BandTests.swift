import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-11, PRD K "Bands as a kind of group"): "Start your band: band name, your part, I am 16 or older. No country and no
/// CCLI licence. Words follow the group's kind. A band never shows CCLI, SongSelect, devotion, prayer or Sunday words." The server is
/// replaced by canned answers in the shape the server's own tests (BandTests in praiselineup-backend) check.
@MainActor
final class BandTests: XCTestCase {
    private var dir: URL!
    private let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let bandID = "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"
    private let teamID = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-band-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func model() -> (AccountModel, Store) {
        let store = Store(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store)
    }

    private func stubBandServer() {
        let user = #"{"ageConfirmed16":true,"displayName":"Sam Mulder","id":"\#(userID)"}"#
        let band = #"{"name":"The Wanderers","id":"\#(bandID)","role":"church_admin","country":"","kind":"band"}"#
        StubServer.routes = [
            "POST auth/test": (200, #"{"user":\#(user),"token":"tok"}"#),
            "GET churches": (200, "[]"),
            "POST churches": (200, band),
            "GET churches/\(bandID)/members": (
                200, #"[{"teamIDs":["\#(teamID)"],"role":"church_admin","displayName":"Sam Mulder","userID":"\#(userID)","part":"Drums"}]"#
            ),
            "GET churches/\(bandID)/teams": (200, #"[{"name":"The Wanderers","archived":false,"memberIDs":["\#(userID)"],"id":"\#(teamID)"}]"#),
            "GET churches/\(bandID)/invites": (
                200, #"[{"expiresAt":"2099-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(teamID)"}]"#
            ),
        ]
    }

    func testStartingABandSendsOnlyANameAndAPartAndTheStoreReadsBandWords() async throws {
        stubBandServer()
        StubServer.routes["PATCH me"] = (200, #"{"ageConfirmed16":true,"displayName":"Sam Mulder","id":"\#(userID)"}"#)
        let (account, store) = model()
        await account.signInForTest(id: "sam", name: "Sam Mulder")
        let started = await account.createBand(name: "The Wanderers", part: "Drums")
        XCTAssertTrue(started, account.failure ?? "")
        let sent = try JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["POST churches"])) as? [String: Any]
        XCTAssertEqual(sent?["kind"] as? String, "band")
        XCTAssertEqual(sent?["part"] as? String, "Drums")
        XCTAssertNil(sent?["country"], "a band has no country")
        XCTAssertNil(sent?["ccliLicenceNumber"], "a band has no CCLI licence")
        XCTAssertEqual(store.kind, .band)
        XCTAssertEqual(store.churchName, "The Wanderers")
        XCTAssertEqual(store.people.map(\.role), ["Leader · Drums"])
        XCTAssertEqual(store.me.roleLabel, "Leader")
        XCTAssertEqual(account.inviteLink?.absoluteString, "https://pe.test/join/RT4MWL")
        XCTAssertEqual(Store(directory: dir).kind, .band, "the band shows after a relaunch")
    }

    func testAGroupSavedOrServedBeforeBandsIsAChurch() throws {
        let church = try JSONDecoder().decode(GroupDTO.self, from: Data(#"{"name":"New Life Church","id":"\#(bandID)","role":"leader","country":"NL"}"#.utf8))
        XCTAssertEqual(church.kind, .church)
        let preview = try JSONDecoder().decode(
            InvitePreviewDTO.self, from: Data(#"{"churchName":"New Life Church","teamName":"Sunday band","role":"member"}"#.utf8))
        XCTAssertEqual(preview.kind, .church)
        let band = try JSONDecoder().decode(
            InvitePreviewDTO.self, from: Data(#"{"churchName":"The Wanderers","teamName":"The Wanderers","role":"member","kind":"band"}"#.utf8))
        XCTAssertEqual(band.kind, .band)
        let store = Store(directory: dir)
        XCTAssertEqual(store.kind, .church)
    }

    func testABandNeverReadsChurchWords() {
        let band = GroupWords(kind: .band)
        let church = GroupWords(kind: .church)
        let bandWords = [
            band.homeTitle, band.thisDate, band.group, band.notGroupKey, band.title(of: .post), band.title(of: .announcement),
            band.postPrompt, band.emptyFeed, band.libraryChip, band.noun, band.nounTitle,
            band.noPart, band.parts("Drums", on: .gig, at: "20:30"), band.parts("Drums", on: .rehearsal, at: "19:30"), band.calendarSwitch, band.awayPrompt,
            band.awayReason,
        ]
        let notificationRows = NotificationKind.allCases.flatMap { [$0.title(isBand: true), $0.detail(isBand: true)] }
        for word in [
            "Sunday", "church", "Church", "team", "Team", "devotion", "prayer", "CCLI", "SongSelect", "Pray", "rota", "Rota", "service", "serve", "serving",
        ] {
            XCTAssertFalse(bandWords.contains { $0.contains(word) }, "a band reads \(word)")
            XCTAssertFalse(notificationRows.contains { $0.contains(word) }, "a band reads \(word) in a notification row")
        }
        XCTAssertEqual(band.title(of: .post), "Note")
        XCTAssertEqual(band.notGroupKey, "Not the band's key")
        XCTAssertEqual(
            [band.parts("Drums", on: .gig, at: "20:30"), band.parts("Drums", on: .rehearsal, at: "19:30"), church.parts("Drums", on: .service, at: "10:00")],
            ["Drums, gig 20:30.", "Drums, rehearsal 19:30.", "Drums, service 10:00."])
        XCTAssertEqual([church.homeTitle, church.notGroupKey, church.title(of: .post)], ["This Sunday", "Not the team key", "Post"])
    }
}
