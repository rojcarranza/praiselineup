import Foundation
import PencilKit

// Ink drawn on a song's chart (PLS-107 piece 1). The chart is not a fixed page: it is fitted again whenever the key, capo, text size,
// columns or screen change. So a stroke is not kept where it was drawn, but at the chord-and-syllable piece nearest to it, with its
// offset from that piece in text sizes. Each re-fit puts the ink back beside the same word.
// Piece 2 (PLS-110): on a group's song the ink goes to the server as a song note, one note a layer, so it follows the person to their
// other devices; a leader can share a layer with the team on a lineup song, and teammates see it under their own ink, read-only.

/// One chord-and-syllable piece of a chart line: the unit a stroke attaches to.
struct InkAnchor: Hashable, Codable {
    /// The section in the song's chart, counted after repeats are folded away ("Chorus again"), which no layout changes.
    var section: Int
    /// The line in that section.
    var line: Int
    /// The segment of the line: a chord with the words up to the next chord.
    var segment: Int
}

/// The strokes drawn near one anchor. The drawing is a PencilKit drawing in text sizes, measured from the anchor's top left corner.
struct InkGroup: Codable, Hashable {
    var anchor: InkAnchor
    var drawing: Data
}

/// The ink of one song in one way of showing it. A chord drawn over "D" means nothing over "E", so ink belongs to the key, the capo and
/// whether chords or only lyrics were showing.
struct InkLayer: Codable, Hashable {
    var key: String
    var capo: Int
    var lyricsOnly: Bool
    var groups: [InkGroup] = []
    /// The song note on the server that carries this layer, once it has been sent; nil for ink the server never hears of (no group, a song
    /// the server does not have). Optional so a layer saved before the sync piece still reads.
    var noteID: String?
    /// The lineup song the note names: set when the note is first made while the song is on this Sunday's lineup, and when a leader shares
    /// it. Only a note that names one can be shared.
    var lineupSongID: String?
    /// A leader shared this layer with the team on that lineup song.
    var shared: Bool?
    /// A note to delete before this layer is sent again: it named no lineup song, or another one, and the server cannot change that.
    var replacesNoteID: String?
    /// On a teammate's shared layer, who drew it. This person's own layers have none.
    var author: String?

    func matches(key: String, capo: Int, lyricsOnly: Bool) -> Bool { self.key == key && self.capo == capo && self.lyricsOnly == lyricsOnly }
    func matches(_ other: InkLayer) -> Bool { matches(key: other.key, capo: other.capo, lyricsOnly: other.lyricsOnly) }

    /// The author's first name, for the badge over a teammate's drawing.
    var authorFirstName: String { String((author ?? "A teammate").split(separator: " ").first ?? "A teammate") }

    // MARK: The note's body

    /// What a song note's body holds for a drawing: the layer under `ink`, so a typed note (a later screen) and a drawing can be told apart.
    private struct Note: Codable { var ink: InkNote }
    struct InkNote: Codable { var key: String; var capo: Int; var lyricsOnly: Bool; var groups: [InkGroup] }

    /// The body that carries this layer in a song note (the drawings as base64; a photo-like drawing is about 70 KB, under the server's 512 KB).
    var noteBody: String? {
        (try? JSONEncoder().encode(Note(ink: InkNote(key: key, capo: capo, lyricsOnly: lyricsOnly, groups: groups)))).map { String(decoding: $0, as: UTF8.self) }
    }

    /// The drawing a note's body carries, or nil for a note that is not a drawing.
    static func note(in body: String) -> InkNote? { (try? JSONDecoder().decode(Note.self, from: Data(body.utf8)))?.ink }

    /// A layer from a note the server sent.
    init?(note dto: NoteDTO, author: String?) {
        guard let ink = Self.note(in: dto.body) else { return nil }
        self.init(key: ink.key, capo: ink.capo, lyricsOnly: ink.lyricsOnly, groups: ink.groups, noteID: dto.id.uuidString,
                  lineupSongID: dto.lineupSongID?.uuidString, shared: dto.shared, author: author)
    }

