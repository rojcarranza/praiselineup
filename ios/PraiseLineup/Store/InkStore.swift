import ChordKit
import Domain
import Foundation
import PencilKit

// The parts of the ink that need the store or the server: kept apart from Ink.swift so the share extension compiles Ink.swift alone.

extension InkLayer {
    /// A layer from a note the server sent.
    init?(note dto: NoteDTO, author: String?) {
        guard let ink = Self.note(in: dto.body) else { return nil }
        self.init(
            key: ink.key, capo: ink.capo, lyricsOnly: ink.lyricsOnly, groups: ink.groups, noteID: dto.id.uuidString,
            lineupSongID: dto.lineupSongID?.uuidString, shared: dto.shared, author: author, chart: ink.chart)
    }
}

extension [InkLayer] {
    /// The ink on one edited line, moved to where its words are now: a drawing kept by a word goes by `words` (ChartLineModel.wordMap), any
    /// other by `map` (ChartLineModel.segmentMap).
    func following(_ map: [Int: Int], words: [InkSegmentWord: InkSegmentWord] = [:], section: Int, line: Int) -> [InkLayer] {
        self.map { layer in
            var moved = layer
            moved.groups = layer.groups.map { group in
                guard group.anchor.section == section, group.anchor.line == line else { return group }
                var g = group
                if let word = group.word, let to = words[InkSegmentWord(segment: group.anchor.segment, word: word.index)] {
                    g.anchor.segment = to.segment
                    g.word?.index = to.word
                } else if let to = map[group.anchor.segment] {
                    g.anchor.segment = to
                }
                return g
            }
            return moved
        }
    }
}

