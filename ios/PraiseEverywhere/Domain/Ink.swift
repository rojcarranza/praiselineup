import Foundation
import PencilKit

// Ink drawn on a song's chart (PLS-107 piece 1). The chart is not a fixed page: it is fitted again whenever the key, capo, text size,
// columns or screen change. So a stroke is not kept where it was drawn, but at the chord-and-syllable piece nearest to it, with its
// offset from that piece in text sizes. Each re-fit puts the ink back beside the same word. Kept on this device only.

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

    func matches(key: String, capo: Int, lyricsOnly: Bool) -> Bool { self.key == key && self.capo == capo && self.lyricsOnly == lyricsOnly }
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

    /// The layers drawn in some other key, capo or view, for the badge that takes you back to them.
    func otherInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkLayer? {
        state.ink?[songID]?.first { !$0.groups.isEmpty && !$0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) && $0.lyricsOnly == lyricsOnly }
    }

    func setInk(_ groups: [InkGroup], for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        mutate { state in
            var layers = state.ink?[songID] ?? []
            if let i = layers.firstIndex(where: { $0.matches(key: key, capo: capo, lyricsOnly: lyricsOnly) }) {
                layers[i].groups = groups
            } else if !groups.isEmpty {
                layers.append(InkLayer(key: key, capo: capo, lyricsOnly: lyricsOnly, groups: groups))
            }
            layers.removeAll { $0.groups.isEmpty }
            var all = state.ink ?? [:]
            all[songID] = layers.isEmpty ? nil : layers
            state.ink = all.isEmpty ? nil : all
        }
    }
}

extension Array where Element == ChartSectionModel {
    /// The chart's sections with repeats folded away, each remembering its place in the song for the ink on it.
    var anchoredToChart: [ChartSectionModel] {
        collapsingRepeats.enumerated().map { index, section in var s = section; s.origin = index; return s }
    }
}
