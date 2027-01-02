import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (docs/TECH-SPEC.md, "Part saves"): what waited on a phone when it updated still goes, counted from what it was
/// counted from before; and an own song edited while its save was on its way keeps the edit, also when the server's answer is newer.
@MainActor
@Suite(.serialized) struct UnsentChangesTests {
    private func store() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-unsent-\(UUID().uuidString)"))
    }

    private static let day = AwayRange(startsOn: "2036-12-01", endsOn: "2036-12-01")

    @Test(arguments: [true, false]) func whatAnOlderVersionLeftWaitingStillWaits(keptWhatItWasCountedFrom: Bool) throws {
        let heard = keptWhatItWasCountedFrom ? #","heard":[{"startsOn":"2036-12-01","endsOn":"2036-12-01"}]"# : ""
        let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(SavedState())) as? [String: Any]
        var object = try #require(saved)
        object["unsent"] = nil
        object["myAway"] = try JSONSerialization.jsonObject(with: Data(#"{"ranges":[],"unsent":true\#(heard)}"#.utf8))
        var sync = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(SyncState(churchID: UUID()))) as? [String: Any])
        sync["unsent"] = nil
        sync["partsHeard"] = ["Keys"]

        let state = try JSONDecoder().decode(SavedState.self, from: JSONSerialization.data(withJSONObject: object))
        let group = try JSONDecoder().decode(SyncState.self, from: JSONSerialization.data(withJSONObject: sync))

        #expect(state.unsent.awayDays == (keptWhatItWasCountedFrom ? [Self.day] : []))
        #expect(group.unsent.parts == ["Keys"])
        // Read once, the old names are gone and the record stays.
        let again = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        #expect(again.unsent == state.unsent)
    }

    @Test func anOwnSongEditedWhileItsSaveWasOnItsWayKeepsTheEdit() throws {
        let store = store()
        store.startJustMe()
        #expect(store.add(Song(id: "mine", title: "Mine", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")))
        var song = try #require(store.song("mine"))
        song.artist = "Sent"
        #expect(store.add(song))
        let sent = store.ownSongsForSync()
        song.bpm = 120
        #expect(store.add(song))

        // The server joined what was sent with another phone's tempo and chart, and gave it a later time than the edit made meanwhile.
        var theirs = try JSONDecoder().decode(Song.self, from: Data(sent[0].body.utf8))
        theirs.chordPro = "[C]Lo"
        let answer = OwnSongDTO(
            id: "mine", body: String(decoding: try JSONEncoder().encode(theirs), as: UTF8.self),
            updatedAt: sent[0].updatedAt.addingTimeInterval(60), deleted: false)
        store.mergeOwnSongs([answer], answering: sent)

        #expect(store.song("mine")?.bpm == 120)
        let next = try #require(store.ownSongsForSync().first)
        let from = try JSONDecoder().decode(Song.self, from: Data(try #require(next.from).utf8))
        #expect(from.bpm == 90 && from.artist == "Sent", "the next send says only what changed since the last one")

        // That one taken and unchanged since, nothing waits and the server's copy counts again.
        store.mergeOwnSongs([answer], answering: store.ownSongsForSync())
        #expect(store.song("mine")?.chordPro == "[C]Lo")
        #expect(store.ownSongsForSync().first?.from == nil)
    }
}
