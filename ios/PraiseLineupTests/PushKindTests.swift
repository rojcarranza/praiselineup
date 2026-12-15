// Moved from ios/README.md, where this suite was described (README line 136):
//
// `PushKindTests` check each kind's mute and where a tap goes.

import XCTest
@testable import PraiseLineup

/// Intent (PLS-529 change F, notice kinds): every kind of push the server sends has a mute and a place a tap goes, and the app and the
/// server agree on both. The server saves one payload per kind with the mute it files it under (backend `PushTests`,
/// `PushPayloads/<name>.payload`, copied by `ios/Tools/sync_contract.sh`); this reads those same files with the app's own types, so a kind
/// the server adds, or a payload it changes, fails here by name instead of opening Team on a phone.
final class PushKindTests: XCTestCase {
    private struct Saved { var mute: String?; var userInfo: [AnyHashable: Any] }

    /// The saved payloads by name (`unavailable`). Xcode copies them flat into the test bundle.
    nonisolated(unsafe) private static let saved: [String: Saved] = {
        var found: [String: Saved] = [:]
        let walker = FileManager.default.enumerator(at: Bundle(for: PushKindTests.self).resourceURL!, includingPropertiesForKeys: nil)
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "payload" else { continue }
            guard let data = try? Data(contentsOf: url), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let payload = json["payload"] as? [AnyHashable: Any] else { continue }
            found[url.deletingPathExtension().lastPathComponent] = Saved(mute: json["mute"] as? String, userInfo: payload)
        }
        return found
    }()

    /// Where a tap on each saved payload goes: the app's own rule, one line per name.
    private let sunday = "00000000-0000-4000-8000-000000000002"
    private func destinations() -> [String: (section: AppSection, page: PushPage?)] {
        [
            "post": (.team, nil), "announcement": (.team, nil),
            "lineup": (.sunday, .date(sunday)), "rota": (.sunday, .date(sunday)), "unavailable": (.sunday, .date(sunday)),
            "moved": (.sunday, .date(sunday)), "reminder": (.sunday, .date(sunday)),
            "report": (.team, .reports), "event": (.sunday, .event("00000000-0000-4000-8000-000000000005")),
        ]
    }

    func testTheServersSavedPayloadsCoverEveryKindTheAppKnows() {
        let kinds = Set(Self.saved.values.compactMap { PushKind(userInfo: $0.userInfo) })
        XCTAssertEqual(kinds, Set(PushKind.allCases), "the server's saved payloads (PushPayloads/, ios/Tools/sync_contract.sh) and PushKind list the same kinds")
        XCTAssertEqual(Set(Self.saved.keys), Set(destinations().keys), "a saved payload the app does not place, or one it expects and the server no longer saves")
    }

    func testEachSavedPayloadIsMutedAsTheServerMutesItAndOpensItsPlace() {
        for (name, saved) in Self.saved.sorted(by: { $0.key < $1.key }) {
            XCTAssertEqual(NotificationKind.of(userInfo: saved.userInfo)?.rawValue, saved.mute, "\(name): the switch that silences it")
            let destination = PushDestination(userInfo: saved.userInfo)
            let expected = destinations()[name]
            XCTAssertEqual(destination.section, expected?.section, "\(name): its section")
            XCTAssertEqual(destination.page, expected?.page, "\(name): its page")
        }
    }

    func testAKindThisBuildDoesNotKnowIsNeverMutedAndOpensTeam() {
        let unknown: [AnyHashable: Any] = ["kind": "something-new", "teamID": "3B0481C8-C4FA-45E4-A5F3-32083E14130E", "sundayID": sunday]
        XCTAssertNil(PushKind(userInfo: unknown))
        XCTAssertNil(NotificationKind.of(userInfo: unknown))
        XCTAssertEqual(PushDestination(userInfo: unknown), .section(.team))
        XCTAssertNil(PushKind(userInfo: [:]))
    }
}
