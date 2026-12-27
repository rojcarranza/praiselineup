// the privacy policy the app shows having the sections of `docs/PRIVACY-POLICY.md`, in its order and with its words, and naming
// Plus only when a release sells it (`PrivacyPolicyTests`)

import XCTest

@testable import PraiseLineup

/// Intent (PLS-631, "The privacy policy page in the app says the same as docs/PRIVACY-POLICY.md"): the policy the app shows, which
/// reads offline, has the document's sections in the document's order with the document's words, so what a person reads in Settings >
/// Contact and privacy > Privacy policy is what the App Store listing publishes. The Dutch words are checked by `test_dutch_words.py`.
@MainActor
final class PrivacyPolicyTests: XCTestCase {
    /// Each `## ` heading of the document and the words under it, up to the next heading. The lines above the first heading are notes
    /// for whoever publishes the text, not part of the policy.
    private func documentSections() throws -> [(title: String, body: String)] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("docs/PRIVACY-POLICY.md")
        let document = try String(contentsOf: url, encoding: .utf8)
        return document.components(separatedBy: "\n## ").dropFirst().map { part in
            // A blank line ends a paragraph; the lines inside one are its sentences.
            let paragraphs = part.components(separatedBy: "\n\n")
                .map { $0.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") }
                .filter { !$0.isEmpty }
            return (paragraphs[0], paragraphs.dropFirst().joined(separator: "\n\n"))
        }
    }

    func testTheAppShowsTheDocumentsSectionsWithItsWords() throws {
        try XCTSkipUnless(Locale.preferredLanguages.first?.hasPrefix("en") ?? false, "the document is in English")
        let document = try documentSections()
        XCTAssertEqual(PrivacyPolicyScreen.sections.map(\.title), document.map(\.title))
        for (shown, written) in zip(PrivacyPolicyScreen.sections, document) where shown.title == written.title {
            XCTAssertEqual(shown.body, written.body, "the app's \"\(shown.title)\" section differs from docs/PRIVACY-POLICY.md")
        }
    }

    /// Intent (#1452, "The policy does not name Plus while no build sells it, and a test fails when the two disagree"). The same switch
    /// decides whether a person's own songs need Plus to reach the server (`PlusModel.syncSongs`), so the release that turns payment on
    /// fails here until the policy says what Plus changes.
    func testThePolicyNamesPlusOnlyWhenAReleaseSellsIt() {
        let namingPlus = PrivacyPolicyScreen.sections.filter { $0.body.contains("Plus") }.map(\.title)
        XCTAssertEqual(!namingPlus.isEmpty, Payments.releaseEnabled, "sections that name Plus: \(namingPlus)")
    }
}