extension Store {
    /// This person's drawing in this view (`InkView.shown`).
    func ink(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkLayer? {
        InkView(key: key, capo: capo, lyricsOnly: lyricsOnly).shown(in: inkLayers(songID))
    }

    /// Teammates' drawings a leader shared on this song, in this key, capo and view.
    func sharedInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> [InkLayer] {
        named(reading(.inkNotes) { $0.sharedInk[songID] }, on: songID)
            .filter { $0.shows(key: key, capo: capo, lyricsOnly: lyricsOnly) && !$0.groups.isEmpty }
    }

    /// Ink on one edited line follows its words (`following`), in every key and view it was drawn in, so a chord added or taken away
    /// in the line leaves each stroke by its word (PLS-112); the moved layers go to the server like any change.
    func remapInk(_ songID: String, section: Int, line: Int, by map: [Int: Int], words: [InkSegmentWord: InkSegmentWord] = [:], sends: Bool = true) {
        guard let layers = state.ink[songID], !map.isEmpty else { return }
        mutate { $0.ink[songID] = layers.following(map, words: words, section: section, line: line).markingChanges(since: layers) }
        if sends { queueInk(songID) }
    }

    /// The layers drawn in some other key, capo or view, for the badge that takes you back to them: this person's own first, then a teammate's.
    func otherInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkLayer? {
        named(reading(.inkNotes) { ($0.ink[songID] ?? []) + ($0.sharedInk[songID] ?? []) }, on: songID)
            .first { !$0.groups.isEmpty && !$0.shows(key: key, capo: capo, lyricsOnly: lyricsOnly) && $0.lyricsOnly == lyricsOnly }
    }

    /// This person's own layers on a song.
    func inkLayers(_ songID: String) -> [InkLayer] { named(reading(.inkNotes) { $0.ink[songID] }, on: songID) }

    /// This person's own layers on a song, as the outbox sends them.
    func inkToSend(_ songID: String) -> [InkLayer] {
        let layers = inkLayers(songID)
        guard let song = song(songID) else { return layers }
        return layers.map { $0.kept(on: song) }
    }

    /// Every reader's way to kept layers: a leader may have corrected the name of the song's key since they were kept.
    func named(_ layers: [InkLayer]?, on songID: String) -> [InkLayer] {
        guard let layers, layers.contains(where: { $0.chart != nil }), let song = song(songID) else { return layers ?? [] }
        return layers.map { $0.named(on: song) }
    }

    /// What was drawn in this view now (`InkView.drawn`). A layer erased to nothing stays until its note is deleted from the server, then leaves.
    func setInk(_ groups: [InkGroup], for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        changeInk(songID) { InkView(key: key, capo: capo, lyricsOnly: lyricsOnly).drawn(groups, in: $0) }
    }

    /// The leader's Share drawing switch for this view, on the lineup song the song is on this Sunday (`InkView.sharing`).
    func setInkShared(_ shared: Bool, for songID: String, key: String, capo: Int, lyricsOnly: Bool, lineupSongID: String) {
        changeInk(songID) { InkView(key: key, capo: capo, lyricsOnly: lyricsOnly).sharing(shared, in: $0, lineupSongID: lineupSongID) }
    }

    private func changeInk(_ songID: String, _ change: ([InkLayer]) -> [InkLayer]) {
        let song = song(songID)
        updateInk(songID) { layers in change(layers).map { layer in song.map { layer.kept(on: $0) } ?? layer }.markingChanges(since: layers) }
        queueInk(songID)
    }

    /// The server's note for a layer, after it was sent: the layer now goes by that note.
    func recordInkNote(_ dto: NoteDTO, for songID: String, sent: InkLayer) {
        updateInkCopy(songID, of: sent) { layer in
            layer.noteID = dto.id.uuidString
            layer.lineupSongID = dto.lineupSongID?.uuidString
            layer.replacesNoteID = nil
            layer.taken(as: sent)
        }
    }

    /// The old note a shared layer replaced is gone from the server.
    func clearInkReplacement(for songID: String, sent: InkLayer) {
        updateInkCopy(songID, of: sent) { $0.replacesNoteID = nil }
    }

    /// The layer's note is gone from the server (deleted here, or found gone): a layer with nothing drawn leaves, one with ink is sent again as new.
    func forgetInkNote(for songID: String, sent: InkLayer) {
        updateInkCopy(songID, of: sent, settled: true) { $0.noteID = nil }
    }

    /// A change sync makes to one layer: only the one kept under exactly the key that was sent, never the view's others. The song's key can
    /// have been given another name while the layer was on its way. Two layers drawn on either side of that have one name then, so their
    /// notes tell them apart.
    private func updateInkCopy(_ songID: String, of sent: InkLayer, settled: Bool = false, _ change: (inout InkLayer) -> Void) {
        let named = named([sent], on: songID)
        updateInk(songID, settled: settled) { layers in
            let same = layers.indices.filter { i in named.contains { $0.matches(layers[i]) } }
            guard let i = same.first(where: { layers[$0].noteID == sent.noteID }) ?? same.first else { return layers }
            var out = layers
            change(&out[i])
            return out
        }
    }

    private func updateInk(_ songID: String, settled: Bool = false, _ change: ([InkLayer]) -> [InkLayer]) {
        var layers = change(inkLayers(songID))
        mutate { state in
            // On a song the server has, an erased layer without a note id stays until a send has looked for its note: its first post may be in
            // flight, and the note it makes must be deleted, not left for the next pull to bring back (PLS-422).
            let waiting = !settled && SavedState.isServerID(songID)
            layers.removeAll { $0.groups.isEmpty && $0.noteID == nil && $0.replacesNoteID == nil && !waiting }
            var all = state.ink
            all[songID] = layers.isEmpty ? nil : layers
            state.ink = all
        }
    }

    /// Ink on a song the server has goes to it as song notes; without a group, or on a song only this device knows, it stays here.
    func queueInk(_ songID: String) {
        if SavedState.isServerID(songID) { enqueue(.ink(songID), forSong: songID) }
    }

    /// The lineup song this song is on this Sunday, once the lineup has been saved on the server: what a note names so a leader can share it.
    func nextDateLineupSongID(_ songID: String) -> String? {
        lineup(for: nextDate.id).entries.first { $0.songID == songID }?.lineupSongID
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

extension Store {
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

    /// Marks and added chords made on a song a teammate has removed, held here for Bring mine back. Not queued: the server has no song to take
    /// them for, and the person may still let it go.
    func holdMarks(_ marks: [ChordMark], added: [AddedChord], ofRemoved songID: String) {
        var held = prefs(songID)
        held.marks = marks.isEmpty ? nil : marks
        held.addedChords = added.isEmpty ? nil : added
        mutate { $0.prefs[songID] = held }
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
        let notice = ChordMarks.notice(for: dropped, isBand: words(ofSong: songID).isBand, name: name)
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
