// The sync log lines of the API client (PLS-1097): a request that could not be sent, was refused or came back unreadable is logged, with no invite code.

import OSLog
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-1097): "Log ... when sync cannot decode or send ... Log key names, ids and error kinds as public; never song words, names or post text".
/// An invite code in a path is neither an id nor a key name, so it is hidden (`PLLog.path`).
@MainActor
final class SyncLoggingTests: XCTestCase {
    private func client() -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        return APIClient(baseURL: URL(string: "https://example.test")!, session: URLSession(configuration: config))
    }

    private func syncLines(since: Date) throws -> [String] {
        let log = try OSLogStore(scope: .currentProcessIdentifier)
        return try log.getEntries(
            at: log.position(date: since), matching: NSPredicate(format: "subsystem == %@ AND category == %@", "com.rojcarranza.praiselineup", "sync")
        ).compactMap { ($0 as? OSLogEntryLog)?.composedMessage }
    }

    private struct Answer: Decodable { var id: Int }

    func testAnAnswerThatCannotBeReadIsLoggedWithTheInviteCodeHidden() async throws {
        SyncStub.reset()
        SyncStub.routes["GET invites/SECRET42"] = { _ in (200, #"{"id":"not a number"}"#) }
        let since = Date().addingTimeInterval(-1)
        do {
            let _: Answer = try await client().value(.get, "invites/SECRET42")
            XCTFail("an unreadable answer throws")
        } catch {}
        let lines = try syncLines(since: since)
        XCTAssertTrue(lines.contains { $0.contains("answer not decoded") && $0.contains("typeMismatch at id") }, "logged: \(lines)")
        XCTAssertFalse(lines.contains { $0.contains("SECRET42") }, "the invite code stays out of the log: \(lines)")
    }

    func testARequestThatCannotBeSentAndOneThatIsRefusedAreLogged() async throws {
        SyncStub.reset()
        SyncStub.routes["GET me/away"] = { _ in (404, "{}") }
        let since = Date().addingTimeInterval(-1)
        do {
            try await client().run(.get, "me/away")
            XCTFail("a refusal throws")
        } catch {}
        SyncStub.offline = true
        do {
            try await client().run(.get, "me/photo")
            XCTFail("an offline request throws")
        } catch {}
        SyncStub.reset()
        let lines = try syncLines(since: since)
        XCTAssertTrue(lines.contains { $0.contains("me/away was refused with status 404") }, "logged: \(lines)")
        XCTAssertTrue(lines.contains { $0.contains("me/photo was not sent") }, "logged: \(lines)")
    }

    func testAPathHidesWhatFollowsInvitesAndDevices() {
        XCTAssertEqual(PLLog.path("invites/ABC123/accept"), "invites/<hidden>/accept")
        XCTAssertEqual(PLLog.path("devices/tok3n"), "devices/<hidden>")
        XCTAssertEqual(PLLog.path("churches/11111111-1111-1111-1111-111111111111/sundays"), "churches/11111111-1111-1111-1111-111111111111/sundays")
    }
}
