// what a stroke drawn on the chart belongs to (`InkMath.places`) and where it goes when the chart is laid out again (`InkMath.placement`), on
// rows laid out by hand: a line in the gap under a word is that word's, not the chord's of the row below; a mark on a chord is the chord's
// where it reaches over the next word; a chord written by hand over a word stays in one piece; a line of the chart with no words takes its
// strokes by its piece; ink kept by an app from before words were kept shows as it did. `InkFollowsWordTests` draws on the real chart.

import ChordKit
import Foundation
import Testing

@testable import Domain

struct InkPlacesTests {
    /// Letters of 20 points: a row of words 24 tall, a row of chords over it 22.
    private static let letters: CGFloat = 20
    private let wordRow: CGFloat = 24
    private let chordRow: CGFloat = 22

    private func at(_ segment: Int, _ word: Int) -> InkPlace { InkPlace(anchor: InkAnchor(section: 0, line: 0, segment: segment), word: word) }

    /// "[D]song shall [Ebmaj7/G]rise to" on two rows: "song shall" under D, then "rise to" under a chord that reaches over "to".
    private var wrapped: (frames: InkFrames, words: InkWords) {
        let row = chordRow + wordRow
        let frames: InkFrames = [at(0, 0).anchor: CGRect(x: 0, y: 0, width: 14, height: 22), at(1, 0).anchor: CGRect(x: 0, y: row, width: 72, height: 22)]
        let words = InkWords(
            frames: [
                at(0, 0): .init(room: CGRect(x: 0, y: 0, width: 50, height: row), chordWidth: 20),
                at(0, 1): .init(room: CGRect(x: 50, y: 0, width: 45, height: row)),
                at(1, 0): .init(room: CGRect(x: 0, y: row, width: 40, height: row), chordWidth: 78),
                at(1, 1): .init(room: CGRect(x: 40, y: row, width: 22, height: row)),
            ], letters: Self.letters)
        return (frames, words)
    }

    /// The box round a line `across` the page, its middle at `y`.
    private func line(_ across: ClosedRange<CGFloat>, at y: CGFloat) -> CGRect {
        CGRect(x: across.lowerBound, y: y - 1, width: across.upperBound - across.lowerBound, height: 2)
    }

    private func places(_ strokes: [CGRect], on page: (frames: InkFrames, words: InkWords)? = nil) -> [InkPlace?] {
        let page = page ?? wrapped
        return InkMath.places(of: strokes, frames: page.frames, words: page.words)
    }

    /// The row of "song shall" ends at 46: its letters stand on 41, and the chord's capitals under it start at 50.6.
    @Test(arguments: [42.0, 44, 46, 48, 50])
    func aLineInTheGapUnderAWordIsThatWords(y: CGFloat) {
        #expect(places([line(2...38, at: y)]) == [at(0, 0)])
        #expect(places([line(52...90, at: y)]) == [at(0, 1)])
        #expect(places([line(2...38, at: y), line(52...90, at: y)]) == [at(0, 0), at(0, 1)], "lines under two words side by side were taken for one note")
    }

    @Test func aMarkOnAChordIsTheChordsWhereItReachesOverTheNextWord() {
        #expect(places([CGRect(x: 42, y: 50, width: 30, height: 16)]) == [at(1, 0)])
        #expect(places([line(0...72, at: 58)]) == [at(1, 0)])
    }

    @Test func aChordWrittenByHandOverAWordStaysInOnePieceWithTheWordUnderItsFirstStroke() {
        // "A7" over the end of "song" and the start of "shall": two strokes for the A, one for the 7.
        let chord = [CGRect(x: 34, y: 4, width: 8, height: 15), CGRect(x: 36, y: 12, width: 6, height: 1), CGRect(x: 48, y: 4, width: 9, height: 15)]
        #expect(places(chord) == [at(0, 0), at(0, 0), at(0, 0)])
        // Written further off it is a mark of its own, and a line under a word joins no chord written near it.
        #expect(places([chord[0], chord[2].offsetBy(dx: 16, dy: 0)]) == [at(0, 0), at(0, 1)])
        #expect(places([chord[0], line(52...90, at: 44)]) == [at(0, 0), at(0, 1)])
    }

    @Test func aRowOfBarsTakesItsStrokesByItsPiece() {
        var page = wrapped
        let bars = InkAnchor(section: 0, line: 1, segment: 0)
        // In large letters the row starts right under the words: the gap between two lines of the chart does not grow with the iPhone's text size.
        page.frames[bars] = CGRect(x: 0, y: 94, width: 60, height: 34)
        #expect(places([line(30...54, at: 112)], on: page) == [InkPlace(anchor: bars)])
        #expect(places([line(2...38, at: 96)], on: page) == [at(1, 0)], "a line under a word went to the bars under it")
    }

