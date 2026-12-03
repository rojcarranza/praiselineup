import UIKit
import XCTest

@testable import PraiseLineup

/// A typed chord sheet scanned on a Mac (PLS-939, "On a Mac, a scanned sheet's line ends move to the verse end"). The Mac's text
/// reader returns its own line boxes: a lyric line with g, y or a comma measures about 1.6 times a chord's height, and on a page set
/// tighter it reads a chord row, a lyric line and the next chord row as one line. The simulator's reader does neither, so these tests
/// replay what the Mac's reader returned for the same pictures, recorded in points of a 612-point-wide A4 page, y from the top.
final class PictureSheetMacReadingTests: XCTestCase {
    /// A4 at 300 dots an inch, as the pictures were drawn, in points of the 612-point-wide page the chart reads.
    private static let page = CGSize(width: 612, height: 612 * 3508 / 2480)

    /// One line as the Mac's reader returned it: its box, and each word's left and right edge and height. The word boxes' tops were not
    /// recorded, so each word sits centred on its line's box. A line recorded without its words has them spread over its box by letter
    /// count, as the sheet's typewriter font spreads them.
    private static func mac(
        _ text: String, _ minX: CGFloat, _ maxX: CGFloat, y: CGFloat, h: CGFloat, words: [(CGFloat, CGFloat, CGFloat)]? = nil,
        reread: Bool = false
    ) -> PictureSheet.Line {
        let tokens = text.split(separator: " ").map(String.init)
        let step = (maxX - minX) / CGFloat(text.count)
        var spread: [(CGFloat, CGFloat, CGFloat)] = []
        var at = 0
        for token in tokens {
            at = text.distance(from: text.startIndex, to: text.range(of: token, range: text.index(text.startIndex, offsetBy: at)..<text.endIndex)!.lowerBound)
            spread.append((minX + step * CGFloat(at), minX + step * CGFloat(at + token.count), h))
            at += token.count
        }
        let boxes = words ?? spread
        precondition(boxes.count == tokens.count, "one box per word of \(text)")
        var letters: [PictureSheet.Letter] = []
        var placed: [(text: String, rect: CGRect)] = []
        for (k, (token, box)) in zip(tokens, boxes).enumerated() {
            if k > 0 { letters.append(.init(char: " ", minX: -1, maxX: -1)) }
            let rect = CGRect(x: box.0, y: y + (h - box.2) / 2, width: box.1 - box.0, height: box.2)
            placed.append((token, rect))
            let width = rect.width / CGFloat(token.count)
            for (i, char) in token.enumerated() {
                letters.append(.init(char: char, minX: rect.minX + width * CGFloat(i), maxX: rect.minX + width * CGFloat(i + 1)))
            }
        }
        var line = PictureSheet.Line(text: text, letters: letters, minX: minX, maxX: maxX, minY: y, maxY: y + h, confidence: 1, words: placed)
        line.reread = reread
        return line
    }

    /// The drawn Amazing Grace sheet from the Mac check (A4, Courier), as PictureSheet.readLines returned it on a Mac: the whole-page
    /// look and the chords the second look found.
    private static let drawnSheet: [PictureSheet.Line] = [
        mac("Amazing Grace", 48.6, 172.5, y: 62.7, h: 18.7, words: [(48.6, 120.0, 17.0), (121.4, 172.5, 16.4)]),
        mac("John Newton", 49.0, 153.3, y: 83.0, h: 12.7),
        mac("Verse 1", 49.0, 114.4, y: 122.1, h: 11.3),
        mac("G", 49.0, 59.1, y: 140.9, h: 11.3), mac("C", 266.4, 279.0, y: 140.9, h: 11.3),
        mac("G", 369.5, 380.8, y: 140.9, h: 11.3), mac("G7", 162.1, 181.0, y: 140.9, h: 11.3),
        mac(
            "Amazing grace, how sweet the sound", 49.0, 370.7, y: 158.4, h: 17.8,
            words: [(49.0, 120.2, 17.8), (122.4, 184.6, 17.8), (186.8, 222.3, 17.8), (224.6, 280.1, 17.8), (282.3, 317.8, 17.8), (320.1, 370.7, 17.8)]),
        mac("G", 49.0, 59.1, y: 178.7, h: 12.6), mac("D", 292.8, 305.4, y: 178.7, h: 11.3),
        mac(
            "That saved a wretch like me", 49.0, 305.4, y: 197.5, h: 12.7,
            words: [(49.0, 93.2, 12.7), (94.7, 149.8, 12.6), (151.4, 167.1, 12.6), (168.7, 234.7, 12.6), (236.3, 280.4, 12.6), (281.9, 305.4, 12.7)]),
        mac("G", 371.4, 381.3, y: 216.4, h: 10.5), mac("C", 267.5, 277.0, y: 216.4, h: 11.0),
        mac("G7", 150.8, 170.9, y: 216.4, h: 12.6), mac("G", 47.8, 59.1, y: 216.4, h: 12.6),
        mac(
            "I once was lost, but now am found", 49.0, 361.9, y: 235.2, h: 17.8,
            words: [
                (49.0, 62.4, 17.8), (64.7, 109.1, 17.8), (111.3, 149.1, 17.8), (151.3, 202.4, 17.8), (204.6, 242.3, 17.8), (244.6, 280.1, 17.8),
                (282.3, 309.0, 17.8), (311.2, 361.9, 17.8),
            ]),
        mac("G", 286.5, 295.9, y: 254.3, h: 11.0), mac("G", 49.3, 59.3, y: 254.3, h: 11.0), mac("D", 162.1, 172.2, y: 255.4, h: 11.3),
        mac(
            "was blind, but now I see", 49.0, 276.5, y: 272.9, h: 17.8,
            words: [(49.0, 80.2, 17.8), (82.4, 146.8, 17.8), (149.1, 184.6, 17.8), (186.8, 224.6, 17.8), (226.8, 242.3, 17.8), (244.6, 276.5, 17.8)]),
    ]

