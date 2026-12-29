// the import review's Save: a song it saved is not saved again by a second tap, and a sheet a library holds under a numbered id is still in
// the library (`ImportSaveTests`)

import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1573): every song an import saves gets an id no library holds. So Save must know which songs it saved, and the review must
/// know a sheet's song by the id its sheet gives, with or without the number a second library's song has after it.
struct ImportSaveTests {
    private static func song(_ id: String) -> Song {
        Song(id: id, title: id, artist: "", key: "D", time: "4/4", bpm: 80, chordPro: "[D]Words")
    }

    @Test func aSecondSaveAddsOnlyTheSongsTheFreeLimitHeldBack() {
        var review = ImportReview(songs: ["cho-one", "cho-two", "cho-three"].map { ImportSong(song: Self.song($0), files: []) })
        let first = review.save { $0.id != "cho-two" }
        #expect(first.map(\.id) == ["cho-one", "cho-three"])
        #expect(review.newSongs.map(\.id) == ["cho-two"])
        let second = review.save { _ in true }
        #expect(second.map(\.id) == ["cho-two"])
        #expect(review.newSongs.isEmpty)
    }

    @Test(arguments: [
        ("cho-eveningsong-2", "cho-eveningsong"), ("pdf-eveningsong-12", "pdf-eveningsong"), ("ccli-22025-2", "ccli-22025"),
        ("cho-psalm23", "cho-psalm23"), ("typed-eveningsong-2", "typed-eveningsong-2"),
        ("cho-3b0481c8-c4fa-45e4-a5f3-320831413012", "cho-3b0481c8-c4fa-45e4-a5f3-320831413012"),
        ("4A0DB1BB-1B66-40CF-BFFC-636361159003", "4A0DB1BB-1B66-40CF-BFFC-636361159003"),
    ])
    func theNumberAfterASheetsIDIsLeftOut(id: String, sheet: String) {
        #expect(SongImport.sheetID(id) == sheet)
    }

    @Test func aSheetHeldUnderANumberedIDIsInTheLibrary() {
        let candidate = ImportCandidate(url: URL(fileURLWithPath: "/evening.cho"), kind: .chordPro, song: Self.song("cho-eveningsong"))
        #expect(SongImport.review([candidate], existing: [Self.song("cho-eveningsong-2")]).alreadyCount == 1)
    }
}
