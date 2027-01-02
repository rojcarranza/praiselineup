import ChordKit
import Domain
import PencilKit

/// Domain uses no UI framework (it builds for the Mac's own tests too), so the PencilKit half of `InkMath` sits with the canvas that draws it.
extension InkMath {
    /// The drawing, in canvas points, of every group whose section is on this page.
    static func compose(_ groups: [InkGroup], frames: InkFrames, words: InkWords = InkWords(), unit: CGFloat) -> PKDrawing {
        var drawing = PKDrawing()
        for group in groups {
            guard let at = placement(of: group, frames: frames, words: words, unit: unit), let stored = try? PKDrawing(data: group.drawing) else { continue }
            drawing.append(stored.transformed(using: CGAffineTransform(translationX: at.origin.x, y: at.origin.y).scaledBy(x: at.unit, y: at.unit)))
        }
        return drawing
    }

    /// The groups for a drawing in canvas points: each stroke goes to the word it was drawn by (`places`).
    static func groups(of drawing: PKDrawing, frames: InkFrames, words: InkWords = InkWords(), unit: CGFloat) -> [InkGroup] {
        var strokes: [InkPlace: [PKStroke]] = [:]
        for (stroke, place) in zip(drawing.strokes, places(of: drawing.strokes.map(\.renderBounds), frames: frames, words: words)) {
            if let place { strokes[place, default: []].append(stroke) }
        }
        return strokes.sorted { $0.key.order < $1.key.order }.compactMap { place, list in
            let frame = words.frames[place]
            guard let origin = frames[place.anchor]?.origin ?? frame?.room.origin else { return nil }
            let scaled = PKDrawing(strokes: list).transformed(using: CGAffineTransform(scaleX: 1 / unit, y: 1 / unit).translatedBy(x: -origin.x, y: -origin.y))
            var group = InkGroup(anchor: place.anchor, drawing: scaled.dataRepresentation())
            if let frame, let word = place.word {
                group.word = InkWord(
                    index: word, x: (frame.hold.x - origin.x) / unit, y: (frame.hold.y - origin.y) / unit,
                    letters: frame.measure(letters: words.letters) / unit)
            }
            return group
        }
    }
}
