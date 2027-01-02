import ChordKit
import Foundation

/// The chord marks and added chords a person has on one version of a song, with the chart they are on. Each is kept by the numbers of its
/// section, line and piece or letter, which count only on that chart: a leader can add, take away and move lines and words.
/// Matching them to another version drops those whose chord or word is not there and moves others, so a version that may come back keeps its
/// own beside it.
public struct MyChords: Codable, Hashable, Sendable {
    public internal(set) var marks: [ChordMark] = []
    public internal(set) var added: [AddedChord] = []
    /// The texts of the charts their places are counted on: two, since another device of the person can send one list and not the other. nil
    /// where it is not known, as in what the server sends or an app from before it was kept saved, and for a song of the licensed catalog
    /// (`Song.keptChart`).
    public private(set) var marksChart: String?
    public private(set) var addedChart: String?

    public init(marks: [ChordMark] = [], added: [AddedChord] = [], chart: String? = nil) {
        self.init(marks: marks, on: chart, added: added, on: chart)
    }

    fileprivate init(marks: [ChordMark], on marksChart: String?, added: [AddedChord], on addedChart: String?) {
        take(marks, on: marksChart)
        take(added, on: addedChart)
    }

    fileprivate mutating func take(_ marks: [ChordMark], on chart: String?) { (self.marks, marksChart) = (marks, marks.isEmpty ? nil : chart) }
    fileprivate mutating func take(_ added: [AddedChord], on chart: String?) { (self.added, addedChart) = (added, added.isEmpty ? nil : chart) }

    public var isEmpty: Bool { marks.isEmpty && added.isEmpty }

    /// Whether the two are the same chords at the same places, whatever is known of the charts.
    public func isSame(as other: MyChords) -> Bool { marks == other.marks && added == other.added }

    /// These on a song's chart as it is now.
    public struct Found: Equatable, Sendable {
        /// What the person sees of them.
        public var chords: MyChords
        /// What is kept of them. Where the chart a list is on is not known, looking for its chords by their own names and words is a guess, and the
        /// list stays as it is: that chart can still come, or another of the person's devices can know it.
        public var kept: MyChords
        /// The marks whose chord is gone from the chart.
        public var dropped: [ChordMarks.Dropped] = []
    }

    /// Finds these on the song as it is now. `earlier` is the charts it had before, the latest first, for a list that does not say its own.
    public func found(on song: Song, since earlier: [String] = []) -> Found {
        var found = Found(chords: self, kept: self)
        let sections = song.chart.sections
        // The song's chart as it is now where every one of the list stands on it, else the latest earlier one where every one does.
        func chart(where stand: ([ChartSectionModel]) -> Bool) -> String? {
            stand(sections) ? song.chordPro : earlier.first { stand(ChordPro.parse($0).sections) }
        }
        if !marks.isEmpty, marksChart != song.chordPro {
            let chart = marksChart ?? chart { sections in marks.allSatisfy { ChordMarks.stands($0, on: sections) } }
            let (marks, dropped) = ChordMarks.reconcile(marks, with: sections, since: chart.flatMap(song.change(since:)))
            found.chords.take(marks, on: song.keptChart)
            if chart != nil {
                found.kept.take(marks, on: song.keptChart)
                found.dropped = dropped
            }
        }
        if !added.isEmpty, addedChart != song.chordPro {
            let chart = addedChart ?? chart { sections in added.allSatisfy { AddedChords.stands($0, on: sections) } }
            let added = AddedChords.reconcile(added, with: sections, since: chart.flatMap(song.change(since:)))
            found.chords.take(added, on: song.keptChart)
            if chart != nil { found.kept.take(added, on: song.keptChart) }
        }
        return found
    }

