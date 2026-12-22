import ChordKit
import Foundation
import PencilKit

// The parts of the ink that need the store or the server: kept apart from Ink.swift so the share extension compiles Ink.swift alone.

extension InkLayer {
    /// A layer from a note the server sent.
    init?(note dto: NoteDTO, author: String?) {
        guard let ink = Self.note(in: dto.body) else { return nil }
        self.init(
            key: ink.key, capo: ink.capo, lyricsOnly: ink.lyricsOnly, groups: ink.groups, noteID: dto.id.uuidString,
            lineupSongID: dto.lineupSongID?.uuidString, shared: dto.shared, author: author)
    }
}

extension ChurchStore {
    /// This person's drawing in this view: the layer their changes go to, with the groups of any other layer of theirs in the same view after
    /// its own, so a drawing kept under "G" and one kept under "Gm" on a song in Em both show.
    func ink(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkLayer? {
        let layers = reading(.inkNotes) { $0.ink[songID] ?? [] }
        guard let kept = Self.viewLayer(in: layers, key: key, capo: capo, lyricsOnly: lyricsOnly) else { return nil }
        var layer = layers[kept]
        for i in layers.indices where i != kept && layers[i].shows(key: key, capo: capo, lyricsOnly: lyricsOnly) { layer.groups += layers[i].groups }
        return layer
    }

    /// The layer a person's changes in a view go to: a shared one first, since the Share switch belongs to the view and folding must not
    /// unshare it, then the one kept under the key given, else the first one in that view.
    private static func viewLayer(in layers: [InkLayer], key: String, capo: Int, lyricsOnly: Bool) -> Int? {
        layers.firstIndex { $0.shared == true && $0.shows(key: key, capo: capo, lyricsOnly: lyricsOnly) }
            ?? layers.firstIndex { $0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) }
            ?? layers.firstIndex { $0.shows(key: key, capo: capo, lyricsOnly: lyricsOnly) }
    }

    /// Teammates' drawings a leader shared on this song, in this key, capo and view.
    func sharedInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> [InkLayer] {
        (reading(.inkNotes) { $0.sharedInk[songID] } ?? []).filter { $0.shows(key: key, capo: capo, lyricsOnly: lyricsOnly) && !$0.groups.isEmpty }
    }

    /// Ink on one edited line follows its segments through `map` (ChartLineModel.segmentMap), in every key and view it was drawn in, so a chord
    /// added or taken away earlier in the line leaves each stroke by its word (PLS-112); the moved layers go to the server like any change.
    func remapInk(_ songID: String, section: Int, line: Int, by map: [Int: Int]) {
        guard var layers = state.ink[songID], !map.isEmpty else { return }
        for l in layers.indices {
            layers[l].groups = layers[l].groups.map { group in
                guard group.anchor.section == section, group.anchor.line == line, let to = map[group.anchor.segment] else { return group }
                var g = group
                g.anchor.segment = to
                return g
            }
        }
        mutate { $0.ink[songID] = layers }
        queueInk(songID)
    }

    /// The layers drawn in some other key, capo or view, for the badge that takes you back to them: this person's own first, then a teammate's.
    func otherInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkLayer? {
        reading(.inkNotes) { (($0.ink[songID] ?? []) + ($0.sharedInk[songID] ?? [])) }
            .first { !$0.groups.isEmpty && !$0.shows(key: key, capo: capo, lyricsOnly: lyricsOnly) && $0.lyricsOnly == lyricsOnly }
    }

    /// This person's own layers on a song, as the outbox sends them.
    func inkLayers(_ songID: String) -> [InkLayer] { reading(.inkNotes) { $0.ink[songID] ?? [] } }

