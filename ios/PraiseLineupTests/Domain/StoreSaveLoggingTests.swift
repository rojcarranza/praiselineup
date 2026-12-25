// A save that cannot be written is logged, not dropped (PLS-1097).

import OSLog
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-1097): "Log with os.Logger ... when Store.save() cannot encode or write ... never song words". The write is made to fail
/// by putting a folder where `church.json` should be, which an atomic write cannot replace.
@MainActor
final class StoreSaveLoggingTests: XCTestCase {
    func testAWriteThatFailsIsLoggedInTheStoreCategoryWithoutSongWords() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-store-log-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let store = Store(directory: dir)
        let file = dir.appendingPathComponent("church.json")
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        let started = Date()

        let secret = "Zebra lullaby words that must stay out of the log"
        store.mutate {
            $0.customSongs.append(Song(id: "log-1", title: secret, artist: "A", key: "G", time: "4/4", bpm: 72, chordPro: "[G]\(secret)"))
        }

        let log = try OSLogStore(scope: .currentProcessIdentifier)
        // The store filters as it reads: unfiltered, every entry the whole unit run has logged since `started` is handed over first.
        let ours = NSPredicate(format: "subsystem == %@ AND category == %@", "com.rojcarranza.praiselineup", "store")
        let entries = try log.getEntries(at: log.position(date: started), matching: ours).compactMap { $0 as? OSLogEntryLog }
        let failed = entries.filter { $0.composedMessage.contains("church.json could not be written") }
        XCTAssertFalse(failed.isEmpty, "the failed write is logged: \(entries.map(\.composedMessage))")
        XCTAssertFalse(entries.contains { $0.composedMessage.contains("Zebra") }, "no song words in the log")
    }
}
