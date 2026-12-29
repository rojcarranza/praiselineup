// the backend's tests save one real answer per route the app calls, and this suite decodes those same files
// (`PraiseLineupTests/Contract/*.json`) with the app's own types, and checks that every field the app keeps from an
// answer is still in it.

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-125 item 7): the server's tests save one real answer per route the app calls (`Contract/*.json`, recorded by the
/// backend's `SavedAnswersTests`, copied here by `ios/Tools/sync_contract.sh`), and these tests decode those same files with the app's own
/// types. A field the server renames or retypes fails here, not on a phone. Two checks per file: it decodes, and every field the app
/// keeps from it is still in the file, so a renamed field the app only reads when present (`kind`, `icon`, `setIndex`) cannot pass
/// by falling back to its default.
final class ContractAnswersTests: XCTestCase {
    /// The saved answers in the test bundle, by name (`church-get`). Xcode copies them flat into the test bundle, so every JSON file at its top is a saved answer (a linked package's own resource bundle sits below it).
    static let files: [String: URL] = {
        var found: [String: URL] = [:]
        let root = Bundle(for: ContractAnswersTests.self).resourceURL!
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: .skipsSubdirectoryDescendants)
        while let url = walker?.nextObject() as? URL {
            if url.pathExtension == "json" { found[url.deletingPathExtension().lastPathComponent] = url }
        }
        return found
    }()

    private func data(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Self.files[name], "\(name).json is not in the test bundle. Run ios/Tools/sync_contract.sh.")
        return try Data(contentsOf: url)
    }

    /// Decodes the way the app does, and says which file failed and why.
    private func read<T: Decodable>(_ type: T.Type, _ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> T {
        let bytes = try data(name)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do { return try decoder.decode(T.self, from: bytes) } catch {
            XCTFail("\(name).json cannot be read as \(T.self): \(error)", file: file, line: line)
            throw error
        }
    }

    /// Every key path the app writes back out for this value must be in the file: nothing the app keeps came from a default.
    private func keptFields<T: Codable>(_ type: T.Type, _ name: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let value = try read(type, name, file: file, line: line)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let mine = try Self.paths(JSONSerialization.jsonObject(with: encoder.encode(value)))
        let theirs = try Self.paths(JSONSerialization.jsonObject(with: data(name)))
        let lost = mine.subtracting(theirs).sorted()
        XCTAssertTrue(lost.isEmpty, "\(name).json no longer has what the app keeps from it: \(lost)", file: file, line: line)
    }

    private static func paths(_ value: Any, at path: String = "") -> Set<String> {
        switch value {
        case let d as [String: Any]:
            return d.reduce(into: Set<String>()) {
                $0.insert("\(path).\($1.key)")
                $0.formUnion(paths($1.value, at: "\(path).\($1.key)"))
            }
        case let a as [Any]: return a.reduce(into: Set<String>()) { $0.formUnion(paths($1, at: "\(path)[]")) }
        default: return []
        }
    }

    /// Every saved answer and the app type that reads it. A new file with no row here fails `testEveryAnswerIsRead`.
    private static let readers: [String: @Sendable (ContractAnswersTests, String) throws -> Void] = [
        "auth-test": { try $0.readOnly(SessionDTO.self, $1) },
        "auth-apple": { try $0.readOnly(SessionDTO.self, $1) },
        "auth-google": { try $0.readOnly(SessionDTO.self, $1) },
        "me": { try $0.keptFields(UserDTO.self, $1) },
        "me-update": { try $0.keptFields(UserDTO.self, $1) },
        "me-photo-put": { try $0.keptFields(UserDTO.self, $1) },
        "library-look-put": { try $0.keptFields(UserDTO.self, $1) },
        "churches": { try $0.keptFields([GroupDTO].self, $1) },
        "church-create": { try $0.keptFields(GroupDTO.self, $1) },
        "church-get": { try $0.keptFields(GroupDTO.self, $1) },
        "church-rename": { try $0.keptFields(GroupDTO.self, $1) },
        "invite-accept": { try $0.keptFields(GroupDTO.self, $1) },
        "members": { try $0.keptFields([MemberDTO].self, $1) },
        "teams": { try $0.keptFields([TeamDTO].self, $1) },
        "invite-create": { try $0.keptFields(InviteDTO.self, $1) },
        "invites": { try $0.keptFields([InviteDTO].self, $1) },
        "invite-preview": { try $0.keptFields(InvitePreviewDTO.self, $1) },
        "person-create": { try $0.keptFields(PersonDTO.self, $1) },
        "person-update": { try $0.keptFields(PersonDTO.self, $1) },
        "person-link": { try $0.keptFields(PersonDTO.self, $1) },
        "people": { try $0.keptFields([PersonDTO].self, $1) },
        "song-create": { try $0.keptFields(SongDTO.self, $1) },
        "song-update": { try $0.keptFields(SongDTO.self, $1) },
        "song-get": { try $0.keptFields(SongDTO.self, $1) },
        "songs": { try $0.keptFields([SongDTO].self, $1) },
        "starter-songs": { try $0.keptFields([SongDTO].self, $1) },
        "catalog-songs": { try $0.keptFields([SongDTO].self, $1) },
        "admin-catalog-songs": { try $0.keptFields([AdminCatalogSongDTO].self, $1) },
        "song-conflict": { try $0.readOnly(SongConflictDTO.self, $1) },
        "prefs-put": { try $0.keptFields(PrefDTO.self, $1) },
        "prefs-get": { try $0.keptFields(PrefDTO.self, $1) },
        "starter-prefs-put": { try $0.keptFields(StarterPrefDTO.self, $1) },
        "sunday-create": { try $0.keptFields(DateDTO.self, $1) },
        "sunday-update": { try $0.keptFields(DateDTO.self, $1) },
        "sunday-lineup": { try $0.keptFields(DateDTO.self, $1) },
        "sunday-roles": { try $0.keptFields(DateDTO.self, $1) },
        "sunday-publish": { try $0.keptFields(DateDTO.self, $1) },
        "sunday-get": { try $0.keptFields(DateDTO.self, $1) },
        "sundays": { try $0.keptFields([DateDTO].self, $1) },
        "sunday-tempo": { try $0.keptFields(LineupSongDTO.self, $1) },
        "sunday-key": { try $0.keptFields(LineupSongDTO.self, $1) },
        "sunday-ready": { try $0.keptFields([ReadyDTO].self, $1) },
        "sunday-live": { try $0.keptFields(LivePosition.self, $1) },
        "sunday-unavailable": { try $0.keptFields([UnavailableDTO].self, $1) },
        "me-away": { try $0.keptFields([AwayRange].self, $1) },
        "me-away-put": { try $0.keptFields([AwayRange].self, $1) },
        "church-away": { try $0.keptFields([MemberAwayDTO].self, $1) },
        "note-create": { try $0.keptFields(NoteDTO.self, $1) },
        "note-update": { try $0.keptFields(NoteDTO.self, $1) },
        "notes": { try $0.keptFields([NoteDTO].self, $1) },
        "post-create": { try $0.keptFields(PostDTO.self, $1) },
        "posts": { try $0.keptFields([PostDTO].self, $1) },
        "blocks": { try $0.keptFields([BlockDTO].self, $1) },
        "changes": { try $0.readOnly(ChangesDTO.self, $1) },
        "changes-events": { try $0.readOnly(ChangesDTO.self, $1) },
        "events": { try $0.keptFields([GroupEventDTO].self, $1) },
        "event-create": { try $0.keptFields(GroupEventDTO.self, $1) },
        "event-update": { try $0.keptFields(GroupEventDTO.self, $1) },
        "calendar-link": { try $0.keptFields(CalendarLinkDTO.self, $1) },
        "calendar-link-get": { try $0.keptFields(CalendarLinkDTO.self, $1) },
        "plus-songs": { try $0.keptFields([OwnSongDTO].self, $1) },
    ]

    /// Answers the app does not read into a type: it only needs the status, or the `reason` of a refusal.
    private static let notRead: Set<String> = ["song-revisions", "plus-none", "plus-purchase", "error-forbidden", "error-not-found"]

    private func readOnly<T: Decodable>(_ type: T.Type, _ name: String) throws { _ = try read(type, name) }

    func testEveryAnswerIsRead() throws {
        let named = Set(Self.readers.keys).union(Self.notRead)
        XCTAssertFalse(Self.files.isEmpty, "No saved answers in the test bundle. Run ios/Tools/sync_contract.sh.")
        XCTAssertEqual(
            Set(Self.files.keys), named,
            "Contract/ and ContractAnswersTests list different answers: \(Set(Self.files.keys).symmetricDifference(named).sorted())")
    }

    func testEverySavedAnswerDecodesWithTheAppsTypes() throws {
        for (name, reader) in Self.readers.sorted(by: { $0.key < $1.key }) where Self.files[name] != nil { try reader(self, name) }
    }

    /// Every look in an account answer is one the app can draw (issue #1270).
    func testAnAccountAnswerCarriesTheLibrariesLooks() throws {
        for name in ["me", "library-look-put"] {
            let looks = try XCTUnwrap(try read(UserDTO.self, name).libraryLooks)
            XCTAssertEqual(looks.map(\.library).sorted(), ["mine", "songbook"], name)
            XCTAssertEqual(looks.first { $0.library == "songbook" }.flatMap { GroupLook(iconKey: $0.icon, colorKey: $0.color) }?.color.key, "#3a7bd5", name)
            XCTAssertTrue(looks.allSatisfy { GroupLook(iconKey: $0.icon, colorKey: $0.color) != nil }, name)
        }
    }

    /// The changes answer carries the church's events, which the app reads into its own event (a tombstone's shape is in `GroupEventTests`).
    func testChangesCarryGroupEvents() throws {
        let changes = try read(ChangesDTO.self, "changes-events")
        let live = try XCTUnwrap(changes.events?.first)
        XCTAssertEqual(GroupEvent(live).title, "Christmas Eve service")
        XCTAssertEqual(GroupEvent(live).place, "Main hall")
        XCTAssertEqual(try read([GroupEventDTO].self, "events").first?.place, "Main hall")
    }

    /// A refusal carries the server's reason, which the app shows a person as it is (`APIClient.words`).
    func testRefusalsCarryTheReasonThePersonReads() throws {
        for name in ["error-forbidden", "error-not-found"] {
            let reason = (try JSONSerialization.jsonObject(with: data(name)) as? [String: Any])?["reason"] as? String
            XCTAssertEqual(reason?.isEmpty, false, "\(name).json has no `reason` for the app to show")
        }
    }

    /// A 409 holds the server's copy of the song, which the app offers as "theirs".
    func testSongConflictHoldsTheServersCopy() throws {
        let conflict = try read(SongConflictDTO.self, "song-conflict")
        XCTAssertEqual(conflict.server.version, 2)
    }

    /// The changes answer is what a sync round applies: it must carry the Sunday, the song and the ready mark the scenario made.
    func testChangesCarryWhatASyncRoundApplies() throws {
        let changes = try read(ChangesDTO.self, "changes")
        XCTAssertFalse(changes.songs.isEmpty)
        XCTAssertFalse(changes.sundays.isEmpty)
        XCTAssertFalse(changes.readyMarks.isEmpty)
        XCTAssertNotNil(changes.people)
        XCTAssertNotNil(changes.notes)
        XCTAssertFalse(changes.starterPrefs?.isEmpty ?? true, "the person's settings on the starter songs the app carries")
    }
}
