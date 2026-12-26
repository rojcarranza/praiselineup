// Handwritten chords on a picture of a chord sheet (issue #1266): what one misread mark stands for, when three copies of a mark agree,
// and a whole page with handwritten chords, slash chords, dash runs, bar lines, raised figures and repeat notes.
// The misread marks are what the text reader answered for the handwriting on five real sheets; the page is drawn here, with words of 1739.

import Foundation
import Testing
import UIKit

@testable import PraiseLineup

@Suite struct PictureSheetHandwritingTests {

    // MARK: One mark

    /// What the reader answered for a mark, and the chords that were written, with the dashes and bar lines between them.
    private static let misread: [(read: String, written: String)] = [
        // A slash chord over its third, whose slash is read as a letter and whose sharp as another.
        ("DIF#", "D/F#"), ("DIFH", "D/F#"), ("D/FF", "D/F#"), ("DIfH", "D/F#"), ("E/GE", "E/G#"), ("El6t", "E/G#"), ("AICH", "A/C#"), ("AlLH", "A/C#"),
        ("BIDH", "B/D#"), ("B/Q#", "B/D#"),
        // Other slash chords.
        ("CIE", "C/E"), ("CE", "C/E"), ("(./E", "C/E"), ("F1r", "F/C"), ("GID", "G/D"), ("DIA", "D/A"), ("APB", "A/B"),
        // A sharp, a minor and a raised seven.
        ("C*m", "C#m"), ("(tm", "C#m"), ("Gtm", "G#m"), ("IHm", "F#m"), ("Ettm", "F#m"), ("En", "Em"), ("fim", "Am"), ("Em'", "Em7"), ("Em?", "Em7"),
        ("AZ", "A7"), ("B₴", "B7"), ("DSuS", "Dsus"), ("6.", "G"), ("Fma", "Fmaj"),
        // Letters of another alphabet that look the same.
        ("А", "A"), ("Вm", "Bm"),
        // Runs of chords, with their dashes and bar lines kept.
        ("D-EM-D/F#", "D - Em - D/F#"), ("Em/G-DIA-G/B", "Em/G - D/A - G/B"), ("G/B-A/C*)", "G/B - A/C#"), ("|Bm|G", "| Bm | G"), ("D/D", "D | D"),
    ]

    /// Intent (issue #1266): a handwritten chord, slash chord or dash run the reader names by look-alike letters is read as what was written.
    @Test(arguments: misread) func aMisreadMarkIsReadAsTheChordItStandsFor(read: String, written: String) {
        #expect(PictureSheet.repairedToken(read).joined(separator: " ") == written)
    }

    /// Intent (PLS-35, "a chord that is not on the sheet is worse than a missing one"): a mark that is a word, or that two chords could be
    /// read as, stays as it was read.
    @Test(arguments: ["HIM", "CHANGE", "Glo", "LY", "V2)", "KEY", "8s", "DAID", "Ela", "2/R", "G/6"]) func aMarkWithNoSafeReadingStaysAsRead(_ read: String) {
        #expect(PictureSheet.repairedToken(read) == [read])
    }

    private static let alike: [(copies: [String], chords: [String])] = [
        (["G", "G", "G"], ["G"]), (["AAA"], ["A"]), (["А", "АА"], ["A"]), (["DIFH", "D/F#", "DlF#"], ["D/F#"]), (["AC#", "AC#", "AC#"], ["A/C#"]),
        (["2X", "2X", "2X"], ["2x"]), (["C-G", "C-G", "G"], ["C", "-", "G"]),
    ]

