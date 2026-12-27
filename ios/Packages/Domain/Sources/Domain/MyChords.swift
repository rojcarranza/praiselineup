import ChordKit
import Foundation

/// The chord marks and added chords a person has on one version of a song. Matching them to another version drops those whose chord or word
/// is not there and moves others, so a version that may come back keeps its own beside it.
public struct MyChords: Codable, Hashable, Sendable {
    public var marks: [ChordMark]
    public var added: [AddedChord]

    public init(marks: [ChordMark] = [], added: [AddedChord] = []) {
        self.marks = marks
        self.added = added
    }

    /// These on the version they were made on, whose chart is `sections`, with what the person did since on another one: `now` holds these as
    /// matching left them, and a chord it holds besides was marked or added since. That one stays, also over one of these.
    /// Matching only moves or drops, so a mark is one of these when its chord and its kind are, wherever it stands.
    func back(on sections: [ChartSectionModel], with now: MyChords) -> MyChords {
        var known = marks
        let newMarks = now.marks.filter { mark in
            guard let i = known.firstIndex(where: { $0.kind == mark.kind && ChordMarks.sameChord($0.chord, mark.chord) }) else { return true }
            known.remove(at: i)
            return false
        }
        var knownAdded = added
        let newAdded = now.added.filter { chord in
            guard let i = knownAdded.firstIndex(where: { $0.chord == chord.chord && $0.word == chord.word }) else { return true }
            knownAdded.remove(at: i)
            return false
        }
        // `ChordMarks.reconcile` moves a second mark on one chord to another chord like it, so this person's older one leaves first.
        let taken = Set(ChordMarks.settle(newMarks, with: sections).map(\.anchor))
        return MyChords(marks: newMarks + marks.filter { !taken.contains($0.anchor) }, added: added + newAdded)
    }
}

extension SongPrefs {
    public var chords: MyChords { MyChords(marks: marks ?? [], added: addedChords ?? []) }

    /// The song is the person's own version again, whose chart is `sections`: the chords they had on it come back.
    public mutating func takeBack(_ mine: MyChords, on sections: [ChartSectionModel]) {
        let before = self
        let back = mine.back(on: sections, with: chords)
        if back.marks != chords.marks { marks = back.marks.isEmpty ? nil : back.marks }
        // It told of marks the other version took away. With none on this one, it is about something else.
        if !mine.marks.isEmpty { markNotice = nil }
        if back.added != chords.added { addedChords = back.added.isEmpty ? nil : back.added }
        noteChanges(since: before)
    }
}