    init(key: String, capo: Int, lyricsOnly: Bool, groups: [InkGroup] = [], noteID: String? = nil, lineupSongID: String? = nil, shared: Bool? = nil,
         replacesNoteID: String? = nil, author: String? = nil) {
        self.key = key; self.capo = capo; self.lyricsOnly = lyricsOnly; self.groups = groups; self.noteID = noteID
        self.lineupSongID = lineupSongID; self.shared = shared; self.replacesNoteID = replacesNoteID; self.author = author
    }
}

typealias InkFrames = [InkAnchor: CGRect]

enum InkMath {
    /// The anchor whose piece is nearest to `point`; a piece the point is inside counts as no distance, and the nearest centre breaks a tie.
    static func nearest(to point: CGPoint, in frames: InkFrames) -> InkAnchor? {
        frames.min { a, b in
            let da = distance(point, a.value), db = distance(point, b.value)
            if da != db { return da < db }
            let ca = hypot(point.x - a.value.midX, point.y - a.value.midY), cb = hypot(point.x - b.value.midX, point.y - b.value.midY)
            if ca != cb { return ca < cb }
            return (a.key.section, a.key.line, a.key.segment) < (b.key.section, b.key.line, b.key.segment)
        }?.key
    }

    private static func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY))
    }

    /// Where an anchor stands on this page now, or nil when its piece is not here. A piece that is gone because its line was shortened hands
    /// the ink to the first piece left on that line, and a line that is gone to the first piece of its section on this page: but only
    /// when the line falls among the lines this page shows of the section. The fit splits a tall section over columns and pages, so a
    /// line before or after the ones shown here is not gone, it is on another page, and its ink stays there.
    static func frame(of anchor: InkAnchor, in frames: InkFrames) -> CGRect? {
        if let frame = frames[anchor] { return frame }
        let section = frames.filter { $0.key.section == anchor.section }
        let lines = section.keys.map(\.line)
        guard let lo = lines.min(), let hi = lines.max(), (lo...hi).contains(anchor.line) else { return nil }
        let line = section.filter { $0.key.line == anchor.line }
        return (line.isEmpty ? section : line).min { ($0.key.line, $0.key.segment) < ($1.key.line, $1.key.segment) }?.value
    }

    /// The drawing, in canvas points, of every group whose section is on this page.
    static func compose(_ groups: [InkGroup], frames: InkFrames, unit: CGFloat) -> PKDrawing {
        var drawing = PKDrawing()
        for group in groups {
            guard let origin = frame(of: group.anchor, in: frames)?.origin, let stored = try? PKDrawing(data: group.drawing) else { continue }
            drawing.append(stored.transformed(using: CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: unit, y: unit)))
        }
        return drawing
    }

    /// The groups for a drawing in canvas points: each stroke goes to the piece nearest the middle of it.
    static func groups(of drawing: PKDrawing, frames: InkFrames, unit: CGFloat) -> [InkGroup] {
        var strokes: [InkAnchor: [PKStroke]] = [:]
        for stroke in drawing.strokes {
            let bounds = stroke.renderBounds
            guard let anchor = nearest(to: CGPoint(x: bounds.midX, y: bounds.midY), in: frames) else { continue }
            strokes[anchor, default: []].append(stroke)
        }
        return strokes.sorted { ($0.key.section, $0.key.line, $0.key.segment) < ($1.key.section, $1.key.line, $1.key.segment) }.compactMap { anchor, list in
            guard let origin = frames[anchor]?.origin else { return nil }
            let scaled = PKDrawing(strokes: list).transformed(using: CGAffineTransform(scaleX: 1 / unit, y: 1 / unit).translatedBy(x: -origin.x, y: -origin.y))
            return InkGroup(anchor: anchor, drawing: scaled.dataRepresentation())
        }
    }

    /// `groups` with the ones on this page replaced by what the canvas holds now. Ink on pages not showing stays as it was.
    static func merge(_ old: [InkGroup], drawn: [InkGroup], frames: InkFrames) -> [InkGroup] {
        old.filter { frame(of: $0.anchor, in: frames) == nil } + drawn
    }
}

