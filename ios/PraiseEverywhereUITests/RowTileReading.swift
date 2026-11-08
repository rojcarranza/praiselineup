import XCTest

/// The list row icon tiles filled with the design's accent on a picture of the screen, each with how its glyph reads against it.
///
/// Apple's accessibility audit does not read an icon against its tile: it passed dark mode's white glyph on lime at 1.3:1 (PLS-91).
/// So the audit reads them here. A tile is a run of the accent about 30 points square, found on a one-point grid; its glyph is the
/// pixel inside it, read at full resolution, that differs most from the accent, so the edge pixels the glyph's smoothing blends with
/// the tile never decide the reading.
struct RowTileReading {
    let frame: CGRect
    let ratio: Double

    /// `dark` reads the accent the app draws in dark mode, otherwise the light one.
    static func tiles(on picture: XCUIScreenshot, of app: XCUIApplication, dark: Bool) throws -> [RowTileReading] {
        let accent = try designAccent(dark: dark)
        let image = try XCTUnwrap(picture.image.cgImage)
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        func rgb(_ x: Int, _ y: Int) -> [Int] { let i = (y * width + x) * 4; return [Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2])] }
        func isAccent(_ c: [Int]) -> Bool { zip(c, accent).allSatisfy { abs($0 - $1) <= 8 } }

        // The accent on a one-point grid, then each run of it as one region.
        let scale = CGFloat(width) / app.frame.width
        let (columns, rows) = (Int(CGFloat(width) / scale), Int(CGFloat(height) / scale))
        // The pixel at the middle of a point, across and down.
        func across(_ point: Int) -> Int { min(Int((CGFloat(point) + 0.5) * scale), width - 1) }
        func down(_ point: Int) -> Int { min(Int((CGFloat(point) + 0.5) * scale), height - 1) }
        var marked = (0..<rows).map { y in (0..<columns).map { x in isAccent(rgb(across(x), down(y))) } }
        var found: [RowTileReading] = []
        for y0 in 0..<rows { for x0 in 0..<columns where marked[y0][x0] {
            var stack = [(x0, y0)], count = 0, box = (minX: x0, minY: y0, maxX: x0, maxY: y0)
            marked[y0][x0] = false
            while let (x, y) = stack.popLast() {
                count += 1
                box = (min(box.minX, x), min(box.minY, y), max(box.maxX, x), max(box.maxY, y))
                for (nx, ny) in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] where nx >= 0 && ny >= 0 && nx < columns && ny < rows && marked[ny][nx] {
                    marked[ny][nx] = false
                    stack.append((nx, ny))
                }
            }
            let (w, h) = (box.maxX - box.minX + 1, box.maxY - box.minY + 1)
            // A row tile is 30 points square (Lists.swift); a filled button or switch in the accent is wider, a check mark smaller.
            guard (26...34).contains(w), (26...34).contains(h), count * 10 >= w * h * 4 else { continue }
            // The glyph sits in the tile's middle, clear of its rounded corners.
            var worst = 1.0
            for py in down(box.minY + h / 4)...down(box.maxY - h / 4) { for px in across(box.minX + w / 4)...across(box.maxX - w / 4) {
                worst = max(worst, contrast(rgb(px, py), accent))
            } }
            found.append(RowTileReading(frame: CGRect(x: box.minX, y: box.minY, width: w, height: h), ratio: worst))
        } }
        return found
    }

    /// WCAG 2's contrast ratio of two sRGB colours.
    static func contrast(_ a: [Int], _ b: [Int]) -> Double {
        func luminance(_ c: [Int]) -> Double {
            let linear = c.map { v -> Double in let s = Double(v) / 255; return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// The accent as the app draws it, read from the app's generated tokens (`--accent` in the delivered CSS), so a new accent needs no
    /// change here.
    private static func designAccent(dark: Bool) throws -> [Int] {
        let tokens = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("PraiseEverywhere/DesignSystem/Tokens/DesignTokens.generated.swift")
        let lines = try String(contentsOf: tokens, encoding: .utf8).components(separatedBy: "\n")
        let theme = try XCTUnwrap(lines.firstIndex { $0.contains("static let \(dark ? "dark" : "light"):") }, "no \(dark ? "dark" : "light") theme in \(tokens.path)")
        let line = try XCTUnwrap(lines[theme...].first { $0.contains("\"accent\": PEColorValue(") }, "no accent in \(tokens.path)")
        let numbers = line.split { !$0.isNumber }.compactMap { Int($0) }
        XCTAssertGreaterThanOrEqual(numbers.count, 3, "accent line unreadable: \(line)")
        return Array(numbers.prefix(3))
    }
}