    /// These on the version they were made on, with what the person did since on another one: `now` holds these as matching left them, and a
    /// chord it holds besides was marked or added since. That one stays, also over one of these. `song` is that version where these do not say
    /// their chart.
    /// Matching moves or drops, and puts an added chord on the word written instead of its own. So one that was at the place of one of these is
    /// that one, and so is a mark whose chord and kind are, or an added chord whose chord and word are, wherever it stands.
    func back(on song: Song, with now: MyChords) -> MyChords {
        func version(_ chart: String?) -> Song {
            var version = song
            if let chart, chart != song.chordPro { version.chordPro = chart }
            return version
        }
        func isSame(_ a: ChordMark, _ b: ChordMark) -> Bool { a.kind == b.kind && ChordMarks.sameChord(a.chord, b.chord) }
        var back = now
        if !marks.isEmpty {
            let new = Self.besides(
                now.found(on: version(marksChart)).chords.marks, known: marks, by: [{ $0.anchor == $1.anchor && isSame($0, $1) }, isSame])
            back.take(new + marks.filter { mark in !new.contains { $0.anchor == mark.anchor } }, on: marksChart ?? song.keptChart)
        }
        if !added.isEmpty {
            let new = Self.besides(
                now.found(on: version(addedChart)).chords.added, known: added,
                by: [{ $0.isAt($1) && $0.chord == $1.chord }, { $0.chord == $1.chord && $0.word == $1.word }])
            back.take(added.filter { chord in !new.contains(where: chord.isAt) } + new, on: addedChart ?? song.keptChart)
        }
        return back
    }

    /// Those of `now` that are none of `known`, each of which is one at most, told by the first of the ways that finds it.
    private static func besides<Chord>(_ now: [Chord], known: [Chord], by ways: [(Chord, Chord) -> Bool]) -> [Chord] {
        ways.reduce((now: now, known: known)) { left, isOne in
            var known = left.known
            let others = left.now.filter { chord in
                guard let i = known.firstIndex(where: { isOne($0, chord) }) else { return true }
                known.remove(at: i)
                return false
            }
            return (others, known)
        }.now
    }
}

extension SongPrefs {
    public var chords: MyChords {
        get { MyChords(marks: marks ?? [], on: marksChart, added: addedChords ?? [], on: addedChart) }
        set {
            (marks, marksChart) = (newValue.marks.isEmpty ? nil : newValue.marks, newValue.marksChart)
            (addedChords, addedChart) = (newValue.added.isEmpty ? nil : newValue.added, newValue.addedChart)
        }
    }

    /// A changed chart moved or dropped the person's chords: `found` is what is left of them on the chart as it is now.
    public mutating func match(_ found: MyChords) {
        let held = chords
        chords = found
        for setting in [KeptSetting.marks, .addedChords] where setting == .marks ? held.marks != found.marks : held.added != found.added {
            // Moved again before the server took the first move, they are still on the server as they were before that one.
            if unsent?[setting] != 0 { remember(setting, of: held) }
            moved(setting)
        }
    }

    /// Keeps a list as the server has it, beside the one a changed chart moved here.
    mutating func remember(_ list: KeptSetting, of held: MyChords) {
        var before = chordsBefore ?? MyChords()
        if list == .marks { before.take(held.marks, on: held.marksChart) } else { before.take(held.added, on: held.addedChart) }
        chordsBefore = before
    }

    /// The charts the person's chords were on before a changed one last moved them.
    public var earlierCharts: [String] { [chordsBefore?.marksChart, chordsBefore?.addedChart].compactMap(\.self) }

    /// The server's marks and added chords replace this device's; a list it leaves out stays. It does not say which chart one is on, but one it
    /// has as this device does, or did before a changed chart moved it, is on the same.
    public mutating func takeChords(marks: [ChordMark]?, added: [AddedChord]?) {
        var taken = chords
        let known = [taken, chordsBefore].compactMap(\.self)
        if let marks { taken.take(marks, on: known.first { $0.marks == marks }?.marksChart) }
        if let added { taken.take(added, on: known.first { $0.added == added }?.addedChart) }
        chords = taken
    }

    /// The song is the person's own version again: the chords they had on it come back.
    public mutating func takeBack(_ mine: MyChords, on song: Song) {
        let before = self
        chords = mine.back(on: song, with: chords)
        // It told of marks the other version took away. With none on this one, it is about something else.
        if !mine.marks.isEmpty { markNotice = nil }
        noteChanges(since: before)
    }
}
