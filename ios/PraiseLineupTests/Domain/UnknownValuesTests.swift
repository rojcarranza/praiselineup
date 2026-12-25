import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492 change 8, Unknown values): a role or group kind a newer server adds must not break this version's
/// reading of the groups, and an answer the app cannot read is its own kind of failure, never "offline".
@MainActor
final class UnknownValuesTests: XCTestCase {
    private let id = "E982D215-C45E-4CA3-89E8-7E19F253B3B7"

    override func setUp() { StubServer.reset() }

    func testANewRoleDecodesToUnknownAndANewKindToAChurch() throws {
        let json = #"[{"name":"Praise","id":"\#(id)","role":"owner","kind":"choir","country":"NL"}]"#
        let groups = try JSONDecoder().decode([GroupDTO].self, from: Data(json.utf8))
        XCTAssertEqual(groups.first?.role, .unknown)
        XCTAssertEqual(groups.first?.kind, .church, "a kind this version does not know is a church in everything")
        XCTAssertEqual(groups.first?.parts, GroupKind.church.defaultParts, "a kind this version does not know starts with a church's parts")
    }

    func testAnUnknownRoleRanksAsAMemberAndKnownRolesAreUnchanged() {
        XCTAssertFalse(ServerRole.unknown.isLeader, "the server reads an unknown role as member")
        XCTAssertTrue(ServerRole.leader.isLeader)
        XCTAssertTrue(ServerRole.churchAdmin.isLeader)
        XCTAssertFalse(ServerRole.member.isLeader)
        XCTAssertEqual(ServerRole.unknown.label, "Member")
    }

    func testAnUnreadableAnswerIsNotOffline() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let api = APIClient(baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        StubServer.routes["GET churches"] = (200, #"{"not":"a list"}"#)
        do {
            let _: [GroupDTO] = try await api.value(.get, "churches")
            XCTFail("an answer of the wrong shape must throw")
        } catch let error as APIError {
            XCTAssertTrue(error.unreadable)
            XCTAssertFalse(error.isOffline)
        }
        XCTAssertTrue(APIError(status: nil, message: "offline").isOffline, "a request that never reached the server is still offline")
    }
}
