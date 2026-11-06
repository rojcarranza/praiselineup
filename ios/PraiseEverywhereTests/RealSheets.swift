import Foundation
@testable import PraiseEverywhere

/// The church's real chord sheets, read once per test run and shared by every test that reads the same file or folder.
///
/// Intent (the unit suite runs in the gate on every change, so it has to stay fast): reading real sheets is most of the suite's
/// time. In a debug build PDFKit takes seconds over the Worship Chords folder and the picture reader seconds per page, and several
/// tests read the same folder or the same hosanna sheet again. Each reading is a value, so a test that changes what it got changes
/// no other test's copy. A test whose point is reading the same files a second time, as importing again does, calls the reader itself.
enum RealSheets {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var folders: [String: [ImportCandidate]] = [:]
    nonisolated(unsafe) private static var files: [String: ImportCandidate] = [:]
    nonisolated(unsafe) private static var readings: [String: SongSelectReading] = [:]

    /// A folder as Import song files reads it: `SongImport.read([folder])`.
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
