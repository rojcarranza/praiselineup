// the Key menu's 24 keys with the song's mode first, the Original key menu in the song's mode, a minor key and
// recording key saved and read back as minor, the recording and singers' keys following the song to the other mode,
// and a recording key saved earlier as a major name read as minor

import XCTest

@testable import PraiseLineup

/// Intent (issue #1006): the song editor's Key and Original key menus offered only the 12 major keys, so a song could not be set to a key
/// such as Em there, and a recording key picked for a minor song was saved without its "m". The Key menu now offers the 12 major and the
/// 12 minor keys, the Original key menu the 12 keys in the song's mode, as the Key sheet does, and both save and read back a minor key as
/// minor. Expected keys and ChordPro lines are written by hand.
final class EditorMinorKeysTests: XCTestCase {
    private static let major = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    // C♯m and G♯m, as players write them, not D♭m and A♭m (issue #1001).
    private static let minor = ["Cm", "C♯m", "Dm", "E♭m", "Em", "Fm", "F♯m", "Gm", "G♯m", "Am", "B♭m", "Bm"]

    /// A song typed in the editor in E minor, with the editor's default key, as a person starts one.
    private func typedInEMinor() -> SongEditorDraft {
        var draft = SongEditorDraft()
        draft.title = "God Rest Ye Merry, Gentlemen"
        draft.writers = "Traditional"
        draft.copyright = "Public domain"
        draft.text = "[Em]God rest ye merry, gentlemen, let [C]nothing you dis[B7]may"
        return draft
    }

    private func saved(_ draft: SongEditorDraft) -> Song { draft.song(existing: nil, id: "typed-god-rest") }

    func testTheKeyMenuOffersEveryMajorAndMinorKeyTheSongsOwnModeFirst() {
        var draft = typedInEMinor()
        XCTAssertEqual(draft.keyGroups.map(\.minor), [false, true])
        XCTAssertEqual(draft.keyGroups.map(\.keys), [Self.major, Self.minor])
        draft.key = "Em"
        XCTAssertEqual(draft.keyGroups.map(\.minor), [true, false], "a minor song's menu does not lead with the minor keys, as its Key sheet does")
        XCTAssertEqual(draft.keyGroups.map(\.keys), [Self.minor, Self.major])
    }

    func testAMinorKeyPickedInTheEditorIsSavedAndReadBackAsMinor() {
        var draft = typedInEMinor()
        draft.key = "Em"
        let song = saved(draft)
        XCTAssertEqual(song.key, "Em")
        XCTAssertTrue(song.chordPro.contains("{key: Em}"), "the chart's key line lost its minor: \(song.chordPro)")
        XCTAssertEqual(SongEditorDraft(song: song).key, "Em", "the editor does not open the saved song in Em")
        // A sharp minor key keeps both its sharp and its "m" in ChordPro's spelling.
        draft.key = "F♯m"
        XCTAssertTrue(saved(draft).chordPro.contains("{key: F#m}"), "the chart's key line is not F#m: \(saved(draft).chordPro)")
    }

    func testTheOriginalKeyMenuOffersTheSongsModeAndSavesAMinorRecordingKey() {
        var draft = typedInEMinor()
        XCTAssertEqual(draft.originalKeyOptions, Self.major)
        draft.key = "Em"
        XCTAssertEqual(draft.originalKeyOptions, Self.minor, "a minor song's recording key menu does not offer minor keys")
        draft.originalKey = "F♯m"
        let song = saved(draft)
        XCTAssertTrue(song.chordPro.contains("{original_key: F#m}"), "the recording key lost its minor: \(song.chordPro)")
        XCTAssertEqual(song.originalKey, "F♯m")
        XCTAssertEqual(SongEditorDraft(song: song).originalKeyInMode, "F♯m")
    }

    func testMovingTheSongToTheOtherModeTakesItsRecordingAndSingersKeysAlong() {
        var draft = typedInEMinor()
        draft.originalKey = "A"
        draft.setSingerKey("Anna Visser", to: "B")
        draft.key = "Em"
        XCTAssertEqual(draft.originalKeyInMode, "Am")
        let song = saved(draft)
        XCTAssertTrue(song.chordPro.contains("{original_key: Am}"), "the recording key stayed major on a minor song: \(song.chordPro)")
        XCTAssertTrue(song.chordPro.contains("{x_singer_key: Anna Visser: Bm}"), "the singer's key stayed major on a minor song: \(song.chordPro)")
        draft.key = "G"
        XCTAssertEqual(draft.originalKeyInMode, "A")
        XCTAssertTrue(saved(draft).chordPro.contains("{original_key: A}"))
    }

    /// Before this change the editor saved a minor song's recording key as a major name, such as "F#" for a song in Em. The Key sheet reads it
    /// as the minor key the song is in, and the editor opens it that way and saves it in minor.
    func testARecordingKeySavedAsAMajorNameOnAMinorSongReadsAsMinor() {
        let chordPro = "{title: We Three Kings}\n{key: Em}\n{original_key: F#}\n\n[Em]We three kings of [B7]Orient [Em]are"
        let song = Song(id: "kings", title: "We Three Kings", artist: "John H. Hopkins Jr.", key: "Em", time: "3/4", bpm: 100, chordPro: chordPro)
        XCTAssertEqual(song.originalKey, "F♯m")
        let draft = SongEditorDraft(song: song)
        XCTAssertEqual(draft.originalKeyInMode, "F♯m")
        XCTAssertTrue(draft.song(existing: song, id: song.id).chordPro.contains("{original_key: F#m}"))
    }
}
