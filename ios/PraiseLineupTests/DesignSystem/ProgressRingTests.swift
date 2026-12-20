// settings, the progress ring's count on one line inside the ring at every text size, read from pictures of the ring
// as the import overlay draws it (`ProgressRingTests`)

import SwiftUI
import Testing
import Vision

@testable import PraiseLineup

/// Intent (issue #154): "the ring shows counts like 122/198 on one line, inside the ring, at every text size." Reading a folder of
/// 198 song files, the import overlay's ring drew "122/19" with the "8" on a second line. Each test draws the ring as the overlay
/// does, on the overlay's background, and reads the picture as a person would.
///
/// Only the drawing needs the main actor. Reading a picture's text takes about a hundred times as long and keeps off it, and the sizes
/// go one at a time: every main actor test's time limit runs while it waits for the main actor.
struct ProgressRingTests {
    /// The size the import overlay draws its ring at (`LibraryScreen`).
    private static let overlaySize: CGFloat = 56

    /// Counts the overlay showed while reading the church's 198-file Worship Chords folder: the widest under 100, which reached the
    /// stroke, one the recording showed broken, and the last.
    @Test(.serialized, arguments: DynamicTypeSize.allCases)
    func aCountOfAFolderOf198FilesReadsOnOneLineInsideTheRing(typeSize: DynamicTypeSize) async throws {
        for (done, total) in [(99, 198), (122, 198), (198, 198)] {
            let picture = try await Self.picture(of: PLProgressRing(value: done, total: total, size: Self.overlaySize), at: typeSize)
            #expect(try Self.lines(in: picture) == ["\(done)/\(total)"], "\(done)/\(total) at \(typeSize) does not read as one line")
            #expect(Self.inkOutsideTheRing(in: picture) == 0, "\(done)/\(total) at \(typeSize) reaches past the inside of the ring")
        }
    }

    /// The ring drawn at three times the screen's points, on the overlay's background, in light mode, on the CPU (`cpuPicture`).
    @MainActor private static func picture(of ring: PLProgressRing, at typeSize: DynamicTypeSize) throws -> CGImage {
        try #require(
            cpuPicture(
                of: ring.background(PLColor.surfaceRaised)
                    .environment(\.dynamicTypeSize, typeSize).environment(\.colorScheme, .light), scale: 3))
    }

    /// The lines of text the picture shows.
    private nonisolated static func lines(in picture: CGImage) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: picture).perform([request])
        return request.results?.compactMap { $0.topCandidates(1).first?.string.replacingOccurrences(of: " ", with: "") } ?? []
    }

    /// How many of the count's pixels lie outside the circle the ring's stroke encloses. The stroke's grey and green are lighter than
    /// the count's near-black, so a dark pixel is the count's. The inside is read off the picture: down the middle from the top, the
    /// first background pixel after the stroke.
    private nonisolated static func inkOutsideTheRing(in picture: CGImage) -> Int {
        let width = picture.width
        let height = picture.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let i = (y * width + x) * 4
            return (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
        }
        let isBackground = { (x: Int, y: Int) in
            let (r, g, b) = rgb(x, y)
            return min(r, g, b) > 245
        }
        let isInk = { (x: Int, y: Int) in
            let (r, g, b) = rgb(x, y)
            return max(r, g, b) < 100
        }
        var y = 0
        while y < height / 2 && isBackground(width / 2, y) { y += 1 }
        while y < height / 2 && !isBackground(width / 2, y) { y += 1 }
        let center = (x: Double(width) / 2, y: Double(height) / 2)
        let inside = Double(height) / 2 - Double(y)
        var outside = 0
        for py in 0..<height {
            for px in 0..<width where isInk(px, py) && hypot(Double(px) + 0.5 - center.x, Double(py) + 0.5 - center.y) > inside {
                outside += 1
            }
        }
        return outside
    }
}
