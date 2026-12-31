import ChordKit
import CoreGraphics
import Domain
import Foundation

// The part of song import that reads chord text and groups songs for the review. It holds no file, PDF or picture code, so the share extension
// compiles it too (PLS-649). `SongImport.swift` keeps the readers of files.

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
    /// Set when Save added it and the free limit held others back, so the next Save adds only those.
    var savedHere = false
    /// Set when the song was read off a picture: it opens on the check page before it can be saved.
    var picture: PictureCheck?

    var id: String { song.id }
    var isNew: Bool { !alreadyInLibrary && !savedByEditor && !savedHere }
}

struct ImportReview: Hashable {
    var songs: [ImportSong] = []
    var unreadable: [ImportCandidate] = []
    var fileCount = 0

    /// The songs read off pictures, which the check page shows before the review.
    var pictureSongs: [ImportSong] { songs.filter { $0.picture != nil && !$0.alreadyInLibrary && !$0.savedByEditor } }
    var newSongs: [Song] { songs.filter(\.isNew).map(\.song) }
    var alreadyCount: Int { songs.filter(\.alreadyInLibrary).count }
    var savedByEditorCount: Int { songs.filter(\.savedByEditor).count }

    /// Hands each new song to `add` and marks the ones it took, which it answers. A song `add` refused stays new.
    mutating func save(with add: (Song) -> Bool) -> [Song] {
        var saved: [Song] = []
        for i in songs.indices where songs[i].isNew && add(songs[i].song) {
            songs[i].savedHere = true
            saved.append(songs[i].song)
        }
        return saved
    }

    /// The line at the top of the review: what was read, what is left to save, what was in the library and what the editor saved.
    var summary: String {
        var parts = [String(localized: "\(fileCount) files read.")]
        if newSongs.isEmpty {
            if self.songs.isEmpty {
                parts.append(String(localized: "No song to save."))
            } else if alreadyCount == 0 {
                parts.append(String(localized: "Every song is saved."))
            } else if savedByEditorCount == 0 {
                parts.append(String(localized: "Every song is already in your library."))
            } else {
                parts.append(String(localized: "Every song is saved or already in your library."))
            }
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

/// Namespace shared by the file readers (`SongImport.swift`) and the text reading and review below.
enum SongImport {}

extension SongImport {
    /// The line the review shows for a file that holds no song, as the design draws it.
    static var notReadLine: String { String(localized: "Not saved: this file could not be read") }
    static var noChordsLine: String { String(localized: "Not saved: no chords found in this file") }

    /// The design's name for a written key; a minor key stays minor ("C#m" is filed under C♯m), so its Key sheet offers the minor keys.
    static func libraryKey(_ written: String) -> String { KeyNames.normalized(written) }

    static func songID(ccli: String?, title: String, prefix: String) -> String {
        if let ccli { return "ccli-\(ccli)" }
        let slug = title.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        return "\(prefix)-\(slug.isEmpty ? UUID().uuidString.lowercased() : String(slug.prefix(40)))"
    }

    /// The directive of each header line a sheet prints by name: every one a chart can have, "Original key: E" among them, and other names sheets use.
    static let printedHeaders: [String: String] = {
        var known = ["bpm": "tempo", "time signature": "time", "ccli song #": "ccli", "ccli song number": "ccli"]
        for name in ChordPro.headerNames where name != "title" { known[name.replacingOccurrences(of: "_", with: " ")] = name }
        return known
    }()

    /// OnSong writes the title on the first line, the artist on the next and "Key: G" style lines after it, with no directives.
    /// A file with no ChordPro directive gets them written in, so one reader takes both.
    static func chordProText(from text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        if lines.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("{") }) { return text }
        let known = printedHeaders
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
                if !value.isEmpty, let directive = known[name] {
                    head.append("{\(directive): \(value)}")
                } else if !value.isEmpty, ignored.contains(name) {
                } else {
                    break
                }
            } else if index == first + 1, index + 1 < lines.count, isMetadata(lines[index + 1]), !line.contains("[") {
                head.append("{artist: \(line)}")
            } else {
                break
            }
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
        c.title = title.map(GodRule.text)
        if chart.title == nil, let title { chart.meta["title"] = title }
        let writers = [chart.meta["artist"], chart.meta["composer"], chart.meta["lyricist"]].compactMap { $0 }
        c.writers = writers
        c.key = chart.key ?? saidKey ?? chart.chords.first.flatMap { Chord.parse($0)?.root.name(ascii: true) }
        c.tempo = chart.meta["tempo"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        c.time = chart.meta["time"]
        c.ccliNumber = chart.meta["ccli"].flatMap(CCLINumber.plain)
        c.sectionCount = chart.sections.count
        c.chordCount = chart.sections.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.segments.filter { $0.chord != nil }.count } }
        if title == nil { c.problems.append(String(localized: "No {title} line")) }
        if c.chordCount == 0 { c.problems.append(SongImport.noChordsLine) }
        guard let title, c.problems.isEmpty, let key = c.key else { return c }
        var credits: [String] = []
        if let composer = chart.meta["composer"] { credits.append("Music: \(composer)") }
        if let lyricist = chart.meta["lyricist"] { credits.append("Words: \(lyricist)") }
        if let artist = chart.meta["artist"], credits.isEmpty { credits.append(artist) }
        if let copyright = chart.meta["copyright"] { credits.append(copyright) }
        if let ccli = c.ccliNumber { credits.append("CCLI Song #\(ccli)") }
        c.song = Song(
            id: songID(ccli: c.ccliNumber, title: title, prefix: "cho"), title: title, artist: writers.first ?? "", key: libraryKey(key),
            time: c.time ?? "4/4", bpm: c.tempo ?? 80, credits: credits, chordPro: ChordPro.write(chart))
        return c
    }

    // MARK: Review

    /// A song's CCLI number: its credits line, or the chart's {ccli} directive. A synced song has a server id, so the number is what matches it.
    static func ccliNumber(of song: Song) -> String? {
        CCLINumber.find(in: song.credits) ?? song.chart.meta["ccli"].flatMap(CCLINumber.plain)
    }

    /// The id a song's sheet gave it, without the number `SavedState.freeSongID` put after it because another library held that id.
    static func sheetID(_ id: String) -> String { id.replacing(/^((?:cho|pdf|ccli)-[^-]+)-\d+$/) { String($0.1) } }

    /// Whether the library already holds this song: the same id, or the same CCLI number (a synced song has a server id, so the number matches it).
    /// The share panel asks this of the ids and numbers the app handed over, so it counts a held song the way the review does.
    static func isHeld(_ song: Song, ids: Set<String>, ccli: Set<String>) -> Bool {
        ids.contains(song.id) || ccliNumber(of: song).map(ccli.contains) == true
    }

    /// Groups the readable files into songs, one per CCLI number, and names what could not be read. Nothing is saved.
    static func review(_ candidates: [ImportCandidate], existing: [Song]) -> ImportReview {
        var review = ImportReview(fileCount: candidates.count)
        let existingIDs = Set(existing.map { sheetID($0.id) })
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
                review.songs.append(
                    ImportSong(
                        song: song, files: [candidate.fileName], alreadyInLibrary: isHeld(song, ids: existingIDs, ccli: existingCCLI),
                        picture: candidate.picture))
            }
        }
        return review
    }
}
