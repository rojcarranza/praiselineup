import XCTest

/// The owner's chord sheets that are not SongSelect charts, read in place on the owner's Mac from the Not SongSelect folder inside the
/// Worship Chords folder in iCloud Drive. PL_NOT_SONGSELECT (TEST_RUNNER_PL_NOT_SONGSELECT to xcodebuild) points elsewhere. The unit
/// tests name the same folder in `RealSheets.notSongSelect`.
enum NotSongSelect {
    static let folder =
        ProcessInfo.processInfo.environment["PL_NOT_SONGSELECT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? URL(fileURLWithPath: "/Users/roj/Library/Mobile Documents/com~apple~CloudDocs/Files/Worship Chords/Not SongSelect", isDirectory: true)

    /// The typed Hosanna sheet the owner scanned, as a path to hand the app; the test is skipped where the sheet is absent.
    static func hosanna() throws -> String {
        let sheet = folder.appendingPathComponent("hosanna acoustic chords.pdf").path
        guard FileManager.default.fileExists(atPath: sheet) else { throw XCTSkip("The Not SongSelect folder is not on this computer (\(folder.path))") }
        return sheet
    }
}
