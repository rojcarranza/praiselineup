import XCTest

@testable import ChordDiagrams
@testable import ChordKit
@testable import PraiseLineup

/// Intent (PRE-9 piece 2, done when): "Tapping any chord in the five hymns shows its diagram with networking off" and
/// "Capo 2 on a song in A shows G shapes and G-shape diagrams". Shapes come from the bundled chords-db file, never the network.
final class ChordShapesTests: XCTestCase {
    func testEveryHymnChordInEveryKeyAndCapoHasABundledDiagram() throws {
        let shapes = ChordShapes.shared
        XCTAssertTrue(shapes.isLoaded, "ChordShapes.json is bundled")
        for song in SampleChurch.songs {
            for key in KeyNames.all {
                for capo in [0, 1, 2, 3, 5, 7] {
                    let display = ChordDisplay(writtenKey: song.key, key: key, capo: capo)
                    for chord in song.chart.chords {
                        let name = display.name(for: chord)
                        XCTAssertFalse(shapes.shapes(forName: name).isEmpty, "\(song.id) \(chord) in \(key) capo \(capo) shows \(name) without a diagram")
                    }
                }
            }
        }
    }

    func testCapoTwoInAShowsGShapeDiagrams() {
        let display = ChordDisplay(writtenKey: "A", key: "A", capo: 2)
        let g = ChordShapes.shared.shapes(forName: display.name(for: "A")).first!
        XCTAssertEqual(g.absoluteFrets, [3, 2, 0, 0, 0, 3], "the first G diagram is the open G shape")
        let c = ChordShapes.shared.shapes(forName: display.name(for: "D")).first!
        XCTAssertEqual(c.absoluteFrets, [-1, 3, 2, 0, 1, 0], "PRD 7.5: C is x32010")
        XCTAssertEqual(c.fingers, [0, 3, 2, 0, 1, 0])
    }

    func testBarreAndSlashShapes() {
        let f = ChordShapes.shared.shapes(forName: "F").first!
        XCTAssertEqual(f.absoluteFrets, [1, 3, 3, 2, 1, 1])
        XCTAssertEqual(f.barre?.fret, 1)
        XCTAssertEqual(f.barre?.from, 0)
        XCTAssertEqual(f.barre?.to, 5)
        let bm = ChordShapes.shared.shapes(forName: "Bm").first!
        XCTAssertEqual(bm.barre?.fret, 2)
        XCTAssertEqual(ChordShapes.shared.shapes(forName: "C/E").first?.absoluteFrets, [0, 3, 2, 0, 1, 0])
        XCTAssertEqual(ChordShapes.shared.shapes(forName: "G/B").first?.absoluteFrets, [-1, 2, 0, 0, 3, 3])
        XCTAssertFalse(ChordShapes.shared.shapes(forName: "D/F♯").isEmpty, "a sharp bass maps onto the file's names")
        XCTAssertTrue(ChordShapes.shared.shapes(forName: "Cxyz").isEmpty, "an unknown quality has no diagram")
    }
}
