import Foundation
import PencilKit
import os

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
    /// the server does not have). nil is also a layer not sent yet.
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
    /// The key's tonic names the view: a chart keeps its song's mode in every key, and a drawing on a minor song made in a key saved as a
    /// major name ("G", which the chart plays as Gm) belongs to the same view as one made in "Gm".
    func shows(key: String, capo: Int, lyricsOnly: Bool) -> Bool {
        KeyNames.index(of: self.key) == KeyNames.index(of: key) && self.capo == capo && self.lyricsOnly == lyricsOnly
    }
    func matches(_ other: InkLayer) -> Bool { matches(key: other.key, capo: other.capo, lyricsOnly: other.lyricsOnly) }

    /// The author's first name, for the badge over a teammate's drawing.
    var authorFirstName: String { String((author ?? "A teammate").split(separator: " ").first ?? "A teammate") }

    // MARK: The note's body

    /// What a song note's body holds for a drawing: the layer under `ink`, so a typed note (a later screen) and a drawing can be told apart.
    private struct Note: Codable { var ink: InkNote }
    struct InkNote: Codable {
        var key: String
        var capo: Int
        var lyricsOnly: Bool
        var groups: [InkGroup]
    }

    /// The body that carries this layer in a song note (the drawings as base64; a photo-like drawing is about 70 KB, under the server's 512 KB).
    var noteBody: String? {
        do {
            return String(decoding: try JSONEncoder().encode(Note(ink: InkNote(key: key, capo: capo, lyricsOnly: lyricsOnly, groups: groups))), as: UTF8.self)
        } catch {
            // Another target compiles this file without `PLLog`, so the logger is made here.
            Logger(subsystem: "com.rojcarranza.praiselineup", category: "sync").error(
                "A drawing could not be encoded, so it is not sent: \(error.localizedDescription, privacy: .public)"
            )
            return nil
        }
    }

    /// The drawing a note's body carries, or nil for a note that is not a drawing.
    static func note(in body: String) -> InkNote? { (try? JSONDecoder().decode(Note.self, from: Data(body.utf8)))?.ink }

    init(
        key: String, capo: Int, lyricsOnly: Bool, groups: [InkGroup] = [], noteID: String? = nil, lineupSongID: String? = nil, shared: Bool? = nil,
        replacesNoteID: String? = nil, author: String? = nil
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
    }
}

typealias InkFrames = [InkAnchor: CGRect]

enum InkMath {
    /// The anchor whose piece is nearest to `point`; a piece the point is inside counts as no distance, and the nearest centre breaks a tie.
    static func nearest(to point: CGPoint, in frames: InkFrames) -> InkAnchor? {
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

extension Array where Element == ChartSectionModel {
    /// The chart's sections with repeats folded away, each remembering its place in the song for the ink on it.
    var anchoredToChart: [ChartSectionModel] { anchoredToChart(collapsing: true) }

    /// With `collapsing` false every section keeps its lines, for the chart editor, where each chord has to be in reach; the places stay the same.
    func anchoredToChart(collapsing: Bool) -> [ChartSectionModel] {
        (collapsing ? collapsingRepeats : self).enumerated().map { index, section in
            var s = section
            s.origin = index
            return s
        }
    }
}
