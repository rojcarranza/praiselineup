import Foundation
import UniformTypeIdentifiers

// Import song files (PRE-9 piece 5): SongSelect PDFs and ChordPro files become songs after a review, one song per CCLI number.

enum ImportFileKind: String {
    case songSelectPDF, chordPro, unknown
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

    var id: String { url.path }
    var fileName: String { url.lastPathComponent }
    var isComplete: Bool { problems.isEmpty && song != nil }
}

/// One song the review would save, with the files it came from. Several keys of one song become one song.
struct ImportSong: Identifiable, Hashable {
    var song: Song
    var files: [String]
    /// Keys of the other files of this song, which the app changes to itself.
    var otherKeys: [String] = []
    var alreadyInLibrary = false

    var id: String { song.id }
}

struct ImportReview: Hashable {
    var songs: [ImportSong] = []
    var unreadable: [ImportCandidate] = []
    var fileCount = 0

    var newSongs: [Song] { songs.filter { !$0.alreadyInLibrary }.map(\.song) }
    var alreadyCount: Int { songs.filter(\.alreadyInLibrary).count }
}

enum SongImport {
    static let chordProExtensions: Set<String> = ["cho", "chopro", "crd", "chordpro", "pro", "txt"]
    /// What the file picker offers: PDFs, ChordPro files (Info.plist declares the type), plain text and whole folders.
    static var contentTypes: [UTType] { [.pdf, .folder, UTType(importedAs: "org.chordpro.chordpro"), .plainText] }

    /// Reads what the person picked: a folder gives its PDFs and ChordPro files by name. Files are read where they are,
    /// inside the folder's security scope, and nothing is copied or saved here; the review does the saving.
    static func read(_ picked: [URL], progress: ((Int, Int) -> Void)? = nil) -> [ImportCandidate] {
        let groups = picked.map { root -> (root: URL, files: [URL]) in
            let scoped = root.startAccessingSecurityScopedResource()
            defer { if scoped { root.stopAccessingSecurityScopedResource() } }
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else { return (root, [root]) }
            let inside = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            return (root, inside.filter { kind(of: $0) != .unknown }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
        }
        let total = groups.reduce(0) { $0 + $1.files.count }
        var done = 0
        var candidates: [ImportCandidate] = []
        for group in groups {
            let scoped = group.root.startAccessingSecurityScopedResource()
            defer { if scoped { group.root.stopAccessingSecurityScopedResource() } }
            for file in group.files {
                candidates.append(candidate(for: file))
                done += 1
                progress?(done, total)
            }
        }
        return candidates
    }

    static func kind(of url: URL) -> ImportFileKind {
        let ext = url.pathExtension.lowercased()
        if SongSelectPDF.fileExtensions.contains(ext) { return .songSelectPDF }
        if chordProExtensions.contains(ext) { return .chordPro }
        return .unknown
    }

    /// Reads one file. Nothing is saved here; the review does that.
    static func candidate(for url: URL) -> ImportCandidate {
        switch kind(of: url) {
        case .songSelectPDF:
            return candidate(from: SongSelectPDF.read(url: url), url: url)
        case .chordPro:
            return chordProCandidate(url: url)
        case .unknown:
            return ImportCandidate(url: url, kind: .unknown, problems: ["Not a PDF or ChordPro file"])
        }
    }

    static func candidate(from reading: SongSelectReading, url: URL) -> ImportCandidate {
        var c = ImportCandidate(url: url, kind: .songSelectPDF, title: reading.title, writers: reading.writers, key: reading.writtenKey,
                                tempo: reading.tempo, time: reading.time, ccliNumber: reading.ccliNumber,
                                sectionCount: reading.sections.count, chordCount: reading.chordCount, problems: reading.problems)
        if reading.isComplete { c.song = song(from: reading) }
        return c
    }

    /// The song a complete reading saves: ChordPro with the credits as directives, one id per CCLI number.
    static func song(from reading: SongSelectReading) -> Song? {
        guard let title = reading.title, let writtenKey = reading.writtenKey else { return nil }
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
        return Song(id: songID(ccli: reading.ccliNumber, title: title, prefix: "pdf"), title: title, artist: reading.writers.joined(separator: ", "),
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
        var c = ImportCandidate(url: url, kind: .chordPro)
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            c.problems.append("Not a text file the app can read")
            return c
        }
        let chart = ChordPro.parse(text)
        let title = chart.title ?? chart.meta["subtitle"]
        c.title = title
        let writers = [chart.meta["artist"], chart.meta["composer"], chart.meta["lyricist"]].compactMap { $0 }
        c.writers = writers
        c.key = chart.key ?? chart.chords.first.flatMap { Chord.parse($0)?.root.name(ascii: true) }
        c.tempo = chart.meta["tempo"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        c.time = chart.meta["time"]
        c.ccliNumber = chart.meta["ccli"].map { $0.filter(\.isNumber) }.flatMap { $0.isEmpty ? nil : $0 }
        c.sectionCount = chart.sections.count
        c.chordCount = chart.sections.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.segments.filter { $0.chord != nil }.count } }
        if title == nil { c.problems.append("No {title} line") }
        if c.chordCount == 0 { c.problems.append("No chords found") }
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
                review.songs.append(ImportSong(song: song, files: [candidate.fileName], alreadyInLibrary: existingIDs.contains(song.id) || ccliNumber(of: song).map(existingCCLI.contains) == true))
            }
        }
        return review
    }
}
