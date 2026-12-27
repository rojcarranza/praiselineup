// the privacy policy the app shows having the sections of `docs/PRIVACY-POLICY.md`, in its order and with its words, and naming
// Plus only when a release sells it, naming what each saved server answer holds about a person, and saying how to ask for a copy,
// where the server is and what sets cookies (`PrivacyPolicyTests`)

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

    /// Intent (#1477, the public privacy page says these and the app's policy did not): a person can ask for a copy or a correction of
    /// their data, the server runs in the Netherlands with the database in Frankfurt, and we set no cookies, while a web page the app
    /// reads for its chords may set its own. #1519 (Spotify's Developer Terms, V.12, ask for the person's options for managing cookies):
    /// the policy says how to remove them.
    func testThePolicySaysHowToAskForACopyAndWhereTheServerIs() throws {
        try XCTSkipUnless(Locale.preferredLanguages.first?.hasPrefix("en") ?? false, "the words below are English")
        let said = Dictionary(uniqueKeysWithValues: PrivacyPolicyScreen.sections.map { ($0.title, $0.body) })
        let contact = try XCTUnwrap(said["Contact"])
        XCTAssertTrue(contact.contains("to ask for a copy of it or a correction"), contact)
        let kept = try XCTUnwrap(said["Where it is kept"])
        XCTAssertTrue(kept.contains("server runs in the Netherlands"), kept)
        XCTAssertTrue(kept.contains("database in Frankfurt"), kept)
        let cookies = try XCTUnwrap(said["Cookies"])
        XCTAssertTrue(cookies.contains("We set no cookies"), cookies)
        XCTAssertTrue(cookies.contains("the site may set its own cookies, which stay in the app"), cookies)
        XCTAssertTrue(cookies.contains("Deleting the app from your device removes them."), cookies)
    }

    /// The policy's words for what the server keeps about a person, each with the saved server answers (`Contract/*.json`) that hold it.
    /// Words with no answer are for what the app sends and never reads back, and for the backups.
    private static let wordsForAnswers: [(words: String, answers: Set<String>)] = [
        ("your display name", ["auth-apple", "auth-google", "auth-test", "me", "me-update"]),
        ("a profile photo", ["me-photo-put"]),
        (
            "your team memberships and roles",
            ["invite-accept", "invite-create", "invites", "members", "people", "person-create", "person-link", "person-update", "sunday-roles", "teams"]
        ),
        (
            "the songs, setlists, dates, posts and notes you or your team add",
            [
                "changes", "note-create", "note-update", "notes", "post-create", "posts", "song-conflict", "song-create", "song-get", "song-revisions",
                "song-update", "songs", "sunday-create", "sunday-get", "sunday-key", "sunday-lineup", "sunday-publish", "sunday-tempo", "sunday-update",
                "sundays",
            ]
        ),
        ("Your own songs", ["plus-songs"]),
        ("the icon and color you see for each group", ["church-create", "church-get", "church-rename", "churches", "library-look-put"]),
        ("your song settings", ["prefs-get", "prefs-put", "starter-prefs-put"]),
        ("whether the Songbook", ["me", "me-update"]),
        ("your away dates", ["church-away", "me-away", "me-away-put"]),
        ("you can't make a date", ["sunday-unavailable"]),
        ("a song Ready", ["sunday-ready"]),
        ("your church's events", ["changes-events", "event-create", "event-update", "events"]),
        ("a calendar link", ["calendar-link", "calendar-link-get"]),
        ("If you block someone", ["blocks"]),
        ("If you report a post", []),
        ("your device's notification address", []),
        ("the kinds of notification you mute", []),
        ("crash and slow-down reports", []),
        ("each backup is deleted after 30 days", []),
    ]

    /// Answers that hold nothing about a person, and the purchase, which the policy names once a release sells Plus (the test above).
    private static let nothingToName: Set<String> = [
        "admin-catalog-songs", "catalog-songs", "error-forbidden", "error-not-found", "invite-preview", "plus-none", "plus-purchase", "starter-songs",
        "sunday-live",
    ]

    /// Intent (#1456, "A test fails when the app reads a new kind of answer from the server and the policy does not name what it
    /// holds"): the policy left out what later features began to keep, and no test noticed.
    func testThePolicyNamesWhatEachServerAnswerHolds() throws {
        try XCTSkipUnless(Locale.preferredLanguages.first?.hasPrefix("en") ?? false, "the words below are English")
        let listed = Self.wordsForAnswers.reduce(into: Self.nothingToName) { $0.formUnion($1.answers) }
        XCTAssertEqual(
            Set(ContractAnswersTests.files.keys), listed, "give a new answer the policy's words for what it holds, or list it as holding nothing")
        let kept = try XCTUnwrap(PrivacyPolicyScreen.sections.first { $0.title == "What we keep when you sign in" })
        for (words, answers) in Self.wordsForAnswers {
            XCTAssertTrue(kept.body.contains(words), "\"\(kept.title)\" does not say \"\(words)\" \(answers.sorted())")
        }
    }
}
