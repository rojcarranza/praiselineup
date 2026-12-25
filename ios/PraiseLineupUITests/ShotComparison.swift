import ImageIO
import UIKit
import UniformTypeIdentifiers

/// A picture reduced for comparing: grey, a quarter of the screen's size in each direction, with the status bar left out.
/// Reducing keeps the approved pictures small (tens of kilobytes) and makes the check about layout, not about single pixels.
struct ShotGrey {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    /// The grey every pixel left out of the comparison takes, such as the status bar's, so the clock and the signal never decide a result.
    static let masked: UInt8 = 128
    static let factor = 4

    /// Reduces a PNG of the whole screen. `statusBarPoints` is the height of the status bar and `homeIndicatorPoints` the band the home
    /// indicator sits in at the bottom (it changes grey between runs), both in points; `scale` is the screen's scale.
    /// `keyboardTopPoints` leaves out everything from there down: the system draws the on-screen keys, and which keyboards a simulator
    /// has decides whether they carry a globe key and a language label.
    static func reduce(
        png: Data, statusBarPoints: CGFloat, homeIndicatorPoints: CGFloat = 22, keyboardTopPoints: CGFloat? = nil, scale: CGFloat
    ) -> ShotGrey? {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let w = image.width
        let h = image.height
        var full = [UInt8](repeating: 0, count: w * h)
        let drawn = full.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        let f = factor
        let rw = w / f
        let rh = h / f
        let maskedRows = Int((statusBarPoints * scale / CGFloat(f)).rounded(.up))
        var out = [UInt8](repeating: masked, count: rw * rh)
        let bottomRows = Int((homeIndicatorPoints * scale / CGFloat(f)).rounded(.up))
        var end = rh - bottomRows
        if let keyboardTopPoints { end = min(end, Int(keyboardTopPoints * scale / CGFloat(f))) }
        for y in maskedRows..<max(maskedRows, end) {
            for x in 0..<rw {
                var sum = 0
                for dy in 0..<f { for dx in 0..<f { sum += Int(full[(y * f + dy) * w + x * f + dx]) } }
                out[y * rw + x] = UInt8(sum / (f * f))
            }
        }
        return ShotGrey(width: rw, height: rh, pixels: out)
    }

    /// Reads a reduced picture back from the PNG `png()` wrote.
    static func read(png: Data) -> ShotGrey? {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let w = image.width
        let h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? ShotGrey(width: w, height: h, pixels: pixels) : nil
    }

    /// The reduced picture as a grey PNG.
    func png() -> Data? {
        var copy = pixels
        let image: CGImage? = copy.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?.makeImage()
        }
        guard let image else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// How an approved picture and a new one compare.
struct ShotVerdict {
    /// Pixels whose grey differs by more than `ShotComparison.level`.
    let changed: Int
    let total: Int
    let sameSize: Bool
    /// The smallest box holding every changed pixel, in the reduced picture's pixels.
    let box: CGRect?
    /// A grey picture of the differences, bright where they are, when the sizes match.
    let difference: ShotGrey?

    var passes: Bool { sameSize && Double(changed) <= Double(total) * ShotComparison.allowedFraction }
    var summary: String {
        guard sameSize else { return "the picture is a different size from the approved one" }
        let percent = String(format: "%.2f", Double(changed) / Double(max(total, 1)) * 100)
        guard let box else { return "identical" }
        return
            "\(changed) of \(total) reduced pixels differ (\(percent) percent, over \(String(format: "%.2f", ShotComparison.allowedFraction * 100)) allowed), inside x \(Int(box.minX))...\(Int(box.maxX)), y \(Int(box.minY))...\(Int(box.maxY))"
    }
}

enum ShotComparison {
    /// A grey step this size or smaller is the same: the reduced pictures of one screen differ by a few steps where text is anti-aliased.
    static let level = 40
    /// A layout change (a line wrapping, a button moving, a row growing) moves far more than this share of the reduced picture.
    static let allowedFraction = 0.001

    static func compare(approved: ShotGrey, new: ShotGrey) -> ShotVerdict {
        let total = new.width * new.height
        guard approved.width == new.width, approved.height == new.height else {
            return ShotVerdict(changed: total, total: total, sameSize: false, box: nil, difference: nil)
        }
        var changed = 0
        var diff = [UInt8](repeating: 0, count: total)
        var minX = Int.max
        var minY = Int.max
        var maxX = -1
        var maxY = -1
        for y in 0..<new.height {
            for x in 0..<new.width {
                let i = y * new.width + x
                let d = abs(Int(approved.pixels[i]) - Int(new.pixels[i]))
                diff[i] = UInt8(min(255, d * 4))
                if d > level {
                    changed += 1
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                    minY = min(minY, y)
                    maxY = max(maxY, y)
                }
            }
        }
        let box = changed > 0 ? CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY) : nil
        return ShotVerdict(changed: changed, total: total, sameSize: true, box: box, difference: ShotGrey(width: new.width, height: new.height, pixels: diff))
    }
}
