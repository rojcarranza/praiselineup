import ChordKit
import Domain
import Foundation
import PDFKit
import SongForms

@testable import PraiseLineup

// Every form of song a file can hold (SongForms, made up from a fixed seed), brought in by the app's own import code. A line of input is
//
//   <kind> <n> of <m>    every m-th song from the n-th as files of that kind (SongFile), whole and cut short
//   songs <n> of <m>     those songs opened, saved, moved to every key and back, and read back (SongRoundTrip)
//
// and its answer is "nothing lost", or the first thing that was. A whole file is read as the song it was made from. A file cut short is
// refused, or keeps every word and chord the format's own reader still finds in it (docs/PRD.md, section 6.6 rule 26).

setvbuf(stdout, nil, _IOLBF, 0)

private let forms = SongForm.all()
private let cuts = 3

private func missing(_ form: SongForm, _ kind: SongFile, in folder: URL) throws -> String? {
    let name = "song \(form.number) as \(kind.rawValue)"
    let url = folder.appendingPathComponent("song.\(kind.ending)")
    let data = kind.data(of: form)
    try data.write(to: url)
    let read = SongImport.candidate(for: url)
    guard let song = read.song else { return "\(name) was refused: \(read.problems.joined(separator: ", "))" }
    if let difference = SongFacts(kind.said(of: form)).difference(from: SongFacts(song.chart)) { return "\(name): \(difference)" }

    var random = SeededRandom(state: SongForm.seed &+ UInt64(form.number))
    for _ in 0..<cuts {
        let cut = data.prefix(Int.random(in: 1..<data.count, using: &random))
        try cut.write(to: url)
        guard let song = SongImport.candidate(for: url).song else { continue }
        // What is left of the file, as a reader that is not the app's sees it. A Word or RTF file that ends early has no such text.
        let left: String? =
            switch kind {
            case .chordPro, .sheet: String(decoding: cut, as: UTF8.self)
            case .word, .rtf: nil
            case .pdf: PDFDocument(data: cut)?.string
            }
        guard let left else { return "\(name) cut after \(cut.count) of \(data.count) bytes was saved as whole" }
        let values = kind == .chordPro ? left : withoutNames(left)
        if let word = SongRoundTrip.missing(from: song.chordPro, of: values) {
            if CommandLine.arguments.contains("--show") { print("--- left\n\(left)\n--- read\n\(song.chordPro)---") }
            return "\(name) cut after \(cut.count) of \(data.count) bytes lost “\(word)”"
        }
    }
    return nil
}

/// The sheet without the names of its header lines, "Key: ", "Key - " and the like, which a chart keeps as directives.
private func withoutNames(_ sheet: String) -> String {
    let names = ChordPro.headerNames.map { $0.replacingOccurrences(of: "_", with: " ") }.joined(separator: "|")
    return sheet.replacingOccurrences(of: "(?im)(^|\\| )(\(names)) ?[-:]", with: " ", options: .regularExpression)
        .replacingOccurrences(of: "CCLI Song #", with: "")
}

let folder = FileManager.default.temporaryDirectory.appendingPathComponent("song-files-\(UUID().uuidString)", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }

while let line = readLine() {
    let words = line.split(separator: " ").map(String.init)
    guard words.count == 4, let part = Int(words[1]), words[2] == "of", let parts = Int(words[3]), 1...parts ~= part else {
        fatalError("not a case: \(line)")
    }
    let asked = forms.filter { $0.number % parts == part - 1 }
    guard !asked.isEmpty else { fatalError("no songs in: \(line)") }
    var faults: [String] = []
    for form in asked {
        if words[0] == "songs" {
            faults += SongRoundTrip.saveFaults(form) + SongRoundTrip.keyFaults(form) + SongRoundTrip.noteFaults(form)
        } else {
            guard let kind = SongFile(rawValue: words[0]) else { fatalError("no such kind of file: \(line)") }
            if let fault = try autoreleasepool(invoking: { try missing(form, kind, in: folder) }) { faults.append(fault) }
        }
    }
    if CommandLine.arguments.contains("--all") { print(faults.map { "  \($0)\n" }.joined(), terminator: "") }
    print(faults.first.map { "\(faults.count) lost: \($0)" } ?? "nothing lost")
}
