import ChordKit
import Foundation
import os

// Ink drawn on a song's chart (PLS-107 piece 1). The chart is not a fixed page: it is fitted again whenever the key, capo, text size,
// columns or screen change. So a stroke is not kept where it was drawn, but at the chord-and-syllable piece nearest to it, with its
// offset from that piece in text sizes. Each re-fit puts the ink back beside the same word.
// Piece 2 (PLS-110): on a group's song the ink goes to the server as a song note, one note a layer, so it follows the person to their
// other devices; a leader can share a layer with the team on a lineup song, and teammates see it under their own ink, read-only.

/// The strokes drawn near one anchor. The drawing is a PencilKit drawing in text sizes, measured from the anchor's top left corner.
public struct InkGroup: Codable, Hashable, Sendable {
    public var anchor: InkAnchor
    public var drawing: Data

    public init(anchor: InkAnchor, drawing: Data) {
        self.anchor = anchor
        self.drawing = drawing
    }
}

/// The ink of one song in one way of showing it. A chord drawn over "D" means nothing over "E", so ink belongs to the key, the capo and
/// whether chords or only lyrics were showing.
public struct InkLayer: Codable, Hashable, Sendable {
    public var key: String
    public var capo: Int
    public var lyricsOnly: Bool
    public var groups: [InkGroup] = []
    /// The song note on the server that carries this layer, once it has been sent; nil for ink the server never hears of (no group, a song
    /// the server does not have). nil is also a layer not sent yet.
    public var noteID: String?
    /// The lineup song the note names: set when the note is first made while the song is on this Sunday's lineup, and when a leader shares
    /// it. Only a note that names one can be shared.
    public var lineupSongID: String?
    /// A leader shared this layer with the team on that lineup song.
    public var shared: Bool?
    /// A note to delete before this layer is sent again: it named no lineup song, or another one, and the server cannot change that.
    public var replacesNoteID: String?
    /// Changed here since the server last took it.
    public var unsent: Bool?
    /// On a teammate's shared layer, who drew it. This person's own layers have none.
    public var author: String?
    /// The song's chart when `key` was last named, so the drawing stays with its chords when a leader corrects the name of the song's key
    /// (`named(on:)`). A layer kept or sent by an app from before this has none.
    public var chart: KeyedChart?

    public func matches(key: String, capo: Int, lyricsOnly: Bool) -> Bool { self.key == key && self.capo == capo && self.lyricsOnly == lyricsOnly }
    /// The key's tonic names the view: a chart keeps its song's mode in every key, and a drawing on a minor song made in a key saved as a
    /// major name ("G", which the chart plays as Gm) belongs to the same view as one made in "Gm".
    public func shows(key: String, capo: Int, lyricsOnly: Bool) -> Bool {
        KeyNames.index(of: self.key) == KeyNames.index(of: key) && self.capo == capo && self.lyricsOnly == lyricsOnly
    }
    /// This layer on another song that takes the place of this one; nil for one that was erased. It starts unsent and private, for the
    /// reasons `LineNote.onNewSong` names.
    public var onNewSong: InkLayer? { groups.isEmpty ? nil : InkLayer(key: key, capo: capo, lyricsOnly: lyricsOnly, groups: groups, chart: chart) }
    public func matches(_ other: InkLayer) -> Bool { matches(key: other.key, capo: other.capo, lyricsOnly: other.lyricsOnly) }

    /// The author's first name, for the badge over a teammate's drawing.
    public var authorFirstName: String { String((author ?? "A teammate").split(separator: " ").first ?? "A teammate") }

    // MARK: The note's body

    /// What a song note's body holds for a drawing: the layer under `ink`, so a typed note (a later screen) and a drawing can be told apart.
    private struct Note: Codable { var ink: InkNote }
    public struct InkNote: Codable, Sendable {
        public var key: String
        public var capo: Int
        public var lyricsOnly: Bool
        public var groups: [InkGroup]
        public var chart: KeyedChart?
    }

