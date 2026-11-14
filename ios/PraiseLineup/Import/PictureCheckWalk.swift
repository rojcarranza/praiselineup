import Foundation

/// The walk through the songs read off pictures, one check page each: which songs the person has passed, which the song editor
/// saved, and where the walk is. The songs are fixed when the walk starts, so a song the editor saves does not shorten the walk
/// ("Check song 3 of 2") and the song after it is the next one the person has not seen.
struct PictureCheckWalk: Equatable {
    enum Mark: Equatable { case unchecked, looksRight, savedByEditor }
    enum Phase: Equatable { case checking, editing, reviewing }

    /// The song ids in the order they are checked.
    let songIDs: [String]
    private(set) var marks: [Mark]
    /// The song on the page; the number of songs once the walk is over.
    private(set) var index = 0
    private(set) var phase: Phase

    init(songIDs: [String]) {
        self.songIDs = songIDs
        marks = Array(repeating: .unchecked, count: songIDs.count)
        phase = songIDs.isEmpty ? .reviewing : .checking
    }

    var total: Int { songIDs.count }
    var currentID: String? { phase == .reviewing || index >= total ? nil : songIDs[index] }
    /// "Check song 2 of 3" counts from 1.
    var position: Int { min(index + 1, max(total, 1)) }
    /// Songs the person left unchecked by skipping. They stay in the review and are saved with it like any other song.
    var uncheckedCount: Int { marks.filter { $0 == .unchecked }.count }
    /// Whether a song follows the one on the page, which is when Skip to review has anything to skip.
    var hasMore: Bool { phase == .checking && index + 1 < total }

    /// Looks right: the song is checked and the next one opens, or the review does after the last.
    mutating func looksRight() { settle(.looksRight, from: .checking) }
    /// Edit: the song editor opens on the song.
    mutating func edit() { if phase == .checking { phase = .editing } }
    /// The editor saved the song: it is marked and the walk goes on.
    mutating func editorSaved() { settle(.savedByEditor, from: .editing) }
    /// The editor closed without saving: the same song stays on the page, unchecked.
    mutating func editorCancelled() { if phase == .editing { phase = .checking } }
    /// Skip to review: the songs not yet reached stay unchecked and in the review.
    mutating func skipToReview() { if phase == .checking { phase = .reviewing } }

    private mutating func settle(_ mark: Mark, from required: Phase) {
        guard phase == required, index < total else { return }
        marks[index] = mark
        index += 1
        phase = index < total ? .checking : .reviewing
    }
}
