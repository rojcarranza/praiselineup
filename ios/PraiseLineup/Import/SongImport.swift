import ChordKit
import Domain
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

// Import a chord sheet, Files (PRE-9 piece 5): SongSelect PDFs, ChordPro, OnSong, plain text, Word and RTF files, pictures and any PDF chord sheet
// become songs after a review. A file is read by what is inside it, never by its name (PLS-1190, model rule 1). A song with a CCLI number
// is one song however many files hold it.

/// Namespace and text reading: see `SongImportText.swift`.
extension SongImport {
    /// What the file picker offers: every file and every folder, since a chord sheet may carry any name or none.
    static var contentTypes: [UTType] { [.item, .folder] }

    /// How many files are read at once: one per processor core, and at most eight, since a picture-only PDF holds a whole page
    /// drawn at three times its size while it is read.
    static let readers = min(8, max(1, ProcessInfo.processInfo.activeProcessorCount))

    /// Reads what the person picked: a folder gives every file inside it. Files are read where they are,
    /// inside the folder's security scope, and nothing is copied or saved here; the review does the saving.
    /// `readers` files are read at once, each as `candidate(for:)` reads it alone, and they come back in the order listed. `isStopped` is asked before each file.
    /// `progress` hears how many files are read so far, 1 to the total, each count once and in order, on the thread that
    /// finished that file; the next count waits for it, so it only passes the count on.
    static func read(
        _ picked: [URL], readers: Int = SongImport.readers, progress: (@Sendable (Int, Int) -> Void)? = nil,
        isStopped: @escaping @Sendable () -> Bool = { false }
    ) -> [ImportCandidate] {
        let groups = picked.map { root -> (root: URL, files: [URL]) in
            let scoped = root.startAccessingSecurityScopedResource()
            defer { if scoped { root.stopAccessingSecurityScopedResource() } }
            guard isFolder(root) else { return (root, [root]) }
            // Every visible entry is a file to read, so none is left out in silence; the review names the ones that are no chord sheet.
            let inside = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            return (root, inside.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
        }
        let files = groups.flatMap(\.files)
        // Every picked file and folder stays open for reading until the last file is read.
        let scoped = groups.map(\.root).filter { $0.startAccessingSecurityScopedResource() }
        defer { for url in scoped { url.stopAccessingSecurityScopedResource() } }
        let reading = FolderReading(count: files.count, progress: progress)
        // Each reader takes the next file no one has taken, so a slow picture holds up one reader, not the files after it.
        DispatchQueue.concurrentPerform(iterations: max(1, min(readers, files.count))) { _ in
            // A stopped read takes no further file; the ones being read finish.
            while !isStopped(), let index = reading.next() {
                reading.finish(index, autoreleasepool { candidate(for: files[index], isStopped: isStopped) })
            }
        }
        return reading.candidates
    }

    /// How a file is read, told from its first bytes (a PDF mark, RTF's opening, a zip holding a Word file, a picture the system decodes, text).
    /// Only an .rtfd package is told by the system's content type, since its bytes are a folder's.
    static func kind(of url: URL) -> ImportFileKind { format(of: url).kind }

    private enum Format {
        case pdf, rtf, rtfd, word, picture, text, folder, unreadable

        var kind: ImportFileKind {
            switch self {
            case .pdf: .songSelectPDF
            case .rtf, .rtfd, .word: .document
            case .picture: .picture
            case .text: .chordPro
            case .folder, .unreadable: .unknown
            }
        }
    }

    /// The longest text file read as a chord sheet; a larger file is a recording, a log or an archive.
    private static let longestText = 5_000_000
    private static let sniffed = 65_536

    /// A folder, as a picked item or an entry of one. An .rtfd package is a folder on disk and a file to the person.
    static func isFolder(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue && !isRTFDPackage(url)
    }

    private static func isRTFDPackage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)?.conforms(to: .rtfd) == true
    }

    /// The longest zip tried as a Word file; WordDocument holds the whole file in memory, up to eight at once, so a backup or stems folder is skipped.
    private static let longestWord = 25_000_000

    private static func format(of url: URL) -> Format { classify(url).format }

    /// The file's format, and for a Word file its text, which the check had to read and the reader then does not read again.
    private static func classify(_ url: URL) -> (format: Format, wordText: String?) {
        if isRTFDPackage(url) { return (.rtfd, nil) }
        if isFolder(url) { return (.folder, nil) }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return (.unreadable, nil) }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: sniffed), !head.isEmpty else { return (.unreadable, nil) }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? head.count
        if head.prefix(1024).range(of: Data("%PDF-".utf8)) != nil { return (.pdf, nil) }
        if head.starts(with: Data(#"{\rtf"#.utf8)) { return (.rtf, nil) }
        if head.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
            guard size <= longestWord, let text = WordDocument.text(url: url) else { return (.unreadable, nil) }
            return (.word, text)
        }
        if isPicture(url) { return (.picture, nil) }
        return (size <= longestText && decodedText(head) != nil ? .text : .unreadable, nil)
    }

    /// Whether a pick may hold pictures to read, for the overlay's words: a folder, a PDF or a picture, told without decoding anything.
    /// The picked files are opened inside their security scope, which a file from iCloud Drive or another provider needs.
    static func mayHoldPictures(_ urls: [URL]) -> Bool {
        urls.contains { url in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if isFolder(url) { return true }
            guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
            defer { try? handle.close() }
            if let head = try? handle.read(upToCount: 1024), head.range(of: Data("%PDF-".utf8)) != nil { return true }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let type = CGImageSourceGetType(source) else { return false }
            return UTType(type as String)?.conforms(to: .image) == true
        }
    }

    /// A picture the system decodes in full; a file cut short or damaged is not one.
    private static func isPicture(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0,
            let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }), type.conforms(to: .image)
        else { return false }
        // The status says "complete" for a PNG cut short, so the picture is decoded, at thumbnail size, which is cheap for a JPEG or HEIC.
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 32]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) != nil
    }

    /// The text of a file's bytes, or nil when they are not text: a UTF-8 or UTF-16 mark gives its encoding, otherwise the bytes must hold no
    /// control character a text file never has, and read as UTF-8 or, failing that, as Windows-1252.
    static func decodedText(_ data: Data) -> String? {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { return String(data: data.dropFirst(3), encoding: .utf8) }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        guard !data.contains(where: { $0 < 0x09 || ($0 > 0x0D && $0 < 0x20 && $0 != 0x1A && $0 != 0x1B) }) else { return nil }
        return String(data: data, encoding: .utf8) ?? textBeforeCutLetter(data) ?? String(data: data, encoding: .windowsCP1252)
            ?? String(data: data, encoding: .isoLatin1)
    }

    /// The text of a UTF-8 file that ends inside a letter of two to four bytes, without that letter. As Windows-1252 every "é" in it would read
    /// as "Ã©". One such byte after plain ASCII is a whole Windows-1252 letter, so there it is no sign of UTF-8.
    private static func textBeforeCutLetter(_ data: Data) -> String? {
        guard let lead = data.suffix(3).lastIndex(where: { $0 >= 0xC2 }), data[lead...].dropFirst().allSatisfy({ 0x80..<0xC0 ~= $0 }) else { return nil }
        let before = data[..<lead]
        guard data.endIndex - lead > 1 || before.contains(where: { $0 >= 0x80 }) else { return nil }
        return String(data: before, encoding: .utf8)
    }

    /// Reads one file. Nothing is saved here; the review does that.
    static func candidate(for url: URL, isStopped: () -> Bool = { false }) -> ImportCandidate {
        let (format, wordText) = classify(url)
        switch format {
        case .pdf:
            let reading = SongSelectPDF.read(url: url)
            if reading.pageCount == 0 { return notRead(url, kind: format.kind) }
            // The text layer as one string, read only when the position reader found no chart: most sheets never need the file opened again.
            lazy var text = PDFDocument(url: url)?.string
            // A PDF whose pages are pictures has no text layer: the words and chords are read off the pictures.
            if reading.sections.isEmpty, text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
                return pictureCandidate(url: url, kind: format.kind, reading: PictureSheet.read(pdf: url))
            }
            // Every PDF with selectable text is read by where its text sits on the page, SongSelect's or any other chord sheet's: a title
            // and chords are enough. A sheet the position reader finds no chart in goes through the same reader as a pasted text.
            var read = candidate(from: reading, url: url)
            if !reading.hasChart, reading.ccliNumber == nil, let text {
                // Some viewers print a bare "Page 1" first line; it is not the song's title.
                let sheet = text.replacingOccurrences(of: #"\A\s*Page \d+[ \t]*\n"#, with: "", options: .regularExpression)
                read = textCandidate(url: url, kind: .songSelectPDF, text: sheet, emptyProblem: String(localized: "No text to read; the pages may be pictures"))
            }
            return read.song == nil ? read : read.leavingOut(pages: UnreadPages.among(reading, of: url, isStopped: isStopped))
        case .picture:
            return pictureCandidate(url: url, kind: .picture, reading: PictureSheet.read(image: url))
        case .text, .rtf, .rtfd, .word:
            return chordProCandidate(url: url, format: format, wordText: wordText)
        case .folder:
            return ImportCandidate(url: url, kind: .unknown, problems: [String(localized: "Not saved: this is a folder; pick it to read the files inside")])
        case .unreadable:
            return notRead(url, kind: .unknown)
        }
    }

    private static func notRead(_ url: URL, kind: ImportFileKind) -> ImportCandidate {
        ImportCandidate(url: url, kind: kind, problems: [notReadLine])
    }

    /// A picture of a chord sheet; the review names it when nothing could be recognised.
    private static func pictureCandidate(url: URL, kind: ImportFileKind, reading: PictureSheet.Reading?) -> ImportCandidate {
        guard let reading, reading.chordCount > 0 else {
            return ImportCandidate(
                url: url, kind: kind, problems: [String(localized: "No chords recognised; the picture may be too small or blurred to read")])
        }
        return pictureCandidate(url: url, kind: kind, reading: reading)
    }

    /// A picture read from memory, such as a photo from Photos, named by `name`.
    static func candidate(photo data: Data, name: String) -> ImportCandidate {
        let url = URL(fileURLWithPath: "/photos").appendingPathComponent(name)
        guard let reading = PictureSheet.read(imageData: data), reading.chordCount > 0 else {
            return ImportCandidate(
                url: url, kind: .picture, problems: [String(localized: "No chords recognised; the photo may be too small or blurred to read")])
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
        return c.leavingOut(pages: reading.unreadPages)
    }

    static func candidate(from reading: SongSelectReading, url: URL) -> ImportCandidate {
        // A sheet that prints no key line has the key of its first chord, as a pasted one does.
        var problems = reading.problems
        if reading.hasChart { problems.removeAll { $0.hasPrefix(ImportProblem.noKeyLine) } }
        var c = ImportCandidate(
            url: url, kind: .songSelectPDF, title: reading.title.map(GodRule.text), writers: reading.allWriters,
            key: reading.writtenKey ?? (reading.hasChart ? reading.firstChordKey : nil),
            tempo: reading.tempo, time: reading.time, ccliNumber: reading.ccliNumber,
            sectionCount: reading.sections.count, chordCount: reading.chordCount, problems: problems)
        if problems.isEmpty { c.song = song(from: reading) }
        return c
    }

    /// The song a complete reading saves: ChordPro with the credits as directives, one id per CCLI number.
    static func song(from reading: SongSelectReading) -> Song? {
        guard let title = reading.title, let writtenKey = reading.writtenKey ?? (reading.hasChart ? reading.firstChordKey : nil) else { return nil }
        var chart = ChordProSong(meta: reading.namedHeaders, sections: reading.sections)
        chart.meta["title"] = title
        chart.meta["subtitle"] = reading.subtitle
        if !reading.writers.isEmpty { chart.meta["artist"] = reading.writers.joined(separator: ", ") }
        chart.meta["key"] = writtenKey
        if let tempo = reading.writtenTempo { chart.meta["tempo"] = tempo }
        if let time = reading.time { chart.meta["time"] = time }
        if !reading.copyright.isEmpty { chart.meta["copyright"] = reading.copyright.joined(separator: " | ") }
        if let ccli = reading.ccliNumber { chart.meta["ccli"] = ccli }
        var credits: [String] = []
        if !reading.writers.isEmpty { credits.append(reading.writers.joined(separator: " | ")) }
        if let composer = reading.namedHeaders["composer"] { credits.append("Music: \(composer)") }
        if let lyricist = reading.namedHeaders["lyricist"] { credits.append("Words: \(lyricist)") }
        credits += reading.copyright
        if let ccli = reading.ccliNumber { credits.append("CCLI Song #\(ccli)") }
        if let licence = reading.licence { credits.append(licence) }
        // SongSelect's own sheets are one song per CCLI number; any other sheet is one song per title, as it was before it was read by position.
        return Song(
            id: songID(ccli: reading.sawTerms ? reading.ccliNumber : nil, title: title, prefix: reading.sawTerms ? "pdf" : "cho"), title: title,
            artist: reading.writers.isEmpty ? reading.allWriters.first ?? "" : reading.writers.joined(separator: ", "),
            key: libraryKey(writtenKey), time: reading.time ?? "4/4", bpm: reading.tempo ?? 80, credits: credits, chordPro: ChordPro.write(chart))
    }

    // MARK: ChordPro

    private static func chordProCandidate(url: URL, format: Format, wordText: String?) -> ImportCandidate {
        let kind = format.kind
        guard let text = format == .text ? plainText(url: url) : wordText ?? documentText(url: url, format: format) else {
            return notRead(url, kind: kind)
        }
        let read = textCandidate(url: url, kind: kind, text: text, emptyProblem: notReadLine)
        guard read.song != nil, hasPictureWithChords(url: url, format: format) else { return read }
        return read.leavingOut(because: String(localized: "A picture in it could not be read"))
    }

    /// Whether a picture between the words of a document holds chords. The pictures are taken out one at a time, since together they can be large.
    private static func hasPictureWithChords(url: URL, format: Format) -> Bool {
        switch format {
        case .word: return WordDocument.hasPicture(url: url, where: UnreadPages.holdsUnreadChords)
        case .rtf, .rtfd:
            let inside = format == .rtfd ? (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [] : []
            return inside.contains {
                $0.pathExtension.lowercased() != "rtf" && (try? Data(contentsOf: $0)).map(UnreadPages.holdsUnreadChords) ?? false
            } || richText(url: url, format: format).map { RTFPictures.contains(in: $0, where: UnreadPages.holdsUnreadChords) } ?? false
        case .pdf, .picture, .text, .folder, .unreadable: return false
        }
    }

    private static func plainText(url: URL) -> String? {
        (try? Data(contentsOf: url)).flatMap(decodedText)
    }

    /// The RTF text of a file or a package, which has it in TXT.rtf, usually with its pictures as files beside it. Nil too when the end of a picture
    /// stored as raw bytes cannot be told.
    private static func richText(url: URL, format: Format) -> Data? {
        let read = try? Data(contentsOf: format == .rtfd ? url.appendingPathComponent("TXT.rtf") : url)
        guard var file = read.flatMap(RTFRawBytes.writtenAsDigits) else { return nil }
        // The system's reader never comes back from an `expandedcolortbl` group whose last color has no `;` after it, as in a file cut off there.
        // The import needs no colors, and the reader passes over a group whose name it does not know.
        let colors = Data(#"\expandedcolortbl"#.utf8)
        var rest = file.startIndex
        while let name = file.range(of: colors, in: rest..<file.endIndex) {
            file[name.upperBound - 1] = UInt8(ascii: "x")
            rest = name.upperBound
        }
        return file
    }

    /// The words of an RTF or RTFD file (Word text comes from `classify`); the chords are read from where they sit in the text.
    private static func documentText(url: URL, format: Format) -> String? {
        guard let file = richText(url: url, format: format),
            let text = try? NSAttributedString(data: file, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        else { return nil }
        return text.string.replacingOccurrences(of: "\u{2028}", with: "\n").replacingOccurrences(of: "\u{2029}", with: "\n")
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
