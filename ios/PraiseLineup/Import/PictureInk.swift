import CoreGraphics

/// The shape of single marks: which strokes belong together, which stand raised and small, and which are taller than any letter.
extension Ink {

    /// The box around all ink connected to `start`. Ink that runs on past `reach` is cut there, or gives nil when `isWhole` is asked for.
    private func connected(to start: [Int], within reach: CGRect, isWhole: Bool, seen: inout Set<Int>) -> CGRect? {
        var stack = start
        var box = CGRect.null
        while let p = stack.popLast() {
            guard seen.insert(p).inserted else { continue }
            let x = p % width
            let y = p / width
            guard reach.contains(CGPoint(x: x, y: y)) else {
                if isWhole { return nil }
                continue
            }
            box = box.union(CGRect(x: x, y: y, width: 1, height: 1))
            for ny in max(0, y - 1)...min(height - 1, y + 1) {
                for nx in max(0, x - 1)...min(width - 1, x + 1) where dark[ny * width + nx] { stack.append(ny * width + nx) }
            }
        }
        return box
    }

    private func pixels(in box: CGRect) -> [Int] {
        let box = box.intersection(CGRect(x: 0, y: 0, width: width, height: height)).integral
        guard !box.isEmpty else { return [] }
        return (Int(box.minY)..<Int(box.maxY)).flatMap { y in (Int(box.minX)..<Int(box.maxX)).map { y * width + $0 } }.filter { dark[$0] }
    }

    /// A cluster grown to the whole marks it is part of. The box of the line under a chord can cover the chord's foot, and an E without its
    /// foot is an F. A mark that runs on into other writing stays as it was cut. A figure raised beside the mark belongs to it.
    func whole(_ cluster: CGRect) -> CGRect {
        var seen = Set<Int>()
        let reach = cluster.insetBy(dx: -cluster.height, dy: -cluster.height)
        let mark = connected(to: pixels(in: cluster), within: reach, isWhole: true, seen: &seen)?.union(cluster) ?? cluster
        let beside = CGRect(x: mark.maxX, y: mark.minY - mark.height * 0.55, width: mark.height * 0.3, height: mark.height)
        // Ink that runs on out of the figure's place is a word above the mark, not a figure.
        let place = CGRect(x: mark.minX, y: beside.minY, width: mark.width + mark.height, height: beside.height)
        seen = []
        guard let figure = connected(to: pixels(in: beside), within: place, isWhole: true, seen: &seen), isRaised(figure, beside: mark) else { return mark }
        return mark.union(figure)
    }

    private func isRaised(_ part: CGRect, beside letter: CGRect) -> Bool {
        part.minX > letter.midX && part.height > letter.height * 0.35 && part.height < letter.height * 1.15
            && part.maxY < letter.maxY - letter.height * 0.2 && part.minY < letter.minY + letter.height * 0.15
    }

    /// The strokes in a box, those that touch as one, from left to right; ink that runs on past the box is cut there.
    func parts(in box: CGRect) -> [CGRect] {
        var seen = Set<Int>()
        return pixels(in: box).compactMap { seen.contains($0) ? nil : connected(to: [$0], within: box, isWhole: false, seen: &seen) }
            .filter { $0.height >= 4 }.sorted { $0.minX < $1.minX }
    }

    /// One mark as it is drawn to be read by itself: pieces of the page and where each goes, in pixels from the mark's top left.
    struct Drawing {
        var pieces: [(from: CGRect, to: CGRect)]
        var size: CGSize
        /// Whether a part of the mark stood raised and small beside a letter, as the 7 of "Em⁷" does.
        var hasRaised: Bool
    }

    /// The mark in `box` with its raised small parts brought down to the line and to the size of its first letter. The text reader leaves
    /// a small raised figure out, or names it a quote mark; at full size it reads it.
    func drawing(of box: CGRect) -> Drawing {
        let parts = parts(in: box).flatMap(cutAtRaised)
        let box = parts.reduce(CGRect.null) { $0.union($1) }.isNull ? box : parts.reduce(CGRect.null) { $0.union($1) }
        let whole = Drawing(pieces: [(box, CGRect(origin: .zero, size: box.size))], size: box.size, hasRaised: false)
        guard let letter = parts.first(where: { $0.height > box.height * 0.4 }) else { return whole }
        let isRaised = { isRaised($0, beside: letter) }
        guard parts.contains(where: isRaised) else { return whole }
        var pieces: [(from: CGRect, to: CGRect)] = []
        var shift = -box.minX
        for part in parts {
            let scale = isRaised(part) ? letter.height / part.height : 1
            let top = isRaised(part) ? letter.minY : part.minY
            pieces.append((part, CGRect(x: part.minX + shift, y: top - box.minY, width: part.width * scale, height: part.height * scale)))
            shift += part.width * (scale - 1)
        }
        return Drawing(pieces: pieces, size: CGSize(width: box.width + shift + box.minX, height: box.height), hasRaised: true)
    }