    /// A two-column sheet, a verse in each column, as PictureSheet.readLines returned it on a Mac.
    private static let twoColumnSheet: [PictureSheet.Line] = [
        mac(
            "Amazing Grace (two columns)", 48.9, 240.1, y: 61.3, h: 13.2,
            words: [(48.9, 101.8, 11.8), (103.1, 146.2, 11.6), (147.5, 180.9, 11.5), (182.2, 240.1, 11.8)]),
        mac("John Newton", 50.3, 128.2, y: 78.0, h: 8.9),
        mac("verse l", 50.2, 98.1, y: 121.6, h: 9.6), mac("Verse 2", 320.4, 370.8, y: 121.7, h: 10.7),
        mac("G7", 133.2, 148.3, y: 135.9, h: 8.8), mac("C", 491.6, 497.7, y: 137.0, h: 7.4, reread: true), mac("C", 212.4, 219.9, y: 137.2, h: 8.8),
        mac("G", 49.0, 57.8, y: 137.2, h: 8.8), mac("G7", 418.5, 433.6, y: 137.2, h: 8.8), mac("G", 319.2, 328.0, y: 137.2, h: 10.1),
        mac(
            "Amazing grace, how sweet", 50.3, 219.9, y: 151.0, h: 12.6,
            words: [(50.3, 102.3, 12.6), (103.8, 151.0, 12.6), (152.6, 179.3, 12.6), (180.9, 219.9, 12.6)]),
        mac(
            "Iwas grace that taught my", 320.5, 497.6, y: 151.0, h: 11.4,
            words: [(320.5, 351.8, 11.4), (353.2, 394.3, 11.4), (395.8, 429.8, 11.4), (431.2, 479.5, 11.4), (480.9, 497.6, 11.4)]),
        mac("G", 319.2, 328.0, y: 164.8, h: 10.1), mac("D", 448.6, 456.1, y: 165.5, h: 8.0), mac("G", 49.0, 57.8, y: 166.1, h: 7.5),
        mac("D", 173.4, 184.7, y: 166.1, h: 8.8),
        mac("the sound that saved", 50.3, 192.3, y: 179.9, h: 8.9, words: [(50.3, 74.8, 8.9), (75.9, 117.0, 8.9), (118.1, 152.5, 8.9), (153.6, 192.3, 8.9)]),
        mac(
            "heart to fear, and grace", 320.5, 491.4, y: 179.9, h: 11.4,
            words: [(320.5, 358.9, 11.4), (360.3, 380.2, 11.4), (381.6, 422.7, 11.4), (424.1, 451.1, 11.4), (452.5, 491.4, 11.4)]),
        mac("C", 467.5, 477.5, y: 193.8, h: 8.8), mac("G", 320.5, 328.0, y: 193.8, h: 8.8), mac("G7", 121.9, 142.0, y: 193.8, h: 8.8),
        mac("G7", 403.4, 421.0, y: 193.8, h: 8.8), mac("G", 47.8, 57.8, y: 193.8, h: 10.1), mac("C", 183.8, 191.3, y: 194.0, h: 8.5),
        mac(
            "I once was lost, but", 50.3, 192.3, y: 207.5, h: 12.7,
            words: [(50.3, 58.2, 12.7), (59.8, 94.4, 12.6), (96.0, 122.7, 12.6), (124.3, 163.6, 12.6), (165.2, 192.3, 12.7)]),
        mac(
            "my fears relieved, how", 319.2, 477.5, y: 207.5, h: 12.7,
            words: [(319.2, 338.0, 12.7), (339.5, 380.4, 12.6), (382.0, 451.2, 12.6), (452.8, 477.5, 12.7)]),
        mac("D", 398.3, 406.2, y: 222.4, h: 8.5), mac("D", 106.8, 120.6, y: 222.7, h: 7.5), mac("G", 167.1, 178.4, y: 222.7, h: 7.5),
        mac("G", 47.8, 57.8, y: 222.7, h: 8.8), mac("G", 319.2, 329.2, y: 222.7, h: 10.1), mac("G", 475.0, 485.1, y: 222.7, h: 10.1),
        mac(
            "now am found, was blind", 49.0, 213.6, y: 236.6, h: 12.7,
            words: [(49.0, 74.3, 12.7), (75.9, 94.7, 12.6), (96.3, 143.5, 12.6), (145.1, 171.8, 12.6), (173.4, 213.6, 12.7)]),
        mac(
            "precious did that grace", 320.5, 483.8, y: 236.6, h: 11.3,
            words: [(320.5, 380.2, 11.3), (381.6, 409.4, 11.1), (410.8, 444.1, 11.1), (445.5, 483.8, 11.3)]),
    ]

