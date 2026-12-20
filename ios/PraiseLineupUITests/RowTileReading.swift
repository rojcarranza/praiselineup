import XCTest

/// The list row icon tiles on a picture of the screen, in whatever colour, each with how its glyph reads against it.
///
/// Apple's accessibility audit does not read an icon against its tile: it passed dark mode's white glyph on lime at 1.3:1 (PLS-91) and white
/// on dawn gold at 2.9:1 (PLS-147). So the audit reads them here. A tile is a run of one colour about 30 points square with rounded corners,
/// found on a one-point grid; its glyph is the pixel inside it, read at full resolution, that differs most from the tile's colour, so the
/// edge pixels the glyph's smoothing blends with the tile never decide the reading.
struct RowTileReading {
    /// Where the tile sits, in points.
    let frame: CGRect
    /// The tile's colour, as sRGB values from 0 to 255.
    let color: [Int]
    let ratio: Double

    /// The colour as the design's CSS writes it, for a failure message.
    var hex: String { "#" + color.map { String(format: "%02X", $0) }.joined() }

    static func tiles(on picture: XCUIScreenshot, of app: XCUIApplication) throws -> [RowTileReading] {
        let image = try XCTUnwrap(picture.image.cgImage)
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(
            CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        func rgb(_ x: Int, _ y: Int) -> [Int] {
            let i = (y * width + x) * 4
            return [Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2])]
        }

        // Each point's colour, read at the pixel in its middle, packed as 0xRRGGBB.
        let scale = CGFloat(width) / app.frame.width
        let (columns, rows) = (Int(CGFloat(width) / scale), Int(CGFloat(height) / scale))
        func across(_ point: Int) -> Int { min(Int((CGFloat(point) + 0.5) * scale), width - 1) }
        func down(_ point: Int) -> Int { min(Int((CGFloat(point) + 0.5) * scale), height - 1) }
        var grid = [Int](repeating: 0, count: columns * rows)
        for y in 0..<rows {
            for x in 0..<columns {
                let c = rgb(across(x), down(y))
                grid[y * columns + x] = c[0] << 16 | c[1] << 8 | c[2]
            }
        }
        func near(_ a: Int, _ b: Int) -> Bool {
            abs((a >> 16) - (b >> 16)) <= 8 && abs((a >> 8 & 255) - (b >> 8 & 255)) <= 8 && abs((a & 255) - (b & 255)) <= 8
        }

        // Each run of one colour as a region: the points joined to its first point that stay within 8 of that point's colour.
        var region = [Int](repeating: -1, count: columns * rows)
        var found: [RowTileReading] = []
        var id = 0
        for start in grid.indices where region[start] < 0 {
            defer { id += 1 }
            let seed = grid[start]
            region[start] = id
            var stack = [start]
            var count = 0
            var (minX, minY, maxX, maxY) = (start % columns, start / columns, start % columns, start / columns)
            while let i = stack.popLast() {
                count += 1
                let (x, y) = (i % columns, i / columns)
                (minX, minY, maxX, maxY) = (min(minX, x), min(minY, y), max(maxX, x), max(maxY, y))
                func join(_ n: Int) {
                    if region[n] < 0, near(grid[n], seed) {
                        region[n] = id
                        stack.append(n)
                    }
                }
                if x + 1 < columns { join(i + 1) }
                if x > 0 { join(i - 1) }
                if y + 1 < rows { join(i + columns) }
                if y > 0 { join(i - columns) }
            }
            let (w, h) = (maxX - minX + 1, maxY - minY + 1)
            // A row tile is 30 points square (Lists.swift), drawn a little smaller on a sheet; a filled button or switch is wider, a check
            // mark smaller, and a song's key badge, which a sheet's dimmed page behind it shows, wider than it is tall.
            guard (26...34).contains(w), (26...34).contains(h), abs(w - h) <= 2, count * 10 >= w * h * 4 else { continue }
            // Its corners are rounded and its sides straight: the tile fills most of the band three points in from its edges, where a round
            // button such as the stepper's minus fills under half.
            let band = (minY...maxY).flatMap { y in (minX...maxX).map { x in (x, y) } }
                .filter { x, y in min(x - minX, maxX - x, y - minY, maxY - y) < 3 }
            guard band.filter({ x, y in region[y * columns + x] == id }).count * 100 >= band.count * 65 else { continue }
            // The tile's colour is the one most of its points show, so a point on its smoothed edge that started the run does not decide it.
            var counts: [Int: Int] = [:]
            for y in minY...maxY { for x in minX...maxX where region[y * columns + x] == id { counts[grid[y * columns + x], default: 0] += 1 } }
            let packed = counts.max { $0.value < $1.value }?.key ?? seed
            let color = [packed >> 16, packed >> 8 & 255, packed & 255]
            // The glyph sits in the tile's middle, clear of its rounded corners.
            var strongest = 1.0
            for py in down(minY + h / 4)...down(maxY - h / 4) {
                for px in across(minX + w / 4)...across(maxX - w / 4) {
                    strongest = max(strongest, contrast(rgb(px, py), color))
                }
            }
            found.append(RowTileReading(frame: CGRect(x: minX, y: minY, width: w, height: h), color: color, ratio: strongest))
        }
        return found
    }

    /// WCAG 2's contrast ratio of two sRGB colours.
    static func contrast(_ a: [Int], _ b: [Int]) -> Double {
        func luminance(_ c: [Int]) -> Double {
            let linear = c.map { v -> Double in
                let s = Double(v) / 255
                return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