    /// What was drawn in this view now. A layer erased to nothing stays until its note is deleted from the server, then leaves.
    func setInk(_ groups: [InkGroup], for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        updateInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly, create: !groups.isEmpty, fold: true) { $0.groups = groups }
        queueInk(songID)
    }

    /// The leader's Share drawing switch for this view, on the lineup song the song is on this Sunday. A note that named no lineup song, or
    /// another one, is made again, since the server cannot change which one a note names.
    func setInkShared(_ shared: Bool, for songID: String, key: String, capo: Int, lyricsOnly: Bool, lineupSongID: String) {
        updateInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly, create: false, fold: true) { layer in
            layer.shared = shared
            if shared && layer.lineupSongID != lineupSongID {
                layer.replacesNoteID = layer.noteID ?? layer.replacesNoteID
                layer.noteID = nil
                layer.lineupSongID = lineupSongID
            }
        }
        queueInk(songID)
    }

    /// The server's note for a layer, after it was sent: the layer now goes by that note.
    func recordInkNote(_ dto: NoteDTO, for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        updateInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly, create: false) { layer in
            layer.noteID = dto.id.uuidString
            layer.lineupSongID = dto.lineupSongID?.uuidString
            layer.replacesNoteID = nil
        }
    }

    /// The old note a shared layer replaced is gone from the server.
    func clearInkReplacement(for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        updateInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly, create: false) { $0.replacesNoteID = nil }
    }

    /// The layer's note is gone from the server (deleted here, or found gone): a layer with nothing drawn leaves, one with ink is sent again as new.
    func forgetInkNote(for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        updateInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly, create: false, settled: true) { $0.noteID = nil }
    }

    /// `fold` is a person's own change to the view: the view's other layers fold into the one it goes to, and their erased notes leave the
    /// server through the outbox. Without it, as for sync's callbacks, only the layer kept under exactly this key changes.
    private func updateInk(
        _ songID: String, key: String, capo: Int, lyricsOnly: Bool, create: Bool, settled: Bool = false, fold: Bool = false,
        _ change: (inout InkLayer) -> Void
    ) {
        mutate { state in
            var layers = state.ink[songID] ?? []
            let found =
                fold
                ? Self.viewLayer(in: layers, key: key, capo: capo, lyricsOnly: lyricsOnly)
                : layers.firstIndex { $0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) }
            if let i = found {
                if fold {
                    for o in layers.indices where o != i && layers[o].shows(key: key, capo: capo, lyricsOnly: lyricsOnly) {
                        layers[i].groups += layers[o].groups
                        layers[o].groups = []
                    }
                }
                change(&layers[i])
            } else if create {
                var layer = InkLayer(key: key, capo: capo, lyricsOnly: lyricsOnly)
                change(&layer)
                layers.append(layer)
            }
            // On a song the server has, an erased layer without a note id stays until a send has looked for its note: its first post may be in
            // flight, and the note it makes must be deleted, not left for the next pull to bring back (PLS-422).
            let waiting = !settled && ChurchState.isServerID(songID)
            layers.removeAll { $0.groups.isEmpty && $0.noteID == nil && $0.replacesNoteID == nil && !waiting }
            var all = state.ink
            all[songID] = layers.isEmpty ? nil : layers
            state.ink = all
        }
    }

    /// Ink on a song the server has goes to it as song notes; without a group, or on a song only this device knows, it stays here.
    private func queueInk(_ songID: String) {
        if ChurchState.isServerID(songID) { enqueue(.ink(songID), forSong: songID) }
    }

    /// The lineup song this song is on this Sunday, once the lineup has been saved on the server: what a note names so a leader can share it.
    func thisSundayLineupSongID(_ songID: String) -> String? {
        lineup(for: thisSunday.id).entries.first { $0.songID == songID }?.lineupSongID
    }

    /// Teammates' shared drawings on a song, as the server last sent them.
    func setSharedInk(_ layers: [InkLayer], for songID: String) {
        mutate { state in
            var all = state.sharedInk
            all[songID] = layers.isEmpty ? nil : layers
            state.sharedInk = all
        }
    }
}

// MARK: Chord marks (PLS-112)

extension ChurchStore {
    /// This person's marks on a song, in the song's own key.
    func marks(_ songID: String) -> [ChordMark] { prefs(songID).marks ?? [] }

    /// Saves the marks; they go with the song's prefs to this person's other devices.
    func setMarks(_ marks: [ChordMark], for songID: String) {
        update(songID) { $0.marks = marks.isEmpty ? nil : marks }
    }

    /// The marks for a chart of the song as `song` shows it: a Sunday's lineup key moves them as it moved the chart.
    func shownMarks(for song: Song) -> [ChordMark] {
        let marks = marks(song.id)
        guard !marks.isEmpty, let master = self.song(song.id) else { return marks }
        return ChordMarks.transposed(marks, from: master.key, to: song.key)
    }

    /// This person's added chords on a song, in the song's own key.
    func addedChords(_ songID: String) -> [AddedChord] { prefs(songID).addedChords ?? [] }

    func setAddedChords(_ added: [AddedChord], for songID: String) {
        update(songID) { $0.addedChords = added.isEmpty ? nil : added }
    }

    /// The added chords for a chart of the song as `song` shows it: a Sunday's lineup key moves them as it moved the chart.
    func shownAddedChords(for song: Song) -> [AddedChord] {
        let added = addedChords(song.id)
        guard !added.isEmpty, let master = self.song(song.id) else { return added }
        return AddedChords.transposed(added, from: master.key, to: song.key)
    }

    /// Finds the marks' chords again after the team changed the chart, and keeps one line about any the change took away. `name` spells a
    /// chord as this person's chart does.
    func reconcileMarks(_ songID: String, name: ((String) -> String)? = nil) {
        guard let song = song(songID) else { return }
        let prefs = prefs(songID)
        let name = name ?? ChordDisplay(writtenKey: song.key, key: song.chartKey(prefs), capo: prefs.capo, nashville: false).name(for:)
        let added = addedChords(songID)
        let keptAdded = AddedChords.reconcile(added, with: song.chart.sections)
        let marks = marks(songID)
        var kept: [ChordMark] = []
        var dropped: [ChordMarks.Dropped] = []
        if !marks.isEmpty { (kept, dropped) = ChordMarks.reconcile(marks, with: song.chart.sections) }
        guard kept != marks || !dropped.isEmpty || keptAdded != added else { return }
        let notice = ChordMarks.notice(for: dropped, name: name)
        update(songID) { p in
            p.marks = kept.isEmpty ? nil : kept
            p.addedChords = keptAdded.isEmpty ? nil : keptAdded
            if let notice { p.markNotice = notice }
        }
    }

    /// The chart of every song that carries this person's marks or added chords, before something that may change a chart (PLS-529).
    func chartsWithMarks() -> [String: String] {
        var charts: [String: String] = [:]
        for (id, p) in state.prefs where p.marks?.isEmpty == false || p.addedChords?.isEmpty == false {
            if let song = song(id) { charts[id] = song.chordPro }
        }
        return charts
    }

    /// Marks and added chords find their chords again in each chart that changed since `charts`, whoever changed it and whether or not the
    /// song's page is open: stage mode and every other screen then draw the person's chords on the team's new chart at once.
    func matchMarks(to charts: [String: String]) {
        for (id, chart) in charts where song(id)?.chordPro != chart { reconcileMarks(id) }
    }

    /// The notice was read.
    func clearMarkNotice(_ songID: String) {
        guard state.prefs[songID]?.markNotice != nil else { return }
        mutate { $0.prefs[songID]?.markNotice = nil }
    }
}