    /// Intent (issue #1266): a mark drawn three times is named when two of its copies are read alike, however the reader joins the copies.
    @Test(arguments: alike) func copiesOfAMarkThatAgreeNameIt(copies: [String], chords: [String]) { #expect(PictureSheet.agreed(copies) == chords) }

    /// Intent (PLS-35, the same rule): copies read differently, or alike as no chord, name nothing.
    @Test(arguments: [["D", "G", "A"], ["222"], ["HIM", "HIM", "HIM"], ["•00"], ["/G", "/G", "/G"], ["Ela", "Ala", "2/R"], ["D"], []])
    func copiesThatDifferOrAreNoChordNameNothing(copies: [String]) { #expect(PictureSheet.agreed(copies) == nil) }

    // MARK: A page

    /// One piece of writing on the page: its left end and baseline in points from the top left, and the small figure raised after it.
    private struct Writing {
        var text: String
        var x: CGFloat
        var y: CGFloat
        var raised = ""
    }

    /// A chord sheet as a leader marks one: printed words with handwritten chords over them, a row of bars and a run of chords with dashes.
    private static func page(hand: String) -> CGImage? {
        let printed = [
            Writing(text: "Intro", x: 60, y: 110), Writing(text: "Verse 1", x: 60, y: 170), Writing(text: "Hark! the herald angels sing,", x: 60, y: 208),
            Writing(text: "Glory to the newborn King!", x: 60, y: 248), Writing(text: "Peace on earth, and mercy mild,", x: 60, y: 288),
            Writing(text: "God and sinners reconciled!", x: 60, y: 328), Writing(text: "Chorus", x: 60, y: 366),
            Writing(text: "Joyful, all ye nations rise,", x: 60, y: 404), Writing(text: "Join the triumph of the skies;", x: 60, y: 444),
            Writing(text: "With th'angelic host proclaim,", x: 60, y: 484), Writing(text: "Turnaround", x: 60, y: 522),
        ]
        let written = [
            Writing(text: "D", x: 62, y: 134), Writing(text: "C - G", x: 100, y: 134), Writing(text: "2x", x: 172, y: 134),
            Writing(text: "D", x: 62, y: 192), Writing(text: "A", x: 178, y: 192), Writing(text: "D", x: 236, y: 192),
            Writing(text: "D", x: 62, y: 232), Writing(text: "G", x: 112, y: 232), Writing(text: "D/F#", x: 142, y: 232),
            Writing(text: "A", x: 208, y: 232, raised: "7"),
            Writing(text: "D", x: 62, y: 272), Writing(text: "Bm", x: 132, y: 272, raised: "7"), Writing(text: "E/G#", x: 178, y: 272),
            Writing(text: "A", x: 232, y: 272),
            Writing(text: "A/C#", x: 62, y: 312), Writing(text: "Em", x: 136, y: 312, raised: "7"), Writing(text: "A", x: 214, y: 312),
            Writing(text: "D", x: 62, y: 388), Writing(text: "G", x: 62, y: 428),
            Writing(text: "C", x: 62, y: 468, raised: "2"), Writing(text: "G/B", x: 130, y: 468), Writing(text: "A", x: 200, y: 468),
            Writing(text: "D - Em - D/F# - A/C#", x: 62, y: 548),
        ]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 4  // a letter page at about 300 dots an inch
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 612, height: 792), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 612, height: 792))
            func put(_ text: String, _ font: String, _ size: CGFloat, x: CGFloat, y: CGFloat) -> CGFloat {
                guard let font = UIFont(name: font, size: size) else { return 0 }
                let string = NSAttributedString(string: text, attributes: [.font: font])
                string.draw(at: CGPoint(x: x, y: y - font.ascender))
                return string.size().width
            }
            _ = put("Hark! The Herald Angels Sing", "Helvetica-Bold", 20, x: 60, y: 60)
            for words in printed { _ = put(words.text, "Helvetica", 13, x: words.x, y: words.y) }
            for chord in written {
                let width = put(chord.text, hand, 16, x: chord.x, y: chord.y)
                _ = put(chord.raised, hand, 16 * 0.6, x: chord.x + width, y: chord.y - 16 * 0.42)
            }
            for x: CGFloat in [86, 156, 161] {
                context.cgContext.move(to: CGPoint(x: x, y: 116))
                context.cgContext.addLine(to: CGPoint(x: x + 0.6, y: 142))
            }
            context.cgContext.setLineWidth(1.4)
            context.cgContext.strokePath()
        }.cgImage
    }

    /// Intent (issue #1266): importing a sheet with handwritten chords gives the chords, slash chords, dash runs and repeat notes written on
    /// it, each in its section, and the title whole.
    @Test(arguments: ["ChalkboardSE-Regular", "Noteworthy-Bold"]) func aHandwrittenPageReadsItsChordsDashRunsAndRepeatNotes(hand: String) throws {
        try #require(UIFont(name: hand, size: 16) != nil)
        let page = try #require(Self.page(hand: hand))
        let reading = try #require(PictureSheet.read(pages: [page]))
        let rows = reading.sections.map { section in
            [section.label ?? "-"] + section.lines.map { $0.segments.compactMap(\.chord).joined(separator: " ") }
        }
        #expect(
            rows == [
                ["Intro", "D C G"],
                ["Verse 1", "D A D", "D G D/F# A7", "D Bm7 E/G# A", "A/C# Em7 A"],
                ["Chorus", "D", "G", "C2 G/B A"],
                ["Turnaround", "D Em D/F# A/C#"],
            ])
        #expect(reading.title == "Hark! The Herald Angels Sing")
        #expect(reading.sections.first?.lines.first?.lyrics.contains("2x") == true)
    }
}
