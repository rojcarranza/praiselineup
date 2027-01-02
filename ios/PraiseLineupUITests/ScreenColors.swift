import XCTest

/// A picture of the screen read one point at a time, at the pixel in the point's middle, as sRGB values from 0 to 255.
struct ScreenColors {
    private let pixels: [UInt8]
    private let width: Int
    private let height: Int
    private let scale: CGFloat

    init(_ picture: XCUIScreenshot, of app: XCUIApplication) throws {
        let image = try XCTUnwrap(picture.image.cgImage)
        (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(
            CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.pixels = pixels
        scale = CGFloat(width) / app.frame.width
    }

    func color(at point: CGPoint) -> [Int] {
        let x = min(max(Int(point.x * scale), 0), width - 1)
        let y = min(max(Int(point.y * scale), 0), height - 1)
        let i = (y * width + x) * 4
        return [Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2])]
    }

    /// The contrast of a button's words on its fill. Read in the middle half of `button`, clear of its rounded ends and its rim: the fill is the
    /// colour most of it shows, and the words are the pixel there that differs most from it.
    func wordContrast(in button: CGRect) -> Double {
        let middle = button.insetBy(dx: button.width / 4, dy: button.height / 4)
        var counts: [[Int]: Int] = [:]
        for y in stride(from: middle.minY, to: middle.maxY, by: 1 / scale) {
            for x in stride(from: middle.minX, to: middle.maxX, by: 1 / scale) { counts[color(at: CGPoint(x: x, y: y)), default: 0] += 1 }
        }
        guard let fill = counts.max(by: { $0.value < $1.value })?.key else { return 1 }
        return counts.keys.map { RowTileReading.contrast($0, fill) }.max() ?? 1
    }

    /// Within 4 of each other on every channel. The tint and the card's white differ by 35 on blue, the tint and the page by 16.
    static func alike(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= 4 } }

    /// How the open song's tint covers `row`, a row of a list card whose edges are `left` and `right`: read at the row's padding left of its
    /// words, and compared there with `shut`, a row of the same card that is not open.
    func rowTint(_ row: CGRect, from left: CGFloat, to right: CGFloat, shut: CGRect, alsoInside more: [(String, CGPoint)] = []) -> RowTint {
        let tint = color(at: CGPoint(x: left + 6, y: row.midY))
        // Three points in from each corner of the row, where a tint drawn with rounded corners leaves the card's white.
        let inside =
            [
                ("its top left corner", CGPoint(x: left + 3, y: row.minY + 3)), ("its top right corner", CGPoint(x: right - 3, y: row.minY + 3)),
                ("its bottom left corner", CGPoint(x: left + 3, y: row.maxY - 3)), ("its bottom right corner", CGPoint(x: right - 3, y: row.maxY - 3)),
            ] + more
        let outside = [("left of the card", CGPoint(x: left - 3, y: row.midY)), ("right of the card", CGPoint(x: right + 3, y: row.midY))]
        return RowTint(
            tinted: !Self.alike(tint, color(at: CGPoint(x: left + 6, y: shut.midY))),
            untinted: inside.filter { !Self.alike(color(at: $0.1), tint) }.map(\.0),
            spilled: outside.filter { Self.alike(color(at: $0.1), tint) }.map(\.0))
    }

    struct RowTint {
        /// The row's colour differs from the shut row's.
        let tinted: Bool
        /// The spots inside the row that do not show its tint.
        let untinted: [String]
        /// The spots beside the card that show the tint.
        let spilled: [String]
    }
}
