// Moved from ios/README.md, where this suite was described (README line 99):
//
// chord spelling in all 12 keys, how a chord diagram is drawn (`ChordDiagramDrawingTests`: a finger across strings is
// one bar, none where an open, muted or lower string lies between, for every bundled guitar and ukulele fingering
// each bar is one finger on one fret over only higher frets and no fingering reaches more than four frets above its
// base fret, and VoiceOver reads the starting fret and each string's fret and finger)

import Foundation
import Testing
@testable import PraiseLineup

/// Intent (PLS-465, the captain's words): "There are chords in the chart that's incorrect and it's confusing in what fret i should play the chords
/// ... add where to put the fingers or which fret." Every fret row is numbered, a finger across strings is one bar, and the numbers and marks never
/// sit on a dot, bar or string. These read what the diagram draws for every bundled fingering, with nothing from the network.
@Suite struct ChordDiagramDrawingTests {
    private static func shapes(_ instrument: DiagramInstrument) -> [(name: String, shape: ChordShape)] {
        struct File: Decodable { var keys: [String: [String: [ChordShape]]] }
        let resource = instrument == .guitar ? "ChordShapes" : "UkuleleShapes"
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"), let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.keys.sorted { $0.key < $1.key }.flatMap { root, suffixes in
            suffixes.sorted { $0.key < $1.key }.flatMap { suffix, list in list.map { (root + suffix, $0) } }
        }
    }

    /// Gm7 as the captain saw it on a guitar: one bar of finger 1 on the third fret across all six strings and a 3 on the fifth.
    @Test func gm7IsOneBarOnFret3AndOneDot() {
        let bars = PLChordDiagram.bars(frets: [3, 5, 3, 3, 3, 3], fingers: [1, 3, 1, 1, 1, 1])
        #expect(bars == [PLChordBar(fret: 3, from: 0, to: 5, finger: 1)])
    }

    @Test func aFingerOnTwoStringsBrokenByAnOpenOrLowerStringIsNotOneBar() {
        // Finger 1 on strings 1 and 5 with an open string between: no bar across it.
        #expect(PLChordDiagram.bars(frets: [-1, 1, 0, 2, 3, 1], fingers: [0, 1, 0, 2, 3, 1]).isEmpty)
        // The same finger on the same fret, split by a muted string, gives no bar either.
        #expect(PLChordDiagram.bars(frets: [2, -1, 2], fingers: [1, 0, 1]).isEmpty)
        // A string pressed higher up between the two does not break the bar (the F bar over strings fretted at 2 and 3).
        #expect(PLChordDiagram.bars(frets: [1, 3, 3, 2, 1, 1], fingers: [1, 3, 4, 2, 1, 1]) == [PLChordBar(fret: 1, from: 0, to: 5, finger: 1)])
        // A fingering without finger numbers has no bar to draw.
        #expect(PLChordDiagram.bars(frets: [1, 3, 3, 2, 1, 1], fingers: []).isEmpty)
    }

    @Test func twoBarsOfDifferentFingersAreBothFound() {
        let bars = PLChordDiagram.bars(frets: [1, 1, 3, 3, 3, 1], fingers: [1, 1, 2, 2, 2, 1])
        #expect(bars == [PLChordBar(fret: 1, from: 0, to: 5, finger: 1), PLChordBar(fret: 3, from: 2, to: 4, finger: 2)])
    }

    /// For every fingering the app can draw on a guitar or ukulele: each bar is one finger on one fret, with only higher frets between its ends,
    /// and every fingering reaches at most four frets from its base fret, the four rows the diagram draws.
    @Test(arguments: [DiagramInstrument.guitar, .ukulele])
    func everyFingeringDrawsItsBarsAndFitsItsFourRows(instrument: DiagramInstrument) {
        let all = Self.shapes(instrument)
        #expect(!all.isEmpty)
        for (name, shape) in all {
            let frets = shape.absoluteFrets
            for bar in PLChordDiagram.bars(frets: frets, fingers: shape.fingers) {
                for s in bar.from...bar.to where shape.fingers[s] == bar.finger { #expect(frets[s] == bar.fret, "\(name): finger \(bar.finger) bar on \(bar.fret)") }
                #expect(frets[bar.from...bar.to].allSatisfy { $0 >= bar.fret }, "\(name): a bar over an open or lower string")
            }
            #expect((shape.frets.max() ?? 0) <= 4, "\(name): reaches more than four frets from its base fret")
        }
    }

    @Test func theVoiceOverLabelStartsAtTheFretAndReadsEachStringsFretAndFinger() {
        let label = PLChordDiagram.spoken(name: "Gm7", frets: [3, 5, 3, 3, 3, 3], fingers: [1, 3, 1, 1, 1, 1], baseFret: 3)
        #expect(label.hasPrefix("Gm7 chord diagram. Starts at fret 3. low E: fret 3, finger 1; A: fret 5, finger 3; "))
        #expect(label.hasSuffix("high E: fret 3, finger 1"))
        let open = PLChordDiagram.spoken(name: "C", frets: [-1, 3, 2, 0, 1, 0], fingers: [0, 3, 2, 0, 1, 0], baseFret: 1)
        #expect(open.contains("low E: muted") && open.contains("G: open") && open.contains("D: fret 2, finger 2"))
        #expect(open.components(separatedBy: "; ").count == 6)
    }

    @Test func stringNamesFollowTheInstrument() {
        #expect(PLChordDiagram.stringNames(count: 6) == ["E", "A", "D", "G", "B", "E"])
        #expect(PLChordDiagram.stringNames(count: 4) == ["G", "C", "E", "A"])
    }
}
