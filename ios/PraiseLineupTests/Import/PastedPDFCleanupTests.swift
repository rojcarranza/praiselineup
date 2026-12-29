// the temporary copy of a pasted PDF is removed once the import is done with it (`PastedPDFCleanupTests`)

import XCTest

@testable import PraiseLineup

/// Intent (review of PLS-1208, direction "for every bug fix, reproduce it first"): a pasted PDF is copied into its own temporary folder so the
/// import can read it, and the copy must not stay behind: not after the read, and not when a run is already going and none starts.
@MainActor
final class PastedPDFCleanupTests: XCTestCase {
    private func pastedCopy() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-pasted-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent("Pasted PDF.pdf")
        // A page with text: one without goes to the picture reader, whose first start took over 20 seconds on a busy computer.
        try ImportSampleFiles.textPDF.write(to: copy)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return copy
    }

    func testTheCopyIsGoneOnceTheReadEnds() throws {
        let copy = try pastedCopy()
        let folder = copy.deletingLastPathComponent()
        let host = ImportRunHost()
        XCTAssertTrue(host.start(pasted: .pdf(copy), target: .mine, existing: { _ in [] }), "a run started")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !FileManager.default.fileExists(atPath: folder.path) }, object: nil)
        wait(for: [gone], timeout: 20)
    }

    func testTheCopyIsGoneAtOnceWhenARunIsAlreadyGoing() throws {
        let host = ImportRunHost()
        XCTAssertTrue(host.start(pasted: .pdf(try pastedCopy()), target: .mine, existing: { _ in [] }))
        let second = try pastedCopy()
        XCTAssertFalse(host.start(pasted: .pdf(second), target: .mine, existing: { _ in [] }), "no second run starts")
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.deletingLastPathComponent().path), "the copy of the refused paste is removed")
    }
}
