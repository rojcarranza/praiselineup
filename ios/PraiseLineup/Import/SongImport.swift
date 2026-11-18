import Foundation
import PDFKit
import UniformTypeIdentifiers

// Import song files (PRE-9 piece 5): SongSelect PDFs, ChordPro, OnSong, plain text, Word and RTF files and any PDF chord sheet with
// selectable text become songs after a review. A song with a CCLI number is one song however many files hold it.

enum ImportFileKind: String {
    case songSelectPDF, chordPro, document, picture, unknown
}

/// One file as the review list shows it: what was read, what stopped a complete reading, and the song it would save.
struct ImportCandidate: Identifiable, Hashable {
    let url: URL
    var kind: ImportFileKind
    var title: String?
    var writers: [String] = []
    var key: String?
    var tempo: Int?
    var time: String?
    var ccliNumber: String?
    var sectionCount = 0
    var chordCount = 0
    /// Why the file cannot be saved, in plain words; empty when it can.
    var problems: [String] = []
    var song: Song?
    /// For a song read off a picture: the picture to check it against, and the chords the reader was unsure of.
    var picture: PictureCheck?

    var id: String { url.path }
    var fileName: String { url.lastPathComponent }
    var isComplete: Bool { problems.isEmpty && song != nil }
}

/// A picture a song was read from, for the check page: the pages as small pictures held in memory (never saved) and
/// the positions, in reading order, of the chords the reader was unsure of.
struct PictureCheck: Hashable {
    let id = UUID()
    let pages: [CGImage]
    var unsureChords: Set<Int>
    static func == (a: PictureCheck, b: PictureCheck) -> Bool { a.id == b.id && a.unsureChords == b.unsureChords }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// One song the review would save, with the files it came from. Several keys of one song become one song.
struct ImportSong: Identifiable, Hashable {
    var song: Song
    var files: [String]
    /// Keys of the other files of this song, which the app changes to itself.
    var otherKeys: [String] = []
    var alreadyInLibrary = false
    /// Set when the song editor saved it from the check page: it is in the library, but it was not there before this import.
    var savedByEditor = false
    /// Set when the song was read off a picture: it opens on the check page before it can be saved.
    var picture: PictureCheck?

    var id: String { song.id }
}

struct ImportReview: Hashable {
    var songs: [ImportSong] = []
    var unreadable: [ImportCandidate] = []
    var fileCount = 0

    /// The songs read off pictures, which the check page shows before the review.
    var pictureSongs: [ImportSong] { songs.filter { $0.picture != nil && !$0.alreadyInLibrary && !$0.savedByEditor } }
    var newSongs: [Song] { songs.filter { !$0.alreadyInLibrary && !$0.savedByEditor }.map(\.song) }
    var alreadyCount: Int { songs.filter(\.alreadyInLibrary).count }
    var savedByEditorCount: Int { songs.filter(\.savedByEditor).count }

    /// The line at the top of the review: what was read, what is left to save, what was in the library and what the editor saved.
    var summary: String {
        var parts = [String(localized: "\(fileCount) files read.")]
        if newSongs.isEmpty {
            if self.songs.isEmpty { parts.append(String(localized: "No song to save.")) }
            else if alreadyCount == 0 { parts.append(String(localized: "Every song is saved.")) }
            else if savedByEditorCount == 0 { parts.append(String(localized: "Every song is already in your library.")) }
            else { parts.append(String(localized: "Every song is saved or already in your library.")) }
        } else {
            var pieces = [String(localized: "\(newSongs.count) songs to save")]
            if alreadyCount > 0 { pieces.append(String(localized: "\(alreadyCount) already in your library")) }
            if savedByEditorCount > 0 { pieces.append(String(localized: "\(savedByEditorCount) saved in the editor")) }
            parts.append(pieces.joined(separator: ", ") + ".")
        }
        if !unreadable.isEmpty {
            parts.append(String(localized: "\(unreadable.count) files could not be read fully and are not saved."))
        }
        return parts.joined(separator: " ")
    }
}

enum SongImport {
    /// Text files: ChordPro, OnSong and plain text with the chords above the words or in brackets.
    static let chordProExtensions: Set<String> = ["cho", "chopro", "crd", "chordpro", "pro", "txt", "text", "onsong"]
    /// Word and RTF files, read for their text.
    static let documentExtensions: Set<String> = ["rtf", "rtfd", "docx"]
    /// What the file picker offers: PDFs, pictures, text, Word and RTF files, ChordPro and OnSong (Info.plist declares the type) and whole folders.
    static var contentTypes: [UTType] {
        [.pdf, .folder, .plainText, .rtf, .image, UTType(importedAs: "org.chordpro.chordpro")]
            + ["org.openxmlformats.wordprocessingml.document"].compactMap { UTType($0) }
    }