extension ChurchStore {
    func ink(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkLayer? {
        state.ink?[songID]?.first { $0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) }
    }

    /// Teammates' drawings a leader shared on this song, in this key, capo and view.
    func sharedInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> [InkLayer] {
        (state.sharedInk?[songID] ?? []).filter { $0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) && !$0.groups.isEmpty }
    }

    /// Ink on one edited line follows its segments through `map` (ChartLineModel.segmentMap), in every key and view it was drawn in, so a chord
    /// added or taken away earlier in the line leaves each stroke by its word (PLS-112); the moved layers go to the server like any change.
    func remapInk(_ songID: String, section: Int, line: Int, by map: [Int: Int]) {
        guard var layers = state.ink?[songID], !map.isEmpty else { return }
        for l in layers.indices {
            layers[l].groups = layers[l].groups.map { group in
                guard group.anchor.section == section, group.anchor.line == line, let to = map[group.anchor.segment] else { return group }
                var g = group; g.anchor.segment = to; return g
            }
        }
        mutate { $0.ink?[songID] = layers }
        queueInk(songID)
    }

    /// The layers drawn in some other key, capo or view, for the badge that takes you back to them: this person's own first, then a teammate's.
    func otherInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkLayer? {
        ((state.ink?[songID] ?? []) + (state.sharedInk?[songID] ?? []))
            .first { !$0.groups.isEmpty && !$0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) && $0.lyricsOnly == lyricsOnly }
    }

    /// This person's own layers on a song, as the outbox sends them.
    func inkLayers(_ songID: String) -> [InkLayer] { state.ink?[songID] ?? [] }

    /// What was drawn in this view now. A layer erased to nothing stays until its note is deleted from the server, then leaves.
    func setInk(_ groups: [InkGroup], for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        updateInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly, create: !groups.isEmpty) { $0.groups = groups }
        queueInk(songID)
    }

    /// The leader's Share drawing switch for this view, on the lineup song the song is on this Sunday. A note that named no lineup song, or
    /// another one, is made again, since the server cannot change which one a note names.
    func setInkShared(_ shared: Bool, for songID: String, key: String, capo: Int, lyricsOnly: Bool, lineupSongID: String) {
        updateInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly, create: false) { layer in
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

    private func updateInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool, create: Bool, settled: Bool = false, _ change: (inout InkLayer) -> Void) {
        mutate { state in
            var layers = state.ink?[songID] ?? []
            if let i = layers.firstIndex(where: { $0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) }) {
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
            var all = state.ink ?? [:]
            all[songID] = layers.isEmpty ? nil : layers
            state.ink = all.isEmpty ? nil : all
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
            var all = state.sharedInk ?? [:]
            all[songID] = layers.isEmpty ? nil : layers
            state.sharedInk = all.isEmpty ? nil : all
        }
    }
}

extension Array where Element == ChartSectionModel {
    /// The chart's sections with repeats folded away, each remembering its place in the song for the ink on it.
    var anchoredToChart: [ChartSectionModel] { anchoredToChart(collapsing: true) }

    /// With `collapsing` false every section keeps its lines, for the chart editor, where each chord has to be in reach; the places stay the same.
    func anchoredToChart(collapsing: Bool) -> [ChartSectionModel] {
        (collapsing ? collapsingRepeats : self).enumerated().map { index, section in var s = section; s.origin = index; return s }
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
        let name = name ?? ChordDisplay(writtenKey: song.key, key: prefs.key ?? song.key, capo: prefs.capo, nashville: false).name(for:)
        let added = addedChords(songID)
        let keptAdded = AddedChords.reconcile(added, with: song.chart.sections)
        let marks = marks(songID)
        var kept: [ChordMark] = [], dropped: [ChordMarks.Dropped] = []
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