    /// The body that carries this layer in a song note (the drawings as base64; a photo-like drawing is about 70 KB, under the server's 512 KB).
    public var noteBody: String? {
        do {
            return String(
                decoding: try JSONEncoder().encode(Note(ink: InkNote(key: key, capo: capo, lyricsOnly: lyricsOnly, groups: groups, chart: chart))),
                as: UTF8.self)
        } catch {
            // Another target compiles this file without `PLLog`, so the logger is made here.
            Logger(subsystem: "com.rojcarranza.praiselineup", category: "sync").error(
                "A drawing could not be encoded, so it is not sent: \(error.localizedDescription, privacy: .public)"
            )
            return nil
        }
    }

    /// The drawing a note's body carries, or nil for a note that is not a drawing.
    public static func note(in body: String) -> InkNote? { (try? JSONDecoder().decode(Note.self, from: Data(body.utf8)))?.ink }

    public init(
        key: String, capo: Int, lyricsOnly: Bool, groups: [InkGroup] = [], noteID: String? = nil, lineupSongID: String? = nil, shared: Bool? = nil,
        replacesNoteID: String? = nil, author: String? = nil, chart: KeyedChart? = nil
    ) {
        self.key = key
        self.capo = capo
        self.lyricsOnly = lyricsOnly
        self.groups = groups
        self.noteID = noteID
        self.lineupSongID = lineupSongID
        self.shared = shared
        self.replacesNoteID = replacesNoteID
        self.author = author
        self.chart = chart
    }
}

extension InkLayer {
    /// The layer under the name its key goes by on the song as it is now: the one that shows the chords it was drawn on.
    public func named(on song: Song) -> InkLayer {
        guard let chart, KeyNames.index(of: chart.key) != KeyNames.index(of: song.key) else { return self }
        let now = KeyedChart(song)
        var layer = self
        layer.key = chart.key(key, on: now)
        layer.chart = now
        return layer
    }

    /// The layer as it is kept or sent after a change here: named on the song as it is now, and saying so.
    public func kept(on song: Song) -> InkLayer {
        var layer = named(on: song)
        layer.chart = KeyedChart(song)
        return layer
    }
}

extension InkLayer.InkNote {
    /// A chart this app cannot read is left out: the drawing still shows, under the key the note names.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        capo = try c.decode(Int.self, forKey: .capo)
        lyricsOnly = try c.decode(Bool.self, forKey: .lyricsOnly)
        groups = try c.decode([InkGroup].self, forKey: .groups)
        chart = try? c.decode(KeyedChart.self, forKey: .chart)
    }
}

public typealias InkFrames = [InkAnchor: CGRect]

