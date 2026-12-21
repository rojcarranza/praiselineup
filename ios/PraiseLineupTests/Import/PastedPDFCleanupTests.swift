// the temporary copy of a pasted PDF is removed once the import is done with it (`PastedPDFCleanupTests`)

import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (review of PLS-1208, direction "for every bug fix, reproduce it first"): a pasted PDF is copied into its own temporary folder so the
/// import can read it, and the copy must not stay behind: not after the read, and not when a run is already going and none starts.
@MainActor
final class PastedPDFCleanupTests: XCTestCase {
    private func pastedCopy() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-pasted-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200)).pdfData { $0.beginPage() }
        let copy = folder.appendingPathComponent("Pasted PDF.pdf")
        try data.write(to: copy)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return copy
    }

    func testTheCopyIsGoneOnceTheReadEnds() throws {
        let copy = try pastedCopy()
        let folder = copy.deletingLastPathComponent()
        let host = ImportRunHost()
        XCTAssertTrue(host.start(pasted: .pdf(copy), target: .mine, existing: { [] }), "a run started")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !FileManager.default.fileExists(atPath: folder.path) }, object: nil)
        wait(for: [gone], timeout: 20)
    }

    func testTheCopyIsGoneAtOnceWhenARunIsAlreadyGoing() throws {
        let host = ImportRunHost()
        XCTAssertTrue(host.start(pasted: .pdf(try pastedCopy()), target: .mine, existing: { [] }))
        let second = try pastedCopy()
        XCTAssertFalse(host.start(pasted: .pdf(second), target: .mine, existing: { [] }), "no second run starts")
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.deletingLastPathComponent().path), "the copy of the refused paste is removed")
    }
}
