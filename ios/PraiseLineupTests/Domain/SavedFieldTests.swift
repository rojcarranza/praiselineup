// A church.json written by the build before saved fields became plain values (`Fixtures/Store/church-release-seeded.church`) reads to the same
// values, and a file missing a key that a field's default stands for reads as that default.

import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-1097, saved fields decode a missing key as their default): the fixture is what the unchanged build (commit 013190a9, before this
/// change) wrote for a seeded store, so it holds the keys that build wrote. It sets the `SyncState` fields, a parked group's rows, the notes and
/// drawings, but no `GroupDateSummary.myParts` or `SongConflict.standing`: it has no date or conflict. Its values are typed here from what the seed held.
@Suite struct SavedFieldTests {
    private static let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/Store/church-release-seeded.church")

    private static func keys() throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
    }

    private static func decode(_ object: [String: Any]) throws -> SavedState {
        try JSONDecoder().decode(SavedState.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @Test func theReleaseBuildsFileReadsToTheValuesItWasSavedWith() throws {
        let state = try Self.decode(Self.keys())
        #expect(state.customSongs.map(\.id) == ["mine-1"])
        #expect(state.deletedOwnSongs.keys.sorted() == ["gone-1"])
        #expect(state.justMe)
        #expect(state.libraryName == "Ours")
        #expect(state.libraryNameHintSeen)
        #expect(state.songbookPicks == ["hymn-1"])
        #expect(state.guide.finished == true && state.guide.hidden == true)
        #expect(state.groupGuide["sample"]?.finished == true)
        #expect(state.myAway.ranges.count == 1 && state.unsent.awayDays != nil)
        #expect(state.parked.keys.sorted() == ["11111111-1111-1111-1111-111111111111"])
        #expect(state.ink["mine-1"]?.first?.capo == 2)
        #expect(state.sync?.dateList == .due, "saved before `dateList` was, so the whole date list is read again")
        let prefs = try #require(state.prefs["mine-1"])
        #expect(prefs.showDiagrams && prefs.nashville && prefs.band.on)
    }

    /// The keys a store saved before each field existed lacks: `SavedState`'s own optional-no-more fields.
    static let changedKeys = [
        "deletedOwnSongs", "readyByDate", "justMe", "songbookPicks", "libraryNameHintSeen", "guide", "groupGuide", "parked", "myAway", "ink",
        "sharedInk", "lineNotes", "sharedLineNotes",
    ]

    @Test(arguments: changedKeys) func aFileMissingTheKeyReadsAsTheDefault(_ key: String) throws {
        var object = try Self.keys()
        #expect(object[key] != nil, "the seeded file holds \(key), so removing it is a real change")
        object[key] = nil
        let read = try Self.decode(object)
        let fresh = SavedState()  // the default each field declares, which the decode must repeat
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        func value(_ s: SavedState) throws -> NSDictionary? { try JSONSerialization.jsonObject(with: encoder.encode(s)) as? NSDictionary }
        let got = try #require(try value(read))
        let want = try #require(try value(fresh))
        #expect((got[key] as AnyObject).isEqual(want[key]), "\(key) reads as the default its declaration gives")
    }

    /// The keys of nested structs a store saved before each field existed lacks, with the default each reads as, typed from the declaration.
    static let nestedKeys: [(path: [String], isDefault: String)] = [
        (["sync", "cantMake"], "[]"), (["sync", "unavailable"], "{}"), (["sync", "away"], "{}"),
        (["sync", "catalog"], "[]"), (["sync", "renamedSongs"], "{}"), (["sync", "renamedServices"], "{}"),
        (["sync", "removedServices"], "[]"), (["sync", "eventsRead"], "false"),
        (["sync", "firstSaves"], "{}"), (["sync", "people"], "[]"), (["sync", "reports"], "[]"),
        (["sync", "events"], "[]"), (["sync", "renamedEvents"], "{}"), (["sync", "removedEvents"], "[]"),
        (["guide", "finished"], "false"),
        (["prefs", "mine-1", "showDiagrams"], "false"), (["prefs", "mine-1", "nashville"], "false"),
        (["prefs", "mine-1", "band"], #"{"on":false}"#),
        (["parked", "11111111-1111-1111-1111-111111111111", "rows", "readyMarks"], #"{"byDate":{}}"#),
        (["parked", "11111111-1111-1111-1111-111111111111", "rows", "sharedInk"], "{}"),
        (["parked", "11111111-1111-1111-1111-111111111111", "rows", "sharedLineNotes"], "{}"),
    ]

    private static func removing(_ path: [String], from object: Any) -> Any {
        guard var dict = object as? [String: Any], let first = path.first else { return object }
        dict[first] = path.count == 1 ? nil : removing(Array(path.dropFirst()), from: dict[first] as Any)
        return dict
    }

    private static func value(at path: [String], in object: Any?) -> Any? {
        path.reduce(object) { ($0 as? [String: Any])?[$1] }
    }

    @Test(arguments: nestedKeys.map(\.path)) func aFileMissingANestedKeyReadsAsTheDefault(_ path: [String]) throws {
        let json = try #require(Self.nestedKeys.first { $0.path == path }).isDefault
        let want = try JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed) as AnyObject
        let seeded = try Self.keys()
        #expect(Self.value(at: path, in: seeded) != nil, "the seeded file holds \(path.joined(separator: ".")), so removing it is a real change")
        let read = try Self.decode(try #require(Self.removing(path, from: seeded) as? [String: Any]))
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(read))
        let got = try #require(Self.value(at: path, in: encoded) as AnyObject?)
        #expect(got.isEqual(want), "\(path.joined(separator: ".")) reads as its default, got \(got)")
    }

    /// The same file read and written again keeps every key and value it had (the encoder may add keys the file lacked, never lose one).
    /// The keys it does not keep are `pastDatesRead`, which `dateList` took the place of, and `myAway.unsent`, which `unsent.awayDays` did.
    @Test func theFileReadAndWrittenAgainKeepsEveryKeyAndValueItHad() throws {
        let old = try #require(Self.removing(["sync", "pastDatesRead"], from: Self.keys()) as? [String: Any])
        let seeded = try #require(Self.removing(["myAway", "unsent"], from: old) as? [String: Any])
        let again = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.decode(old)))
        #expect(Self.value(at: ["unsent", "awayDays"], in: again) != nil, "the days that waited still wait")
        func missing(_ want: Any, _ got: Any?, _ path: String) -> [String] {
            if let want = want as? [String: Any] {
                guard let got = got as? [String: Any] else { return [path] }
                return want.flatMap { missing($0.value, got[$0.key], path + "." + $0.key) }
            }
            if let want = want as? [Any] {
                guard let got = got as? [Any], got.count == want.count else { return [path] }
                return zip(want, got).enumerated().flatMap { missing($0.element.0, $0.element.1, path + "[\($0.offset)]") }
            }
            return (want as? NSObject)?.isEqual(got) == true ? [] : [path]
        }
        #expect(missing(seeded, again, "").isEmpty, "lost or changed: \(missing(seeded, again, ""))")
    }

    /// SongPrefs as the app itself writes it, a key removed: the three keys a settings file saved before them lacks.
    @Test(arguments: ["showDiagrams", "nashville", "band"]) func songSettingsMissingTheNewerKeysReadThemOff(_ key: String) throws {
        var prefs = SongPrefs()
        prefs.showDiagrams = true
        prefs.nashville = true
        prefs.band = BandPrefs(on: true)
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(prefs)) as? [String: Any])
        #expect(object[key] != nil)
        object[key] = nil
        let read = try JSONDecoder().decode(SongPrefs.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(read.showDiagrams == (key != "showDiagrams") && read.nashville == (key != "nashville") && read.band.on == (key != "band"))
    }

    /// A date saved before `myParts` existed: the fixture holds no date, so the date is encoded by the app itself with the key removed.
    @Test func aDateMissingMyPartsReadsNoParts() throws {
        let date = GroupDateSummary(id: "d1", groupID: UUID(), date: Date(timeIntervalSince1970: 821_692_800), myParts: ["Drums", "Keys"])
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(date)) as? [String: Any])
        #expect(object["myParts"] != nil)
        object["myParts"] = nil
        let read = try JSONDecoder().decode(GroupDateSummary.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(read.myParts == [])
        #expect(read.id == "d1")
    }

    @Test func aFileMissingAKeyTheAppAlwaysWroteIsStillRefused() throws {
        var object = try Self.keys()
        object["customSongs"] = nil
        #expect(throws: DecodingError.self) { try Self.decode(object) }
    }
}