    /// How many files are read at once: one per processor core, and at most eight, since a picture-only PDF holds a whole page
    /// drawn at three times its size while it is read.
    static let readers = min(8, max(1, ProcessInfo.processInfo.activeProcessorCount))

    /// Reads what the person picked: a folder gives its PDFs and ChordPro files by name. Files are read where they are,
    /// inside the folder's security scope, and nothing is copied or saved here; the review does the saving.
    /// `readers` files are read at once, each as `candidate(for:)` reads it alone, and they come back in the order listed. `isStopped` is asked before each file.
    /// `progress` hears how many files are read so far, 1 to the total, each count once and in order, on the thread that
    /// finished that file; the next count waits for it, so it only passes the count on.
    static func read(_ picked: [URL], readers: Int = SongImport.readers, isStopped: @escaping @Sendable () -> Bool = { false }, progress: (@Sendable (Int, Int) -> Void)? = nil) -> [ImportCandidate] {
        let groups = picked.map { root -> (root: URL, files: [URL]) in
            let scoped = root.startAccessingSecurityScopedResource()
            defer { if scoped { root.stopAccessingSecurityScopedResource() } }
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else { return (root, [root]) }
            let inside = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            return (root, inside.filter { kind(of: $0) != .unknown }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
        }
        let files = groups.flatMap(\.files)
        // Every picked file and folder stays open for reading until the last file is read.
        let scoped = groups.map(\.root).filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
        let reading = FolderReading(count: files.count, progress: progress)
        // Each reader takes the next file no one has taken, so a slow picture holds up one reader, not the files after it.
        DispatchQueue.concurrentPerform(iterations: max(1, min(readers, files.count))) { _ in
            // A stopped read takes no further file; the ones being read finish.
            while !isStopped(), let index = reading.next() {
                reading.finish(index, autoreleasepool { candidate(for: files[index]) })
            }
        }
        return reading.candidates
    }

    static func kind(of url: URL) -> ImportFileKind {
        let ext = url.pathExtension.lowercased()
        if SongSelectPDF.fileExtensions.contains(ext) { return .songSelectPDF }
        if chordProExtensions.contains(ext) { return .chordPro }
        if documentExtensions.contains(ext) { return .document }
        if PictureSheet.imageExtensions.contains(ext) { return .picture }
        return .unknown
    }

    /// Reads one file. Nothing is saved here; the review does that.
    static func candidate(for url: URL) -> ImportCandidate {
        switch kind(of: url) {
        case .songSelectPDF:
            let reading = SongSelectPDF.read(url: url)
            // The text layer as one string, read only when the position reader found no chart: most sheets never need the file opened again.
            lazy var text = reading.pageCount > 0 ? PDFDocument(url: url)?.string : nil
            // A PDF whose pages are pictures has no text layer: the words and chords are read off the pictures.
            if reading.pageCount > 0, reading.sections.isEmpty, text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
                return pictureCandidate(url: url, reading: PictureSheet.read(pdf: url))
            }
            // Every PDF with selectable text is read by where its text sits on the page, SongSelect's or any other chord sheet's: a title
            // and chords are enough. A sheet the position reader finds no chart in goes through the same reader as a pasted text.
            if reading.hasChart || reading.ccliNumber != nil { return candidate(from: reading, url: url) }
            if let text {
                // Some viewers print a bare "Page 1" first line; it is not the song's title.
                let sheet = text.replacingOccurrences(of: #"\A\s*Page \d+[ \t]*\n"#, with: "", options: .regularExpression)
                return textCandidate(url: url, kind: .songSelectPDF, text: sheet, emptyProblem: String(localized: "No text to read; the pages may be pictures"))
            }
            return candidate(from: reading, url: url)
        case .picture:
            return pictureCandidate(url: url, reading: PictureSheet.read(image: url))
        case .chordPro, .document:
            return chordProCandidate(url: url)
        case .unknown:
            return ImportCandidate(url: url, kind: .unknown, problems: [String(localized: "Not a chord sheet the app can read (PDF, picture, ChordPro, OnSong, text, Word or RTF)")])
        }
    }

    /// A picture of a chord sheet; the review names it when nothing could be recognised.
    private static func pictureCandidate(url: URL, reading: PictureSheet.Reading?) -> ImportCandidate {
        guard let reading, reading.chordCount > 0 else {
            return ImportCandidate(url: url, kind: kind(of: url), problems: [String(localized: "No chords recognised; the picture may be too small or blurred to read")])
        }
        return pictureCandidate(url: url, kind: kind(of: url), reading: reading)
    }

    /// A picture read from memory, such as a photo from Photos, named by `name`.
    static func candidate(photo data: Data, name: String) -> ImportCandidate {
        let url = URL(fileURLWithPath: "/photos").appendingPathComponent(name)
        guard let reading = PictureSheet.read(imageData: data), reading.chordCount > 0 else {
            return ImportCandidate(url: url, kind: .picture, problems: [String(localized: "No chords recognised; the photo may be too small or blurred to read")])
        }
        return pictureCandidate(url: url, kind: .picture, reading: reading)
    }

    /// Pages scanned together with the camera, held in memory and never saved: they are one song, named by `name` until its title is read.
    static func candidate(scan pages: [CGImage], name: String, progress: (Int) -> Void = { _ in }, isStopped: () -> Bool = { false }) -> ImportCandidate {
        let url = URL(fileURLWithPath: "/scans").appendingPathComponent(name)
        guard let reading = PictureSheet.read(pages: pages, progress: progress, isStopped: isStopped), reading.chordCount > 0 else {
            return ImportCandidate(url: url, kind: .picture, problems: [String(localized: "No chords recognised; scan the sheet again flat and in good light")])
        }
        return pictureCandidate(url: url, kind: .picture, reading: reading)
    }

    private static func pictureCandidate(url: URL, kind: ImportFileKind, reading: PictureSheet.Reading) -> ImportCandidate {
        var chart = ChordProSong(sections: reading.sections)
        if let title = reading.title { chart.meta["title"] = title }
        if let key = reading.key { chart.meta["key"] = key }
        var c = chartCandidate(url: url, kind: kind, chart: chart, saidKey: nil)
        c.picture = PictureCheck(pages: reading.previews, unsureChords: reading.unsureChords)
        return c
    }

    static func candidate(from reading: SongSelectReading, url: URL) -> ImportCandidate {
        // A sheet that prints no key line has the key of its first chord, as a pasted one does.
        var problems = reading.problems
        if reading.hasChart { problems.removeAll { $0.hasPrefix(ImportProblem.noKeyLine) } }
        var c = ImportCandidate(url: url, kind: .songSelectPDF, title: reading.title, writers: reading.writers,
                                key: reading.writtenKey ?? (reading.hasChart ? reading.firstChordKey : nil),
                                tempo: reading.tempo, time: reading.time, ccliNumber: reading.ccliNumber,
                                sectionCount: reading.sections.count, chordCount: reading.chordCount, problems: problems)
        if problems.isEmpty { c.song = song(from: reading) }
        return c
    }

    /// The song a complete reading saves: ChordPro with the credits as directives, one id per CCLI number.
    static func song(from reading: SongSelectReading) -> Song? {
        guard let title = reading.title, let writtenKey = reading.writtenKey ?? (reading.hasChart ? reading.firstChordKey : nil) else { return nil }
        var chart = ChordProSong(sections: reading.sections)
        chart.meta["title"] = title
        if !reading.writers.isEmpty { chart.meta["artist"] = reading.writers.joined(separator: ", ") }
        chart.meta["key"] = writtenKey
        if let tempo = reading.tempo { chart.meta["tempo"] = String(tempo) }
        if let time = reading.time { chart.meta["time"] = time }
        if !reading.copyright.isEmpty { chart.meta["copyright"] = reading.copyright.joined(separator: " | ") }
        if let ccli = reading.ccliNumber { chart.meta["ccli"] = ccli }
        var credits: [String] = []
        if !reading.writers.isEmpty { credits.append(reading.writers.joined(separator: " | ")) }
        credits += reading.copyright
        if let ccli = reading.ccliNumber { credits.append("CCLI Song #\(ccli)") }
        if let licence = reading.licence { credits.append(licence) }
        // SongSelect's own sheets are one song per CCLI number; any other sheet is one song per title, as it was before it was read by position.
        return Song(id: songID(ccli: reading.sawTerms ? reading.ccliNumber : nil, title: title, prefix: reading.sawTerms ? "pdf" : "cho"), title: title, artist: reading.writers.joined(separator: ", "),
                    key: libraryKey(writtenKey), time: reading.time ?? "4/4", bpm: reading.tempo ?? 80, credits: credits, chordPro: ChordPro.write(chart))
    }

    /// The design's name for a written key; a minor key keeps its tonic ("C#m" is filed under D♭, its chords stay as written).
    static func libraryKey(_ written: String) -> String {
        var tonic = written
        if tonic.hasSuffix("m"), !tonic.hasSuffix("maj") { tonic.removeLast() }
        return KeyNames.normalized(tonic)
    }

    static func songID(ccli: String?, title: String, prefix: String) -> String {
        if let ccli { return "ccli-\(ccli)" }
        let slug = title.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        return "\(prefix)-\(slug.isEmpty ? UUID().uuidString.lowercased() : String(slug.prefix(40)))"
    }

    // MARK: ChordPro

    static func chordProCandidate(url: URL) -> ImportCandidate {
        let kind = kind(of: url)
        guard let text = kind == .document ? documentText(url: url) : plainText(url: url) else {
            return ImportCandidate(url: url, kind: kind, problems: [String(localized: "Not a text file the app can read")])
        }
        return textCandidate(url: url, kind: kind, text: text, emptyProblem: String(localized: "No text found in the file"))
    }

    private static func plainText(url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
    }

    /// The words of a Word or RTF file; the chords are read from where they sit in the text.
    private static func documentText(url: URL) -> String? {
        if url.pathExtension.lowercased() == "docx" { return WordDocument.text(url: url) }
        let type: NSAttributedString.DocumentType = url.pathExtension.lowercased() == "rtfd" ? .rtfd : .rtf
        guard let text = try? NSAttributedString(url: url, options: [.documentType: type], documentAttributes: nil) else { return nil }
        return text.string.replacingOccurrences(of: "\u{2028}", with: "\n").replacingOccurrences(of: "\u{2029}", with: "\n")
    }

    /// OnSong writes the title on the first line, the artist on the next and "Key: G" style lines after it, with no directives.
    /// A file with no ChordPro directive gets them written in, so one reader takes both.
    static func chordProText(from text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        if lines.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("{") }) { return text }
        let known = ["key": "key", "tempo": "tempo", "bpm": "tempo", "time": "time", "time signature": "time", "artist": "artist",
                     "composer": "composer", "copyright": "copyright", "ccli": "ccli", "ccli song #": "ccli", "ccli song number": "ccli"]
        let ignored: Set<String> = ["capo", "flow", "book", "midi", "number", "keywords", "topic", "themes", "tags", "style"]
        func name(of line: String) -> String? {
            guard let colon = line.firstIndex(of: ":"), !line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return line[..<colon].lowercased().trimmingCharacters(in: .whitespaces)
        }
        func isMetadata(_ line: String) -> Bool { name(of: line).map { known[$0] != nil || ignored.contains($0) } ?? false }
        guard let first = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return text }
        let title = lines[first].trimmingCharacters(in: .whitespaces)
        guard !ChordsAboveWords.isLabel(title), !ChordsAboveWords.isChordLine(title) else { return text }
        var head = ["{title: \(title)}"]
        var index = first + 1
        while index < lines.count {
            let line = lines[index].trimmingCharacters(in: .whitespaces)
            if line.isEmpty { break }
            if let colon = line.firstIndex(of: ":") {
                let name = line[..<colon].lowercased().trimmingCharacters(in: .whitespaces)
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !value.isEmpty, let directive = known[name] { head.append("{\(directive): \(value)}") }
                else if !value.isEmpty, ignored.contains(name) { }
                else { break }
            } else if index == first + 1, index + 1 < lines.count, isMetadata(lines[index + 1]), !line.contains("[") {
                head.append("{artist: \(line)}")
            } else { break }
            index += 1
        }
        return (head + [""] + lines[index...]).joined(separator: "\n")
    }

    static func textCandidate(url: URL, kind: ImportFileKind, text: String, emptyProblem: String) -> ImportCandidate {
        var c = ImportCandidate(url: url, kind: kind)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            c.problems.append(emptyProblem)
            return c
        }
        let chart = ChordPro.parse(ChordsAboveWords.convert(chordProText(from: text)).chordPro)
        // The sheet may say its key in words ("Key of G", "Key - C | Tempo - 62"); otherwise the first chord stands for it.
        let saidKey = text.range(of: #"\b(?i:key)\s*(?:of|[-:–])\s*([A-G][#b♯♭]?m?)(?![A-Za-z0-9])"#, options: .regularExpression)
            .flatMap { text[$0].range(of: #"[A-G][#b♯♭]?m?\s*$"#, options: .regularExpression).map { String(text[$0]).trimmingCharacters(in: .whitespaces) } }
        return chartCandidate(url: url, kind: kind, chart: chart, saidKey: saidKey)
    }

    /// The song a read chart makes: the title from the chart or the file name, the key it says or its first chord.
    static func chartCandidate(url: URL, kind: ImportFileKind, chart: ChordProSong, saidKey: String?) -> ImportCandidate {
        var chart = chart
        var c = ImportCandidate(url: url, kind: kind)
        // A sheet with no title takes it from the file name.
        let fileTitle = url.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = chart.title ?? chart.meta["subtitle"] ?? (fileTitle.isEmpty ? nil : fileTitle)
        c.title = title
        if chart.title == nil, let title { chart.meta["title"] = title }
        let writers = [chart.meta["artist"], chart.meta["composer"], chart.meta["lyricist"]].compactMap { $0 }
        c.writers = writers
        c.key = chart.key ?? saidKey ?? chart.chords.first.flatMap { Chord.parse($0)?.root.name(ascii: true) }
        c.tempo = chart.meta["tempo"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        c.time = chart.meta["time"]
        c.ccliNumber = chart.meta["ccli"].map { $0.filter(\.isNumber) }.flatMap { $0.isEmpty ? nil : $0 }
        c.sectionCount = chart.sections.count
        c.chordCount = chart.sections.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.segments.filter { $0.chord != nil }.count } }
        if title == nil { c.problems.append(String(localized: "No {title} line")) }
        if c.chordCount == 0 { c.problems.append(String(localized: "No chords found")) }
        guard let title, c.problems.isEmpty, let key = c.key else { return c }
        var credits: [String] = []
        if let composer = chart.meta["composer"] { credits.append("Music: \(composer)") }
        if let lyricist = chart.meta["lyricist"] { credits.append("Words: \(lyricist)") }
        if let artist = chart.meta["artist"], credits.isEmpty { credits.append(artist) }
        if let copyright = chart.meta["copyright"] { credits.append(copyright) }
        if let ccli = c.ccliNumber { credits.append("CCLI Song #\(ccli)") }
        c.song = Song(id: songID(ccli: c.ccliNumber, title: title, prefix: "cho"), title: title, artist: writers.first ?? "", key: libraryKey(key),
                      time: c.time ?? "4/4", bpm: c.tempo ?? 80, credits: credits, chordPro: ChordPro.write(chart))
        return c
    }

    // MARK: Review

    /// A song's CCLI number: its credits line, or the chart's {ccli} directive. A synced song has a server id, so the number is what matches it.
    static func ccliNumber(of song: Song) -> String? {
        if let n = SongEditorDraft.ccliNumber(in: song.credits) { return n }
        let digits = song.chart.meta["ccli"]?.filter(\.isNumber)
        return digits?.isEmpty == false ? digits : nil
    }

    /// Groups the readable files into songs, one per CCLI number, and names what could not be read. Nothing is saved.
    static func review(_ candidates: [ImportCandidate], existing: [Song]) -> ImportReview {
        var review = ImportReview(fileCount: candidates.count)
        let existingIDs = Set(existing.map(\.id))
        let existingCCLI = Set(existing.compactMap(ccliNumber))
        var index: [String: Int] = [:]
        for candidate in candidates.sorted(by: { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }) {
            guard let song = candidate.song, candidate.isComplete else {
                review.unreadable.append(candidate)
                continue
            }
            if let i = index[song.id] {
                review.songs[i].files.append(candidate.fileName)
                if let key = candidate.key.map(libraryKey), key != review.songs[i].song.key, !review.songs[i].otherKeys.contains(key) {
                    review.songs[i].otherKeys.append(key)
                }
            } else {
                index[song.id] = review.songs.count
                review.songs.append(ImportSong(song: song, files: [candidate.fileName], alreadyInLibrary: existingIDs.contains(song.id) || ccliNumber(of: song).map(existingCCLI.contains) == true, picture: candidate.picture))
            }
        }
        return review
    }
}

/// The files of one import while several readers read them: which file is next, what each file gave and how many are read.
private final class FolderReading: @unchecked Sendable {
    private let lock = NSLock()
    private let progress: (@Sendable (Int, Int) -> Void)?
    private var read: [ImportCandidate?]
    private var taken = 0
    private var done = 0

    init(count: Int, progress: (@Sendable (Int, Int) -> Void)?) {
        read = Array(repeating: nil, count: count)
        self.progress = progress
    }

    /// The index of the next file to read, or nil when every file is taken.
    func next() -> Int? {
        lock.withLock {
            guard taken < read.count else { return nil }
            taken += 1
            return taken - 1
        }
    }

    /// Keeps a file's reading and counts it. The count is passed on inside the lock, so the counts arrive in order.
    func finish(_ index: Int, _ candidate: ImportCandidate) {
        lock.withLock {
            read[index] = candidate
            done += 1
            progress?(done, read.count)
        }
    }

    var candidates: [ImportCandidate] { lock.withLock { read.compactMap { $0 } } }
}