    private static let drawnSheetLyrics = [
        "Amazing grace, how sweet the sound", "That saved a wretch like me", "I once was lost, but now am found", "was blind, but now I see",
    ]

    private func lyrics(_ reading: PictureSheet.Reading) -> [String] {
        reading.sections.flatMap(\.lines).map(\.lyrics).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// The chords of each chart line that has any, left to right.
    private func chordRows(_ reading: PictureSheet.Reading) -> [[String]] {
        reading.sections.flatMap(\.lines).map { $0.segments.compactMap(\.chord) }.filter { !$0.isEmpty }
    }

    /// Intent (PLS-939): the drawn sheet the Mac read keeps every lyric line whole with its own chords. The Mac measured three of its
    /// four lyric lines taller than 1.4 usual lines, and the chart cut each into words although all its words sit on one row.
    func testTheMacsReadingOfTheDrawnSheetKeepsEveryLyricLineWhole() throws {
        let reading = try XCTUnwrap(PictureSheet.chart(pages: [(Self.drawnSheet, Self.page)], previews: []))
        XCTAssertEqual(lyrics(reading), Self.drawnSheetLyrics)
        XCTAssertEqual(chordRows(reading), [["G", "G7", "C", "G"], ["G", "D"], ["G", "G7", "C", "G"], ["G", "D", "G"]])
    }

    /// Intent (PLS-939): the spaces between the words of a typed sheet line up down the page, and that line of spaces is not the gap
    /// between two columns; a sheet whose columns are a real gap apart still reads as two. The drawn sheet's lyric lines are given
    /// word by word, each word its own line, so the spaces show as gaps between lines.
    func testLinedUpWordSpacesAreNotAColumnGapButARealGapIs() throws {
        let wordByWord = Self.drawnSheet.flatMap { line -> [PictureSheet.Line] in
            guard line.words.count > 2 else { return [line] }
            return line.words.map { word in
                Self.mac(
                    word.text, word.rect.minX, word.rect.maxX, y: line.minY, h: line.maxY - line.minY,
                    words: [(word.rect.minX, word.rect.maxX, word.rect.height)])
            }
        }
        let one = try XCTUnwrap(PictureSheet.chart(pages: [(wordByWord, Self.page)], previews: []))
        XCTAssertEqual(lyrics(one), Self.drawnSheetLyrics, "one column: each lyric line whole, in order")

        let two = try XCTUnwrap(PictureSheet.chart(pages: [(Self.twoColumnSheet, Self.page)], previews: []))
        XCTAssertEqual(
            lyrics(two),
            [
                "Amazing grace, how sweet", "the sound that saved", "I once was lost, but", "now am found, was blind",
                "Iwas grace that taught my", "heart to fear, and grace", "my fears relieved, how", "precious did that grace",
            ],
            "two columns: the left verse, then the right")
    }

    /// The same sheet set closer, drawn as the Mac check drew it, 2480 by 3508 pixels.
    private static func tighterSheet() -> CGImage? {
        let text = """
            Amazing Grace
            John Newton

            Verse 1
            G           G7         C          G
            Amazing grace, how sweet the sound
            G                         D
            That saved a wretch like me
            G          G7          C          G
            I once was lost, but now am found
            G           D            G
            Was blind, but now I see
            """
        let size = CGSize(width: 2480, height: 3508)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let font = UIFont(name: "Courier", size: 64) ?? UIFont.monospacedSystemFont(ofSize: 64, weight: .regular)
            NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.black])
                .draw(in: CGRect(x: 200, y: 240, width: size.width - 400, height: size.height - 480))
        }.cgImage
    }

    /// The Mac reader's whole-page look at the tighter sheet. Its fourth lyric observation is 45 points tall: the chord row above
    /// "I once was lost", that line and the chord row below read as one line, with a stray "n".
    private static let tighterSheetFirstLook: [PictureSheet.Line] = [
        mac("Amazing Grace", 49.0, 172.2, y: 61.7, h: 15.1, words: [(49.0, 120.6, 15.1), (122.5, 172.2, 15.1)]),
        mac("John Newton", 49.0, 153.3, y: 78.0, h: 11.4),
        mac("Verse 1", 49.0, 114.4, y: 109.5, h: 11.3),
        mac("G", 49.0, 59.1, y: 124.6, h: 12.6), mac("G7", 162.1, 181.0, y: 124.6, h: 12.6),
        mac(
            "Amazing grace, how sweet the sound", 48.9, 370.8, y: 139.5, h: 18.7,
            words: [(48.9, 119.3, 17.6), (121.3, 185.2, 17.3), (187.3, 223.6, 17.2), (225.6, 281.0, 17.3), (283.1, 317.2, 17.2), (319.3, 370.8, 17.5)]),
        mac(
            "That saved a wretch like me", 49.0, 305.4, y: 171.0, h: 14.1,
            words: [(49.0, 91.3, 14.1), (93.1, 149.3, 14.1), (151.1, 166.9, 14.1), (168.7, 233.7, 14.1), (235.5, 281.2, 14.1), (283.0, 305.4, 14.1)]),
        mac("G", 49.0, 59.1, y: 188.7, h: 11.3), mac("G7", 150.8, 170.9, y: 187.5, h: 12.6),
        mac(
            "I once was lost, but now am found n", 48.5, 382.1, y: 187.0, h: 45.1,
            words: [
                (48.5, 63.1, 28.9), (63.3, 109.1, 30.5), (109.3, 146.9, 30.1), (147.2, 201.2, 30.9), (201.4, 239.0, 30.1), (239.2, 275.2, 30.0),
                (275.4, 303.1, 29.6), (303.3, 364.0, 31.2), (364.2, 382.1, 29.1),
            ]),
        mac(
            "was blind, but now I see", 48.9, 276.6, y: 233.4, h: 21.0,
            words: [(48.9, 81.4, 19.0), (83.6, 146.2, 19.1), (148.3, 185.5, 18.9), (187.7, 222.5, 18.9), (224.7, 243.4, 18.7), (245.5, 276.6, 19.0)]),
    ]

    /// Intent (PLS-939): when the Mac reads a chord row, a lyric line and the next chord row as one line, the reading still gives that
    /// lyric line whole and keeps the chords of both rows. The Mac's whole-page look is replayed on the drawn picture, and every later
    /// look reads the picture itself.
    func testALineReadAcrossThreeRowsIsReadAgainRowByRow() throws {
        let image = try XCTUnwrap(Self.tighterSheet())
        let k = CGFloat(image.width) / 612
        let firstLook = Self.tighterSheetFirstLook.map { line in
            var pixels = line
            pixels.minX *= k
            pixels.maxX *= k
            pixels.minY *= k
            pixels.maxY *= k
            pixels.letters = line.letters.map { .init(char: $0.char, minX: $0.minX < 0 ? -1 : $0.minX * k, maxX: $0.maxX < 0 ? -1 : $0.maxX * k) }
            pixels.words = line.words.map { ($0.text, CGRect(x: $0.rect.minX * k, y: $0.rect.minY * k, width: $0.rect.width * k, height: $0.rect.height * k)) }
            return pixels
        }
        let lines = PictureSheet.readLines(image, firstLook: firstLook)
        let reading = try XCTUnwrap(PictureSheet.chart(pages: [(lines, CGSize(width: image.width, height: image.height))], previews: []))
        XCTAssertEqual(lyrics(reading).count, 4, "four lyric lines")
        XCTAssertEqual(lyrics(reading)[2], "I once was lost, but now am found", "the line read across three rows is whole")
        XCTAssertEqual(chordRows(reading), [["G", "G7", "C", "G"], ["G", "D"], ["G", "G7", "C", "G"], ["G", "D", "G"]])
    }
}
