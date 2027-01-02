import ChordKit
import Foundation
import os

// Ink drawn on a song's chart (PLS-107 piece 1). The chart is not a fixed page: it is fitted again whenever the key, capo, text size,
// columns or screen change. So a stroke is not kept where it was drawn, but at the word it was drawn by, with its offset from the
// chord-and-syllable piece that holds the word, in text sizes. Each re-fit puts the ink back beside the same word.
// Piece 2 (PLS-110): on a group's song the ink goes to the server as a song note, one note a layer, so it follows the person to their
// other devices; a leader can share a layer with the team on a lineup song, and teammates see it under their own ink, read-only.

/// The strokes drawn near one anchor. The drawing is a PencilKit drawing in text sizes, measured from the anchor's top left corner.
public struct InkGroup: Codable, Hashable, Sendable {
    public var anchor: InkAnchor
    public var drawing: Data
    /// The word of the piece the strokes were drawn by, or the bar of a row of bars. nil for ink on a piece with neither, and for ink an app
    /// from before this drew; such an app shows every drawing by its piece alone.
    public var word: InkWord?

    public init(anchor: InkAnchor, drawing: Data, word: InkWord? = nil) {
        self.anchor = anchor
        self.drawing = drawing
        self.word = word
    }
}

/// The word a group of strokes follows, and how it stood when they were drawn. A piece holds every word up to the next chord, and another
/// layout can put those words on another row than their chord, so the piece alone does not say where its words are. A row of bars is one
/// piece, and each of its bars stands here as a word does, since a narrower layout wraps the row between bars.
public struct InkWord: Codable, Hashable, Sendable {
    /// Which word of the anchor's piece it is, counted from 0 (`ChartLinePiece.word`).
    public var index: Int
    /// Where the word's bottom left corner was (a bar's middle), measured as the drawing is: in text sizes from the anchor's top left corner.
    public var x: Double
    public var y: Double
    /// How large the word's letters were, in text sizes: 1 unless the iPhone's own text size makes every text larger or smaller. For a bar,
    /// how tall its box was.
    public var letters: Double