public enum InkMath: Sendable {
    /// The anchor whose piece is nearest to `point`; a piece the point is inside counts as no distance, and the nearest centre breaks a tie.
    public static func nearest(to point: CGPoint, in frames: InkFrames) -> InkAnchor? {
        frames.min { a, b in
            let da = distance(point, a.value)
            let db = distance(point, b.value)
            if da != db { return da < db }
            let ca = hypot(point.x - a.value.midX, point.y - a.value.midY)
            let cb = hypot(point.x - b.value.midX, point.y - b.value.midY)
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
    public static func frame(of anchor: InkAnchor, in frames: InkFrames) -> CGRect? {
        if let frame = frames[anchor] { return frame }
        let section = frames.filter { $0.key.section == anchor.section }
        let lines = section.keys.map(\.line)
        guard let lo = lines.min(), let hi = lines.max(), (lo...hi).contains(anchor.line) else { return nil }
        let line = section.filter { $0.key.line == anchor.line }
        return (line.isEmpty ? section : line).min { ($0.key.line, $0.key.segment) < ($1.key.line, $1.key.segment) }?.value
    }

    /// `groups` with the ones on this page replaced by what the canvas holds now. Ink on pages not showing stays as it was.
    public static func merge(_ old: [InkGroup], drawn: [InkGroup], frames: InkFrames) -> [InkGroup] {
        old.filter { frame(of: $0.anchor, in: frames) == nil } + drawn
    }
}

extension Array where Element == ChartSectionModel {
    /// The chart's sections with repeats folded away, each remembering its place in the song for the ink on it.
    public var anchoredToChart: [ChartSectionModel] { anchoredToChart(collapsing: true) }

    /// With `collapsing` false every section keeps its lines, for the chart editor, where each chord has to be in reach; the places stay the same.
    public func anchoredToChart(collapsing: Bool) -> [ChartSectionModel] {
        (collapsing ? collapsingRepeats : self).enumerated().map { index, section in
            var s = section
            s.origin = index
            return s
        }
    }
}

/// One way of showing a chart that ink belongs to, and what a person's changes there do to their layers.
public struct InkView: Hashable, Sendable {
    public var key: String
    public var capo: Int
    public var lyricsOnly: Bool

    public init(key: String, capo: Int, lyricsOnly: Bool) {
        self.key = key
        self.capo = capo
        self.lyricsOnly = lyricsOnly
    }

    /// This person's drawing in this view: the layer their changes go to, with the groups of any other layer of theirs in the same view after
    /// its own, so a drawing kept under "G" and one kept under "Gm" on a song in Em both show. It reads as shared while teammates see any of
    /// it, so the leader can stop sharing; what a change keeps shared is `staysShared`.
    public func shown(in layers: [InkLayer]) -> InkLayer? {
        guard let kept = target(in: layers) else { return nil }
        var layer = layers[kept]
        for i in layers.indices where i != kept && shows(layers[i]) { layer.groups += layers[i].groups }
        layer.shared = inked(in: layers).contains { $0.shared == true }
        return layer
    }

    /// The layers after this person drew or erased, `groups` being all the view now holds. Its other layers fold into one and are left empty,
    /// so their notes leave the server.
    public func drawn(_ groups: [InkGroup], in layers: [InkLayer]) -> [InkLayer] {
        guard let i = target(in: layers) else {
            return groups.isEmpty ? layers : layers + [InkLayer(key: key, capo: capo, lyricsOnly: lyricsOnly, groups: groups)]
        }
        // Read from the layers with ink, so an erased one still waiting for the server brings no shared mark back to a new drawing.
        let stays = staysShared(in: layers)
        var out = folded(into: i, layers)
        out[i].shared = stays
        out[i].groups = groups
        return out
    }

    /// The layers after the Share switch for this view. A note that named no lineup song, or another one, is made again, since the server
    /// cannot change which one a note names.
    public func sharing(_ shared: Bool, in layers: [InkLayer], lineupSongID: String) -> [InkLayer] {
        guard let i = target(in: layers) else { return layers }
        var out = folded(into: i, layers)
        out[i].shared = shared
        if shared && out[i].lineupSongID != lineupSongID {
            out[i].replacesNoteID = out[i].noteID ?? out[i].replacesNoteID
            out[i].noteID = nil
            out[i].lineupSongID = lineupSongID
        }
        return out
    }

    private func shows(_ layer: InkLayer) -> Bool { layer.shows(key: key, capo: capo, lyricsOnly: lyricsOnly) }

    /// Whether the one drawing made of all this view shows stays shared.
    public func staysShared(in layers: [InkLayer]) -> Bool { NoteSharing.stays(inked(in: layers).map(\.shared)) }

    private func inked(in layers: [InkLayer]) -> [InkLayer] { layers.filter { shows($0) && !$0.groups.isEmpty } }

    /// The layer a person's changes go to: one with ink before an erased one, since only it may name the lineup song a shared drawing needs,
    /// and among those the one kept under this very key.
    private func target(in layers: [InkLayer]) -> Int? {
        let here = layers.indices.filter { shows(layers[$0]) }
        let inked = here.filter { !layers[$0].groups.isEmpty }
        let among = inked.isEmpty ? here : inked
        return among.first { layers[$0].key == key } ?? among.first
    }

    private func folded(into i: Int, _ layers: [InkLayer]) -> [InkLayer] {
        var out = layers
        for o in out.indices where o != i && shows(out[o]) {
            out[i].groups += out[o].groups
            out[o].groups = []
        }
        return out
    }
}

/// What a note or a drawing made of several keeps of their shared marks. `proofs/Rules/R18.lean` proves the rule for the design, and
/// `proofs/cases/R18.sh` runs its cases through this code.
public enum NoteSharing: Sendable {
    /// Whether the one item made of these stays shared: only when the author shared every one of them, so what is private never goes out with
    /// what is shared (PRD 6.6 rule 3). Nothing there makes a private one.
    public static func stays(_ marks: [Bool?]) -> Bool { !marks.isEmpty && marks.allSatisfy { $0 == true } }
}
