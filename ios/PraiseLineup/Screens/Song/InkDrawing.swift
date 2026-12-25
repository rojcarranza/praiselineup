import ChordKit
import Domain
import PencilKit

/// Domain uses no UI framework (it builds for the Mac's own tests too), so the PencilKit half of `InkMath` sits with the canvas that draws it.
extension InkMath {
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
}
