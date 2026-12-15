// Moved from ios/README.md, where this suite was described (README line 99):
//
// every Dutch string naming only the arguments its English source hands over, read from the tables the app and its
// widget ship (`TranslationArgumentsTests`)

import Foundation
import Testing
@testable import PraiseLineup

/// Intent (issue #306, found while photographing the App Store screens): in Dutch, the lineup editor's footer for a person in no group
/// read "... zodra je een kerk aanmaakt of je aansluit bij een (null).". Its English source, "Published on this %@. Your %@ is told
/// once you create or join a %@.", hands three words to the sentence, and the Dutch named a fourth, which prints "(null)". A
/// translation that names an argument its English source does not hand over fails here.
///
/// It reads the tables the app and its widget ship, each language's strings and plural tables, as the phone looks a sentence up,
/// and counts the arguments each translation names against its English source: the English value, or the key where the
/// English has none.
struct TranslationArgumentsTests {
    @Test func everyDutchStringNamesOnlyTheArgumentsItsEnglishSourceHandsOver() throws {
        var checked: [String: Int] = [:]
        for bundle in Self.shippedBundles {
            let source = bundle.developmentLocalization ?? "en"
            let name = bundle.bundleURL.deletingPathExtension().lastPathComponent
            for language in bundle.localizations where language != source && language != "Base" {
                let folder = try #require(bundle.url(forResource: language, withExtension: "lproj"))
                let english = try #require(bundle.url(forResource: source, withExtension: "lproj"))
                for table in try Self.tables(in: folder) {
                    let translated = Self.formats(in: folder.appendingPathComponent(table))
                    let original = Self.formats(in: english.appendingPathComponent(table))
                    for (key, texts) in translated {
                        let handed = (original[key] ?? [key]).map { Self.arguments(in: $0) }.max() ?? 0
                        for text in texts where Self.arguments(in: text) > handed {
                            Issue.record("""
                                \(name) \(language).lproj/\(table): "\(text)" names \(Self.arguments(in: text)) arguments, \
                                and its English source "\(key)" hands over \(handed)
                                """)
                        }
                        checked["\(name) \(language)", default: 0] += 1
                    }
                }
            }
        }
        // The app's and the widget's Dutch tables were read, so a lookup that found nothing cannot pass.
        #expect(checked["PraiseLineup nl", default: 0] > 100, "read \(checked)")
        #expect(checked["PraiseLineupWidget nl", default: 0] > 0, "read \(checked)")
    }

    /// The app and the extensions it carries, the widget among them.
    private static var shippedBundles: [Bundle] {
        let plugIns = (try? FileManager.default.contentsOfDirectory(at: Bundle.main.builtInPlugInsURL ?? Bundle.main.bundleURL,
                                                                     includingPropertiesForKeys: nil)) ?? []
        return [Bundle.main] + plugIns.filter { $0.pathExtension == "appex" }.compactMap(Bundle.init(url:))
    }

    /// The strings and plural tables in one language's folder.
    private static func tables(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".strings") || $0.hasSuffix(".stringsdict") }.sorted()
    }

    /// Each key's text in a table, or every form a plural entry can format to; empty when the table is missing.
    private static func formats(in table: URL) -> [String: [String]] {
        guard let entries = NSDictionary(contentsOf: table) as? [String: Any] else { return [:] }
        return entries.compactMapValues { entry in
            if let text = entry as? String { return [text] }
            return (entry as? [String: Any]).map(pluralForms)
        }
    }

    /// A plural entry's format with each of its variables in turn replaced by each of its forms, the other variables by their
    /// "other" form.
    private static func pluralForms(_ entry: [String: Any]) -> [String] {
        guard let format = entry["NSStringLocalizedFormatKey"] as? String else { return [] }
        let variables = variable.matches(in: format, range: NSRange(format.startIndex..., in: format))
            .map { String(format[Range($0.range(at: 1), in: format)!]) }
        func forms(of name: String) -> [String: String] {
            ((entry[name] as? [String: Any]) ?? [:]).filter { !$0.key.hasPrefix("NSString") }.compactMapValues { $0 as? String }
        }
        func filled(_ chosen: String, with form: String) -> String {
            variables.reduce(format) { text, name in
                text.replacingOccurrences(of: "%#@\(name)@", with: name == chosen ? form : forms(of: name)["other"] ?? "")
            }
        }
        let filledForms = variables.flatMap { name in forms(of: name).values.map { filled(name, with: $0) } }
        return filledForms.isEmpty ? [format] : filledForms
    }

    private static let variable = try! NSRegularExpression(pattern: "%#@(\\w+)@")
    /// A printf format specifier, with its argument's position when it names one (`%3$@`); `%%` is a percent sign.
    private static let specifier = try! NSRegularExpression(
        pattern: "%(?:(\\d+)\\$)?[-+ 0#']*(?:\\d+|\\*)?(?:\\.(?:\\d+|\\*))?(?:hh|h|ll|l|q|L|z|t|j)?([@dDiuUxXoOfFeEgGcCsSpaA%])")

    /// The highest argument a format names: each specifier names the next argument, or the position it gives.
    private static func arguments(in format: String) -> Int {
        var next = 0, highest = 0
        for match in specifier.matches(in: format, range: NSRange(format.startIndex..., in: format)) {
            guard format[Range(match.range(at: 2), in: format)!] != "%" else { continue }
            if let position = Range(match.range(at: 1), in: format).flatMap({ Int(format[$0]) }) {
                highest = max(highest, position)
            } else {
                next += 1
                highest = max(highest, next)
            }
        }
        return highest
    }
}