    public init(index: Int, x: Double, y: Double, letters: Double) {
        self.index = index
        self.x = x
        self.y = y
        self.letters = letters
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
    /// The song's chart that `key` and the places of `groups` are counted on, so the drawing stays with its chords and words whatever a leader
    /// changes (`named(on:)`). A layer kept or sent by an app from before this has none, or one without its text.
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
    /// The layer on the song as it is now: under the name its key goes by, which shows the chords it was drawn on, and each drawing by the
    /// word it was drawn by. A drawing whose line is gone stands at the start of its section; one whose section is gone is kept, not shown.
    public func named(on song: Song) -> InkLayer {
        guard let chart else { return self }
        let words = chart.words(on: song)
        guard words != nil || KeyNames.index(of: chart.key) != KeyNames.index(of: song.key) else { return self }
        let now = KeyedChart(song)
        var layer = self
        layer.key = chart.key(key, on: now)
        if let words { layer.groups = groups.map { $0.moved(by: words) } }
        layer.chart = now
        return layer
    }

    /// The layer as it is kept or sent after a change here: named on the song as it is now, and saying so.
    public func kept(on song: Song) -> InkLayer {
        var layer = named(on: song)
        layer.chart = KeyedChart(song)
        return layer
    }

    /// This layer, sent by an app from before a drawing said its chart's text, on the song as it is now. Such an app sends every drawing again
    /// where it was first made, whatever a leader did to the chart since; `held`, this phone's own copy, knows where those are now. What is new
    /// was drawn on the chart as it is.
    public func placed(by held: InkLayer, on song: Song) -> InkLayer {
        let now = held.named(on: song)
        var layer = named(on: song)
        // An app from before drawings named their chart sends the key the note was first made in, whatever a leader calls it since.
        if chart == nil { layer.key = now.key }
        layer.groups = groups.map { group in held.groups.firstIndex(of: group).map { now.groups[$0] } ?? group }
        layer.chart = KeyedChart(song)
        return layer
    }

    /// Whether the song's chart has every line this layer's drawings stand on.
    public func findsEveryLine(on song: Song) -> Bool {
        guard let words = chart?.words(on: song) else { return true }
        return groups.allSatisfy { words.place(of: $0.anchor, word: nil) != nil }
    }
}

extension InkGroup {
    func moved(by words: ChartWordMap) -> InkGroup {
        var group = self
        let now = words.place(of: anchor, word: word?.index) ?? words.start(of: anchor, word: word?.index)
        group.anchor = now?.anchor ?? .gone
        if let index = now?.word { group.word?.index = index } else { group.word = nil }
        return group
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

/// What a stroke belongs to: a word of a piece (a bar of a row of bars), or with no word the piece itself.
public struct InkPlace: Hashable, Sendable {
    public var anchor: InkAnchor
    public var word: Int?

    public init(anchor: InkAnchor, word: Int? = nil) {
        self.anchor = anchor
        self.word = word
    }

    /// The order the places of a chart stand in.
    public var order: (Int, Int, Int, Int) { (anchor.section, anchor.line, anchor.segment, word ?? 0) }
}

/// Every word and bar on the page.
public struct InkWords: Hashable, Sendable {
    public struct Frame: Hashable, Sendable {
        /// The word and the chord row over it, if its row has one. The words of a row stand on one line, the bottom edge of this.
        public var room: CGRect
        /// How wide the chord over the word is, which may reach over the words after it; 0 without one.
        public var chordWidth: CGFloat

        /// A bar's box, or what is printed beside a row of bars: `room` is the box itself, with no line of letters in it.
        public var isBar: Bool

        public init(room: CGRect, chordWidth: CGFloat = 0, isBar: Bool = false) {
            self.room = room
            self.chordWidth = chordWidth
            self.isBar = isBar
        }

        /// The point ink is kept from. A bar's is its middle: the iPhone's own text size grows its chords but not the room round them, so
        /// its box changes shape.
        public var hold: CGPoint { isBar ? CGPoint(x: room.midX, y: room.midY) : CGPoint(x: room.minX, y: room.maxY) }

        /// What ink on it grows and shrinks with, in points: the words' `letters`, or for a bar its box's height.
        public func measure(letters: CGFloat) -> CGFloat { isBar ? room.height : letters }
    }

    public var frames: [InkPlace: Frame]
    /// The size the words' letters are drawn at, in points.
    public var letters: CGFloat

    public init(frames: [InkPlace: Frame] = [:], letters: CGFloat = 0) {
        self.frames = frames
        self.letters = letters
    }
}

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

    /// What each stroke of a drawing belongs to, from the box round each, in the order they were drawn.
    ///
    /// A stroke whose middle is on a word, on a chord or in the gap under a word goes to that word, whatever else is near, so a line drawn
    /// under a word stays under it; one on a bar or just under it goes to that bar. Any other stroke near one drawn before it follows that one, so
    /// a chord or a note written by hand over the words or in the margin stays in one piece. A line of the chart with neither words nor bars takes
    /// its strokes whole, by its piece.
    public static func places(of strokes: [CGRect], frames: InkFrames, words: InkWords) -> [InkPlace?] {
        let middles = strokes.map { CGPoint(x: $0.midX, y: $0.midY) }
        guard !words.frames.isEmpty else { return middles.map { nearest(to: $0, in: frames).map { InkPlace(anchor: $0) } } }
        let lines = Set(words.frames.keys.map { $0.anchor.segment(0) })
        let spots =
            words.frames.map { InkSpot(place: $0.key, word: $0.value, letters: words.letters) }
            + frames.filter { !lines.contains($0.key.segment(0)) }.map { InkSpot(place: InkPlace(anchor: $0.key), piece: $0.value, letters: words.letters) }
        let found = middles.map { middle in spots.min { $0.isNearer(to: middle, than: $1) } }
        var places = found.map { $0?.place }
        let reach = -0.4 * words.letters
        for (i, spot) in found.enumerated() where spot?.isBeside(middles[i]) == true {
            let near = strokes[i].insetBy(dx: reach, dy: reach)
            if let before = (0..<i).last(where: { near.intersects(strokes[$0]) && found[$0]?.isOnWord(middles[$0]) == false }) { places[i] = places[before] }
        }
        return places
    }

    /// Where a group's drawing goes on this page, its top left corner and the points a text size of it takes; nil when it is on another page.
    public static func placement(of group: InkGroup, frames: InkFrames, words: InkWords, unit: CGFloat) -> (origin: CGPoint, unit: CGFloat)? {
        guard let piece = frame(of: group.anchor, in: frames) else { return nil }
        guard let word = group.word, word.letters > 0, let now = words.frames[InkPlace(anchor: group.anchor, word: word.index)] else {
            return (piece.origin, unit)
        }
        let unit = now.measure(letters: words.letters) / word.letters
        return (CGPoint(x: now.hold.x - word.x * unit, y: now.hold.y - word.y * unit), unit)
    }

    fileprivate static func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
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

/// What a stroke can belong to on this page, and the room round it that is its own.
private struct InkSpot {
    /// The chart's letters stand in lines 1.2 times their size tall, with a quarter of it free over the capitals and under the baseline. A word's
    /// room is so read a quarter lower than its line: from its own capitals down to those of the row below, as a line under a word is its own.
    private static let line: CGFloat = 1.2
    private static let free: CGFloat = 0.25

    let place: InkPlace
    /// The word with the chord row over it, or a whole piece with no words.
    private let room: CGRect
    /// The chord over the word, and the word with the gap under it. A piece with no words has neither.
    private let chord: CGRect?
    private let word: CGRect?

    init(place: InkPlace, word: InkWords.Frame, letters: CGFloat) {
        self.place = place
        let free = Self.free * letters
        // A bar is drawn as a box, its own all over, and with the gap under it.
        guard !word.isBar else {
            room = word.room.offsetBy(dx: 0, dy: free)
            chord = nil
            self.word = room
            return
        }
        let capitals = word.room.maxY - Self.line * letters + free
        room = word.room.offsetBy(dx: 0, dy: free)
        chord = word.chordWidth > 0 ? CGRect(x: room.minX, y: room.minY, width: word.chordWidth, height: max(capitals - room.minY, 0)) : nil
        self.word = CGRect(x: room.minX, y: capitals, width: room.width, height: word.room.maxY + 2 * free - capitals)
    }

    init(place: InkPlace, piece: CGRect, letters: CGFloat) {
        self.place = place
        let free = min(Self.free * letters, piece.height)
        room = CGRect(x: piece.minX, y: piece.minY + free, width: piece.width, height: piece.height - free)
        chord = nil
        word = nil
    }

    /// Nearest first. A chord reaches over the words after its own, so a point on it is the chord's before theirs.
    func isNearer(to p: CGPoint, than other: InkSpot) -> Bool {
        let (mine, theirs) = (rank(p), other.rank(p))
        return mine != theirs ? mine < theirs : place.order < other.place.order
    }

    private func rank(_ p: CGPoint) -> (away: CGFloat, offChord: Int, offCentre: CGFloat) {
        let away = min(InkMath.distance(p, room), chord.map { InkMath.distance(p, $0) } ?? .infinity)
        return (away, chord?.contains(p) == true ? 0 : 1, hypot(p.x - room.midX, p.y - room.midY))
    }

    func isOnWord(_ p: CGPoint) -> Bool { word?.contains(p) ?? true }
    /// Over the words, in the margin or under the line: on neither a word nor a chord.
    func isBeside(_ p: CGPoint) -> Bool { !isOnWord(p) && chord?.contains(p) != true }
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
