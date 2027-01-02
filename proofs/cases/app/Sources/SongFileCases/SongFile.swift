import AppKit
import PDFKit
import SongForms

/// A made-up song (`SongForm`) as each kind of file Add song reads, written as programs write one.
enum SongFile: String, CaseIterable {
    case chordPro, sheet, word, rtf, pdf

    var ending: String {
        switch self {
        case .chordPro: "cho"
        case .sheet: "txt"
        case .word: "docx"
        case .rtf: "rtf"
        case .pdf: "pdf"
        }
    }

    /// The song as this kind of file says it. A printed sheet has no line for a song's notes, singers, tags, beats and order. In
    /// chords above words a section's name with nothing under it stays a name; the PDF reader takes it for that section played again.
    func said(of form: SongForm) -> SongForm {
        guard self != .chordPro else { return form }
        var sheet = form.printed
        if self == .pdf {
            if let at = sheet.headers.firstIndex(where: { $0.name == "subtitle" }), Self.subtitleStyle(of: form) == .inBrackets {
                sheet.headers[at].value = "(\(sheet.headers[at].value))"
            }
        } else {
            for s in sheet.sections.indices {
                guard let played = sheet.sections[s].repeatOf else { continue }
                sheet.sections[s].label = played
                sheet.sections[s].repeatOf = nil
                sheet.sections[s].notes = []
            }
        }
        return sheet
    }

    /// How a PDF prints the song's subtitle: as "Subtitle: Evening hymn", or as a line under the writers that no name explains, which can stand in
    /// brackets. A sheet with no writers names it, since a line right under the title is read as the writers, unless it is in brackets.
    private enum SubtitleStyle { case named, plain, inBrackets }
    private static func subtitleStyle(of form: SongForm) -> SubtitleStyle {
        switch form.number % 3 {
        case 0: .named
        case 1: form.value("artist") == nil ? .named : .plain
        default: .inBrackets
        }
    }

    /// The file's text, before the format is put around it.
    func text(of form: SongForm) -> String {
        let form = said(of: form)
        switch self {
        case .chordPro: return form.chordPro
        case .sheet, .word, .rtf: return form.chordsAboveWords
        case .pdf:
            // As such sheets have them: the writers under the title, then the other header lines, most of them by name, and the facts, in one row as
            // SongSelect prints them or a line each, and the credits at the foot.
            let isRow = form.number.isMultiple(of: 2)
            var facts = [("key", "Key"), ("tempo", "Tempo"), ("time", "Time")].compactMap { name, printed in
                form.value(name).map { printed + (isRow ? " - " : ": ") + $0 }
            }
            if isRow { facts = [facts.joined(separator: " | ")] }
            let named = form.headers.filter { ["subtitle", "composer", "lyricist", "original_key"].contains($0.name) }
                .map { header in
                    header.name == "subtitle" && Self.subtitleStyle(of: form) != .named
                        ? header.value : "\(header.name.replacingOccurrences(of: "_", with: " ").capitalized): \(header.value)"
                }
            let foot = [form.value("ccli").map { "CCLI Song # \($0)" }, form.value("copyright")].compactMap(\.self)
            return ([form.title] + [form.value("artist")].compactMap(\.self) + named + facts + form.chartAboveWords + [""] + foot).joined(separator: "\n")
        }
    }

    func data(of form: SongForm) -> Data {
        let text = text(of: form)
        switch self {
        case .chordPro, .sheet: return Data(text.utf8)
        case .word: return Self.word(text)
        case .rtf: return Self.rtf(text)
        case .pdf: return Self.pdf(text)
        }
    }

    // MARK: The formats

    /// A paragraph a line, in a zip that packs nothing.
    private static func word(_ text: String) -> Data {
        func escaped(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        let paragraphs = text.components(separatedBy: "\n").map { "<w:p><w:r><w:t xml:space=\"preserve\">\(escaped($0))</w:t></w:r></w:p>" }.joined()
        let xml = Data(
            ("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
                + "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:body>\(paragraphs)</w:body></w:document>").utf8)
        func le(_ value: Int, _ width: Int) -> Data { Data((0..<width).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }
        let name = Data("word/document.xml".utf8)
        let sizes = le(0, 4) + le(xml.count, 4) + le(xml.count, 4) + le(name.count, 2) + le(0, 2)
        let local = le(0x0403_4B50, 4) + le(20, 2) + le(0, 2) + le(0, 2) + le(0, 4) + sizes + name + xml
        let entry = le(0x0201_4B50, 4) + le(20, 2) + le(20, 2) + le(0, 2) + le(0, 2) + le(0, 4) + sizes + le(0, 2 + 2 + 2 + 4) + le(0, 4) + name
        return local + entry + le(0x0605_4B50, 4) + le(0, 4) + le(1, 2) + le(1, 2) + le(entry.count, 4) + le(local.count, 4) + le(0, 2)
    }

    private static func rtf(_ text: String) -> Data {
        let body = text.unicodeScalars.map { scalar in
            scalar == "\n" ? "\\par\n" : scalar.isASCII ? String(scalar) : "\\u\(scalar.value)?"
        }.joined()
        return Data("{\\rtf1\\ansi\\ansicpg1252\\deff0{\\fonttbl{\\f0\\fmodern Courier New;}}\\f0\\fs24 \(body)}".utf8)
    }

    /// Up to 44 lines a page in a monospaced font, each line drawn from its left edge.
    private static func pdf(_ text: String) -> Data {
        let data = NSMutableData()
        var paper = CGRect(x: 0, y: 0, width: 842, height: 792)
        let pdf = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &paper, nil)!
        let lines = text.components(separatedBy: "\n")
        let font = NSFont(name: "Menlo", size: 12)!
        for first in stride(from: 0, to: lines.count, by: 44) {
            pdf.beginPDFPage(nil)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: false)
            for (row, line) in lines[first..<min(first + 44, lines.count)].enumerated() {
                (line as NSString).draw(at: CGPoint(x: 40, y: 740 - row * 16), withAttributes: [.font: font])
            }
            NSGraphicsContext.current = nil
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return data as Data
    }
}