    /// A letter and the raised figure that touches it ("C²" in a bold print), apart; any other mark as it is. The two meet at a point, and the
    /// figure stands above the letter's head: the arms of an F or the top of a slash do not.
    private func cutAtRaised(_ mark: CGRect) -> [CGRect] {
        guard mark.width > mark.height * 0.7, mark.width < mark.height * 1.3 else { return [mark] }
        let inkIn = { (x: Int) in (Int(mark.minY)..<Int(mark.maxY)).filter { dark[$0 * width + x] } }
        let columns = (Int(mark.minX)..<Int(mark.maxX)).map(inkIn)
        let middle = Int(mark.width * 0.35)..<Int(mark.width * 0.75)
        guard let waist = middle.min(by: { columns[$0].count < columns[$1].count }), CGFloat(columns[waist].count) < mark.height * 0.25 else { return [mark] }
        let sides = [0..<waist, (waist + 1)..<columns.count].map { side -> CGRect in
            let rows = columns[side].joined()
            guard let top = rows.min(), let bottom = rows.max() else { return .null }
            return CGRect(x: Int(mark.minX) + side.lowerBound, y: top, width: side.count, height: bottom - top + 1)
        }
        guard !sides[0].isNull, !sides[1].isNull, isRaised(sides[1], beside: sides[0]), sides[1].minY < sides[0].minY - sides[0].height * 0.15 else {
            return [mark]
        }
        return sides
    }

    /// The bar lines written on a row: near upright strokes much taller than its letters. A slash is no taller than the letters around it,
    /// so the height tells "D | C" from "D/C", which the reader gives the same name.
    func bars(on row: CGRect) -> [ClosedRange<CGFloat>] {
        let area = row.insetBy(dx: 0, dy: -row.height * 0.5).intersection(CGRect(x: 0, y: 0, width: width, height: height)).integral
        guard area.width > 8, area.height > 8 else { return [] }
        // A hand's upright line leans by a pixel or two, so each run may wander over five columns.
        let runs = (Int(area.minX)..<Int(area.maxX)).map { x -> Int in
            var longest = 0
            var run = 0
            for y in Int(area.minY)..<Int(area.maxY) {
                let isInk = (max(0, x - 2)...min(width - 1, x + 2)).contains { dark[y * width + $0] }
                run = isInk ? run + 1 : 0
                longest = max(longest, run)
            }
            return longest
        }
        let peaks = runs.indices.filter { i in
            let near = runs[max(0, i - 8)...min(runs.count - 1, i + 8)]
            return CGFloat(runs[i]) > row.height * 0.35 && near.max() == runs[i] && near.firstIndex(of: runs[i]) == i
        }.map { runs[$0] }.sorted()
        // Two letters are too few to say how tall this hand writes, and beside the strokes of an m those of an A look tall.
        guard peaks.count >= 6 else { return [] }
        let least = CGFloat(peaks[(peaks.count - 1) / 2]) * 1.7
        guard let bar = peaks.first(where: { CGFloat($0) >= least }), let letter = peaks.last(where: { CGFloat($0) < least }), bar * 4 >= letter * 5 else {
            return []
        }
        var bars: [ClosedRange<CGFloat>] = []
        var i = 0
        while i < runs.count {
            guard CGFloat(runs[i]) >= least else {
                i += 1
                continue
            }
            // The stroke ends where the ink beside it is lowest.
            var start = i
            while start > 0, runs[start - 1] < runs[start] { start -= 1 }
            while i + 1 < runs.count, CGFloat(runs[i + 1]) >= least || runs[i + 1] < runs[i] { i += 1 }
            bars.append(area.minX + CGFloat(start)...area.minX + CGFloat(i))
            i += 1
        }
        return bars
    }
}