    @Test func aMarkOnABarIsThatBarsAndANoteWrittenOverTheRowStaysInOnePiece() {
        let row = InkAnchor(section: 0, line: 1, segment: 0)
        func bar(_ index: Int) -> InkPlace { InkPlace(anchor: row, word: index) }
        var page = wrapped
        page.frames[row] = CGRect(x: 0, y: 150, width: 130, height: 34)
        for i in 0..<2 { page.words.frames[bar(i)] = .init(room: CGRect(x: CGFloat(i) * 70, y: 150, width: 60, height: 34), isBar: true) }
        // Across the middle of a bar, and under it: the box ends at 184.
        for y: CGFloat in [167, 182, 187] {
            #expect(places([line(5...55, at: y), line(75...125, at: y)], on: page) == [bar(0), bar(1)])
        }
        // Two strokes written over the row, the second nearer the other bar.
        let note = [CGRect(x: 52, y: 130, width: 10, height: 15), CGRect(x: 66, y: 130, width: 10, height: 15)]
        #expect(places(note, on: page) == [bar(0), bar(0)])
        // A stroke on the next bar's box is that bar's, however near the note.
        #expect(places([note[0], CGRect(x: 66, y: 152, width: 10, height: 12)], on: page) == [bar(0), bar(1)])
    }

    @Test func aStrokeGoesBackBesideItsWordOnAnotherRowAndAtAnotherSize() throws {
        // "shall" stood 50 across and 46 down from its piece, at a text size of 20 drawn as 20 points.
        let drawn = InkGroup(anchor: at(0, 1).anchor, drawing: Data(), word: InkWord(index: 1, x: 2.5, y: 2.3, letters: 1))
        // In a narrower column "shall" has a row of its own, and the letters are half as large again.
        let narrow = InkWords(frames: [at(0, 1): .init(room: CGRect(x: 0, y: 69, width: 68, height: 36))], letters: 30)
        let frames: InkFrames = [at(0, 1).anchor: CGRect(x: 0, y: 0, width: 21, height: 33)]
        let placed = try #require(InkMath.placement(of: drawn, frames: frames, words: narrow, unit: 30))
        #expect(placed.unit == 30)
        // The word's corner in the drawing, (2.5, 2.3), lands on the word's corner on the page, (0, 105).
        #expect(abs(placed.origin.x + 2.5 * 30) < 0.001)
        #expect(abs(placed.origin.y + 2.3 * 30 - 105) < 0.001)
        // Without its word, as an app from before kept it or after an edit took the word away, it stands by its piece.
        var stray = InkGroup(anchor: drawn.anchor, drawing: Data())
        for word in [nil, InkWord(index: 7, x: 2, y: 2, letters: 1)] {
            stray.word = word
            let byPiece = try #require(InkMath.placement(of: stray, frames: frames, words: narrow, unit: 30))
            #expect(byPiece.origin == .zero && byPiece.unit == 30)
        }
        // A line this page does not show keeps its ink off the page, word or no word.
        let elsewhere = InkGroup(anchor: InkAnchor(section: 2, line: 0, segment: 0), drawing: Data(), word: drawn.word)
        #expect(InkMath.placement(of: elsewhere, frames: frames, words: narrow, unit: 30) == nil)
    }

    /// The bar's middle stood 2 across and 1 down from its piece, its box 2 tall; on this page the box is wider and half as tall again.
    @Test func aStrokeGoesBackToItsBarsMiddleAndGrowsWithItsBox() throws {
        let row = InkAnchor(section: 0, line: 1, segment: 0)
        let drawn = InkGroup(anchor: row, drawing: Data(), word: InkWord(index: 1, x: 2, y: 1, letters: 2))
        let words = InkWords(frames: [InkPlace(anchor: row, word: 1): .init(room: CGRect(x: 10, y: 80, width: 100, height: 60), isBar: true)], letters: 45)
        let placed = try #require(InkMath.placement(of: drawn, frames: [row: CGRect(x: 0, y: 0, width: 110, height: 140)], words: words, unit: 30))
        #expect(placed.unit == 30)
        #expect(placed.origin == CGPoint(x: 60 - 2 * 30, y: 110 - 1 * 30))
    }

    @Test func aDrawingsNoteCarriesItsWordsAndReadsWithoutThem() throws {
        let word = InkWord(index: 1, x: 2.5, y: 2.3, letters: 1)
        let layer = InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [InkGroup(anchor: at(0, 1).anchor, drawing: Data([1, 2]), word: word)])
        #expect(InkLayer.note(in: try #require(layer.noteBody))?.groups == layer.groups)
        let before = #"{"ink":{"key":"D","capo":0,"lyricsOnly":false,"groups":[{"anchor":{"section":0,"line":0,"segment":0},"drawing":"AQI="}]}}"#
        #expect(InkLayer.note(in: before)?.groups == [InkGroup(anchor: at(0, 0).anchor, drawing: Data([1, 2]))])
    }
}
