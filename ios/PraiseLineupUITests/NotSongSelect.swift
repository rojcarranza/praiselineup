import XCTest

/// The owner's chord sheets that are not SongSelect charts, read in place on the owner's Mac from the Other Sources folder of
/// Worship Chords in iCloud Drive. PL_NOT_SONGSELECT (TEST_RUNNER_PL_NOT_SONGSELECT to xcodebuild) points elsewhere. The unit
/// tests name the same folder in `RealSheets.notSongSelect`.
enum NotSongSelect {
    static let folder =
        ProcessInfo.processInfo.environment["PL_NOT_SONGSELECT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? URL(fileURLWithPath: "/Users/roj/Library/Mobile Documents/com~apple~CloudDocs/Files/Church/Worship Chords/Other Sources", isDirectory: true)

    /// The typed Hosanna sheet the owner scanned, as a path to hand the app; the test is skipped where the sheet is absent.
    static func hosanna() throws -> String {
        // macOS holds a first read of iCloud Drive until someone answers its permission question, so the listing gets 30 seconds on a
        // thread of its own: a run with nobody to answer skips instead of waiting for good.
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var listed = false
        DispatchQueue.global().async {
            listed = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) != nil
            done.signal()
        }
        guard done.wait(timeout: .now() + 30) == .success, listed else {
            throw XCTSkip("This run cannot list the sheet folder, absent or not allowed by macOS (\(folder.path))")
        }
        let sheet = folder.appendingPathComponent("hosanna acoustic chords.pdf").path
        guard FileManager.default.fileExists(atPath: sheet) else { throw XCTSkip("The Other Sources folder is not on this computer (\(folder.path))") }
        return sheet
    }
}
