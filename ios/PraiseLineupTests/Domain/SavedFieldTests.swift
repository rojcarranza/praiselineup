// A church.json saved by the release build before saved fields became plain values (`Fixtures/Store/church-release-seeded.church`, from a seeded store)
// reads to the same values, and a file missing a key a field's default stands for reads as that default.

import Foundation
import Testing

@testable import PraiseLineup

/// Intent (PLS-1097, saved fields decode a missing key as their default): the fixture is the file the release build wrote from a store seeded
/// with every changed field set; its values are typed here from what the seed held. Keys keep their names, so the same file also decodes the old way.
@Suite struct SavedFieldTests {
    private static let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/Store/church-release-seeded.church")

    private static func keys() throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
    }

    private static func decode(_ object: [String: Any]) throws -> ChurchState {
        try JSONDecoder().decode(ChurchState.self, from: JSONSerialization.data(withJSONObject: object))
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
        #expect(state.myAway.ranges.count == 1 && state.myAway.unsent == true)
        #expect(state.parked.keys.sorted() == ["11111111-1111-1111-1111-111111111111"])
        #expect(state.ink["mine-1"]?.first?.capo == 2)
        let prefs = try #require(state.prefs["mine-1"])
        #expect(prefs.showDiagrams && prefs.nashville && prefs.band.on)
    }

    /// The keys a store saved before each field existed lacks: `ChurchState`'s own optional-no-more fields.
    static let changedKeys = [
        "deletedOwnSongs", "readyByDate", "justMe", "songbookPicks", "libraryNameHintSeen", "guide", "groupGuide", "parked", "myAway", "ink",
        "sharedInk", "lineNotes", "sharedLineNotes",
    ]

    @Test(arguments: changedKeys) func aFileMissingTheKeyReadsAsTheDefault(_ key: String) throws {
        var object = try Self.keys()
        #expect(object[key] != nil, "the seeded file holds \(key), so removing it is a real change")
        object[key] = nil
        let read = try Self.decode(object)
        let fresh = ChurchState()  // the default each field declares, which the decode must repeat
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        func value(_ s: ChurchState) throws -> NSDictionary? { try JSONSerialization.jsonObject(with: encoder.encode(s)) as? NSDictionary }
        let got = try #require(try value(read))
        let want = try #require(try value(fresh))
        #expect((got[key] as AnyObject).isEqual(want[key]), "\(key) reads as the default its declaration gives")
    }

    @Test func aSongSettingFileMissingTheNewerKeysReadsThemOff() throws {
        let old = #"{"capo":0,"showNotes":true,"fit":true,"columns":0,"autoScroll":false}"#
        let prefs = try JSONDecoder().decode(SongPrefs.self, from: Data(old.utf8))
        #expect(!prefs.showDiagrams && !prefs.nashville && !prefs.band.on)
    }

    @Test func aFileMissingAKeyTheAppAlwaysWroteIsStillRefused() throws {
        var object = try Self.keys()
        object["customSongs"] = nil
        #expect(throws: DecodingError.self) { try Self.decode(object) }
    }
}
