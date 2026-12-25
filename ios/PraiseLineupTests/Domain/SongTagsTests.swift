// song tags saved in the chart, kept through the server's copy of a group's song and filtering by every picked tag
// (`SongTagsTests`)

import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (captain, PLS-330): "Song tags and themes. Tags such as Communion, Christmas or Fast, and a Library filter for them when
/// planning." A tag is saved in the song's chart as a ChordPro `{tag: ...}` line, so it also has to come back from the server's copy of
/// a group's song: the next sync puts that copy in place of the one on the phone.
@MainActor
final class SongTagsTests: XCTestCase {
    /// PRD 7.5's Amazing Grace as the editor's sample pastes it, with the copyright line filled in.
    private func amazingGrace() -> SongEditorDraft {
        var draft = SongEditorDraft()
        draft.paste(SongEditorDraft.sampleChordPro)
        draft.copyright = "Public domain"
        return draft
    }

    func testTagsAddedInTheEditorAreSavedWithTheSongAndOpenAgainAsTags() {
        var draft = amazingGrace()
        XCTAssertTrue(draft.addTag("Communion"))
        XCTAssertFalse(draft.addTag(" communion "), "the same tag in another case is not added twice")
        XCTAssertFalse(draft.addTag("   "), "an empty tag is not added")
        XCTAssertTrue(draft.addTag("Slow"))
        let song = draft.song(existing: nil, id: "typed-amazinggrace")
        XCTAssertEqual(song.tags, ["Communion", "Slow"])
        XCTAssertEqual(song.chart.sections.count, 1, "the tags leave the chart as it was")

        var again = SongEditorDraft(song: song)
        XCTAssertEqual(again.tags, ["Communion", "Slow"])
        XCTAssertFalse(again.text.contains("{tag"), "the chart text shows the song, not its tag lines")
        again.removeTag("slow")
        XCTAssertEqual(again.song(existing: song, id: song.id).tags, ["Communion"])
    }

    func testATagLinePastedOrTypedIntoTheChartBecomesATagOnSave() {
        var draft = amazingGrace()
        draft.paste("{tag: Christmas}\n{start_of_chorus}\n[G]Glory\n{end_of_chorus}")
        XCTAssertEqual(draft.tags, ["Christmas"], "a pasted tag line joins the tags")
        XCTAssertFalse(draft.text.contains("{tag"))
        draft.text += "\n{tag: Fast}"
        draft.textChanged()
        XCTAssertEqual(draft.tags, ["Christmas"], "a tag line being typed is not taken while it may be half typed")
        let song = draft.song(existing: nil, id: "x")
        XCTAssertEqual(song.tags, ["Christmas", "Fast"], "a typed tag line joins the tags on save")
        XCTAssertEqual(song.chordPro.components(separatedBy: "{tag: Fast}").count, 2, "the tag is written once")
    }

    /// A leader's tagged song goes to the server in its chart, and the server's copy gives the song its tags on the next sync, on the
    /// leader's phone and on every member's.
    func testAGroupSongKeepsItsTagsThroughTheServersCopy() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-tags-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = Store(directory: dir)
        var draft = amazingGrace()
        draft.addTag("Communion")
        let song = draft.song(existing: nil, id: "typed-amazinggrace")
        let body = store.state.songBody(song, baseVersion: nil)

        let id = UUID()
        let stored = SongDTO(
            id: id, starter: false, title: body.title, artist: body.artist ?? "", writers: body.writers ?? "", copyright: body.copyright,
            publisher: "", ccliSongNumber: body.ccliSongNumber, chordpro: body.chordpro, key: body.key, tempo: body.tempo,
            timeSignature: body.timeSignature ?? "4/4", stageNote: body.stageNote ?? "", feel: body.feel ?? "", countIn: body.countIn ?? true,
            archived: false, version: 1, deletedAt: nil)
        XCTAssertTrue(body.isSaved(in: stored))
        store.mutate { $0.upsertSong(stored) }
        XCTAssertEqual(store.song(id.uuidString)?.tags, ["Communion"])
    }

    /// Every list of songs (Library, Add from library, Build a setlist) offers each tag once and leaves the songs that have every picked tag, as `SongsReadModel` answers.
    func testTheTagFilterLeavesOnlySongsWithEveryPickedTag() {
        func song(_ id: String, _ tags: [String]) -> Song {
            let lines = tags.map { "{tag: \($0)}" }.joined(separator: "\n")
            return Song(id: id, title: id, artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "{title: \(id)}\n\(lines)\n\n[G]Words")
        }
        let songs = [
            song("When I Survey", ["Communion", "Slow"]), song("Joy to the World", ["Christmas", "Fast"]),
            song("Here Is Love", ["communion", "Fast"]), song("Be Thou My Vision", []),
        ]
        let model = SongsReadModel(songs: songs.map { LibrarySong(song: $0, owner: .mine, groupID: nil) }, chips: ["All"]) { _, _ in true }
        let tags = model.tags(in: "All")
        XCTAssertEqual(tags, ["Christmas", "Communion", "Fast", "Slow"], "each tag once, in the first song's spelling, in order")

        func titles(_ picked: [String]) -> [String] {
            let active = SongTagFilter.active(Set(picked.map(SongTags.key)), among: tags)
            return model.rows(in: .library("All"), query: "", tags: active).ids.compactMap { id in songs.first { $0.id == id }?.title }
        }
        XCTAssertEqual(titles([]), songs.map(\.title), "no tag picked shows every song")
        XCTAssertEqual(titles(["Communion"]), ["When I Survey", "Here Is Love"])
        XCTAssertEqual(titles(["Communion", "Fast"]), ["Here Is Love"])
        XCTAssertEqual(titles(["Easter"]), songs.map(\.title), "a tag none of the songs has is not filtered by")
    }
}
