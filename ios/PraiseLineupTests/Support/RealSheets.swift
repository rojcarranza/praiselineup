import XCTest

@testable import PraiseLineup

/// The church's real chord sheets, read once per test run and shared by every test that reads the same file or folder.
///
/// Intent (`baseline gate` runs the unit suite for the change before each push, so it has to stay fast): reading real sheets is most of the suite's
/// time. In a debug build PDFKit takes seconds over the Worship Chords folder and the picture reader seconds per page, and several
/// tests read the same folder or the same hosanna sheet again. Each reading is a value, so a test that changes what it got changes
/// no other test's copy. A test whose point is reading the same files a second time, as importing again does, calls the reader itself.
enum RealSheets {
    /// The church's own SongSelect folder in iCloud Drive, read in place on the owner's Mac. PL_WORSHIP_CHORDS points elsewhere.
    static let worshipChords = URL(
        fileURLWithPath: ProcessInfo.processInfo.environment["PL_WORSHIP_CHORDS"]
            ?? "/Users/roj/Library/Mobile Documents/com~apple~CloudDocs/Files/Worship Chords", isDirectory: true)
    /// The owner's chord sheets that are not SongSelect charts, in a folder inside Worship Chords. PL_NOT_SONGSELECT points elsewhere.
    /// The UI tests name the same folder in their own `NotSongSelect.folder`.
    static let notSongSelect =
        ProcessInfo.processInfo.environment["PL_NOT_SONGSELECT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? worshipChords.appendingPathComponent("Not SongSelect", isDirectory: true)

    /// One sheet of the Not SongSelect folder; the test is skipped where the sheet is absent.
    static func notSongSelectSheet(_ name: String) throws -> URL {
        let url = notSongSelect.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("The Not SongSelect folder is not on this computer (\(notSongSelect.path))")
        }
        return url
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var folders: [String: [ImportCandidate]] = [:]
    nonisolated(unsafe) private static var files: [String: ImportCandidate] = [:]
    nonisolated(unsafe) private static var readings: [String: SongSelectReading] = [:]

    /// A folder as Import a chord sheet, Files reads it: `SongImport.read([folder])`.
    static func imported(_ folder: URL) -> [ImportCandidate] {
        lock.withLock { remembered(folder, in: &folders) { SongImport.read([$0]) } }
    }

    /// One file as the importer reads it: `SongImport.candidate(for:)`.
    static func candidate(for url: URL) -> ImportCandidate {
        lock.withLock { remembered(url, in: &files) { SongImport.candidate(for: $0) } }
    }

    /// One PDF as the SongSelect reader reads it: `SongSelectPDF.read(url:)`.
    static func reading(of url: URL) -> SongSelectReading {
        lock.withLock { remembered(url, in: &readings) { SongSelectPDF.read(url: $0) } }
    }

    private static func remembered<Value>(_ url: URL, in table: inout [String: Value], read: (URL) -> Value) -> Value {
        let path = url.standardizedFileURL.path
        if let known = table[path] { return known }
        let value = read(url)
        table[path] = value
        return value
    }
}
