// `OpenWorkTableTests` (every page that holds work a person has not saved or sent, against every change that can come from elsewhere while it
// is open: another group opens, the open group or the only group is lost, the sign-in ends, and the page's own song, date or event is
// removed; and that no page is missing from the table)

import Domain
import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (the owner's ruling of December 2026 on the week's lost edits: "every page that holds unsaved or unsent work, against every such
/// change. A page missing from the table fails the check"): the edits were lost page by page, each on a change nobody had tried on that
/// page. Every page here is opened in the app's own root view, given work, and met with each change.
///
/// A cell says what becomes of the work. None may expect `.goes`: work stays until its person saves or discards it (the owner's ruling of
/// December 2026 on unsaved work). `.goes` is only how a failing cell says that the work was lost.
///
/// The person's own moves to another tab or group are `AppPlaceOrdersTests`, what a page on a draft shows and asks is
/// `DraftPageTests`, and what a locked form does with its Save is `GroupFormTests`.
@MainActor
final class OpenWorkTableTests: XCTestCase {
    enum Outcome {
        /// The app asks before the work goes.
        case asks
        /// The work stays on screen, and the page says why it cannot be saved now.
        case locks
        /// The work stays on screen.
        case stays
        /// The page closes and the app keeps the work, so the page shows it when the person opens it again.
        case kept
        /// The work is lost, and nothing asks.
        case goes
    }

    struct Row {
        /// The view types the row is for.
        let pages: [String]
        var with = ""
        var launch = SongLaunch()
        var firstRun: FirstRunStep?
        /// A tapped push opens the person's other group.
        let otherGroupOpens: Outcome
        /// The person is taken out of the open group and has another.
        let groupIsLost: Outcome
        /// The person is taken out of the only group they have left.
        let lastGroupIsLost: Outcome
        /// The server ends the sign-in.
        let signInEnds: Outcome
        /// What the page is about, which someone else removes, and what becomes of the work then.
        let subjectIsRemoved: [Subject: Outcome]
        /// The page offers something else once somebody is signed in, or is not, and it is about no group yet.
        var followsSignIn = false
        /// Opens the page and does some work on it.
        let open: @MainActor (WholeApp) async throws -> Void
        /// Whether that work is on screen.
        var work: @MainActor (WholeApp) -> Bool = { $0.shows(OpenWorkTableTests.typed) }

        var name: String { pages[0] + (with.isEmpty ? "" : ", \(with)") }
    }

    enum Subject: CaseIterable { case song, date, event }

    func testAnotherGroupOpens() async throws {
        try await check(\.otherGroupOpens) { $0.push.opened = .reports(team: WholeApp.bandTeam) }
    }

    func testTheOpenGroupIsLost() async throws {
        try await check(\.groupIsLost) { app in app.store.reconcileGroups(app.store.groups.map(\.church).filter { $0.id != WholeApp.church }) }
    }

    func testTheLastGroupIsLost() async throws {
        try await check(\.lastGroupIsLost) { $0.store.reconcileGroups([]) }
    }

    func testTheServerEndsTheSignIn() async throws {
        try await check(\.signInEnds) { $0.account.signOut() }
    }

    func testWhatThePageIsAboutIsRemoved() async throws {
        try SlowTests.pages.skipUnlessAsked()
        for row in Self.rows {
            for subject in Subject.allCases {
                guard let outcome = row.subjectIsRemoved[subject] else { continue }
                await check(row, outcome, removed: ", its \(subject) removed") { app in
                    app.store.mutate {
                        switch subject {
                        case .song: $0.customSongs.removeAll { $0.id == WholeApp.song }
                        case .date: $0.services?.removeAll { $0.id == WholeApp.date }
                        case .event: $0.sync?.events.removeAll { $0.id == WholeApp.event }
                        }
                    }
                }
            }
        }
    }

    private func check(_ outcome: KeyPath<Row, Outcome>, _ change: @MainActor (WholeApp) -> Void) async throws {
        try SlowTests.pages.skipUnlessAsked()
        for row in Self.rows { await check(row, row[keyPath: outcome], change) }
    }

    /// One cell. A page that never opens fails its own cell and no other.
    private func check(_ row: Row, _ expected: Outcome, removed: String = "", _ change: @MainActor (WholeApp) -> Void) async {
        do {
            let app = try WholeApp(launch: row.launch, firstRun: row.firstRun)
            // A name of its own: the test church is called as the sample church is, so a page that fell back to that one would go unseen.
            app.store.mutate {
                $0.account?.church?.name = "Riverside Church"
                $0.account?.teamName = "Riverside band"
            }
            do {
                try await row.open(app)
                try await app.wait("the work on \(row.name)") { row.work(app) }
                // Not while a panel or the keyboard is still on its way, or the cell would tell of that moment and not of the page.
                try await app.rest()
                let before = app.panelLabels
                change(app)
                try? await app.wait("\(expected)") { Self.outcome(of: row, in: app) == expected }
                try await app.rest()
                XCTAssertEqual(Self.outcome(of: row, in: app), expected, "\(row.name)\(removed). On screen: \(app.labels)")
                // Intent: "Once signed out, the Remove someone and Hand over forms do not say 'Nobody else is in the church yet', since the member
                // list is only gone with the sign-in." The list goes with a lost group too. Every row opens its page in a group with others in it.
                XCTAssertFalse(app.shows("Nobody else is in"), "\(row.name)\(removed). On screen: \(app.labels)")
                // Intent: "Once signed out, the Hand over form does not title itself with the sample church New Life Church, and when another
                // group opens it does not show that other group's title and people." No other sheet does either: all it says anew is why it
                // cannot be saved.
                if let before, let after = app.panelLabels, !row.followsSignIn {
                    let new = after.filter { line in !before.contains(line) && !Self.reasons.contains(where: line.contains) }
                    XCTAssertEqual(new, [], "\(row.name)\(removed) says this of another group, or of none")
                }
            } catch { XCTFail("\(row.name): \(error)") }
            try await app.close()
        } catch { XCTFail("\(row.name): \(error)") }
    }

    private static let reasons = ["can't be saved", "Open its group to", "leader can change the order", "idle rounds"]

    private static func outcome(of row: Row, in app: WholeApp) -> Outcome {
        if case .left = app.gate.saveQuestion.state { return .asks }
        if app.gate.isAsking { return .asks }
        guard row.work(app) else { return app.drafts.held.isEmpty ? .goes : .kept }
        return ["can't be saved", "Open its group"].contains(where: app.shows) ? .locks : .stays
    }

    /// Intent: a new page needs a row. A page is a view named as one (Sheet, Screen, Step, Page, Form) or one with a field, a date picker or
    /// a guard for unsaved work of its own.
    func testEveryPageHasARowOrAReasonItHoldsNothing() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("PraiseLineup")
        let pages = try Self.pages(in: app)
        XCTAssertTrue(pages.isSuperset(of: ["NewPostSheet", "SongEditHost", "AddRoleRow"]), "the scan no longer finds the app's pages")
        let rows = Set(Self.rows.flatMap(\.pages))
        let without = Set(Self.holdsNothing.flatMap(\.pages))
        XCTAssertEqual(pages.subtracting(rows).subtracting(without), [], "give each a row in the table, or a reason in holdsNothing")
        XCTAssertEqual(rows.union(without).subtracting(pages), [], "no longer a page of the app: take it out")
        XCTAssertEqual(rows.intersection(without), [], "in the table and said to hold nothing")
    }

    private static func pages(in app: URL) throws -> Set<String> {
        // The component gallery and the pages Simless draws are never in a person's app.
        let skipped = ["/DesignSystem/", "/Simless/", "/GalleryScreen.swift"]
        let view = try Regex<(Substring, Substring)>(#"(?m)^\s*(?:private |fileprivate )?struct (\w+)(?:<[^>{]*>)?\s*:[^{]*\bView(?:Modifier)?\b"#)
        let named = try Regex(#"(?:Sheet|Screen|Step|Page|Form)$"#)
        let input = try Regex(
            #"TextField\(|TextEditor\(|UITextView\(|DatePicker\(|ColorPicker\(|GroupForm\(|InviteCodeField\(|photosPicker\(|showsDraft\(|keepsDraft\(|@Drafted"#
        )
        var pages: Set<String> = []
        for case let file as URL in try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
        where file.pathExtension == "swift" && !skipped.contains(where: file.path.contains) {
            let source = try String(contentsOf: file, encoding: .utf8)
            let views = source.matches(of: view)
            for (index, found) in views.enumerated() {
                let name = String(found.output.1)
                let end = index + 1 < views.count ? views[index + 1].range.lowerBound : source.endIndex
                if name.contains(named) || source[found.range.upperBound..<end].contains(input) { pages.insert(name) }
            }
        }
        return pages
    }
}

// MARK: The table

extension OpenWorkTableTests {
    static let typed = "Zebra"
    private static let day = Calendar.current.date(byAdding: .day, value: 40, to: .now) ?? .now
    private static let read = ImportReview(
        songs: [ImportSong(song: Song(id: "read", title: typed, artist: "", key: "D", time: "4/4", bpm: 70, chordPro: "[D]La"), files: ["a.pdf"])], fileCount: 1
    )

    static let rows: [Row] =
        groupsTab + settingsTab + dates + library + songPage + owner + firstRun

    // MARK: Groups tab

    private static let groupsTab = [
        Row(
            pages: ["NewPostSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                team(app)
                try await app.open(panel: "NewPostSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["RequestSongSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                team(app)
                try await app.open(panel: "RequestSongSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["PartsListSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                try await members(app, open: "PartsListSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["AddPersonSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                try await members(app, open: "AddPersonSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["EditPersonSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                try await members(app, open: "EditPersonSheet")
                try await app.type(typed)
            }),
    ]

    private static func members(_ app: WholeApp, open panel: String) async throws {
        team(app)
        try await app.press("Members")
        try await app.open(panel: panel)
    }
    private static func team(_ app: WholeApp) {
        app.nav.send(.tab(.team))
        app.nav.send(.groupPage(true))
    }

    // MARK: Settings

    private static let settingsTab = [
        Row(
            pages: ["RenameGroupSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                settings(app)
                try await app.open(panel: "RenameGroupSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["HandOverSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                settings(app)
                try await app.open(panel: "HandOverSheet")
                try await app.press("Anna Visser")
            }, work: { app in app.shows("Hand over to Anna Visser") }),
        Row(
            pages: ["RemoveMemberSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                settings(app)
                try await app.open(panel: "RemoveMemberSheet")
                try await app.press("Anna Visser")
            }, work: { app in app.shows("Remove Anna Visser") }),
        Row(
            pages: ["LibraryNameSheet"], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                settings(app)
                try await app.open(panel: "LibraryNameSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["ProfileNameForm"], otherGroupOpens: .kept, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .kept, subjectIsRemoved: [:],
            open: { app in
                settings(app, .profile)
                try await app.type(typed)
            }),
        Row(
            pages: ["FramePhotoSheet"], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                settings(app, .profile)
                try await app.open(panel: "FramePhotoSheet")
            }, work: { app in app.shows("Your photo, framed in a circle") }),
    ]

    private static func settings(_ app: WholeApp, _ page: SettingsRoute? = nil) {
        app.nav.send(.tab(.settings))
        if let page { app.nav.send(.stack([.settings(.root), .settings(page)], on: .phone)) }
    }

    // MARK: Dates

    private static let dates = [
        Row(
            pages: ["DateFormSheet"], with: "a new date", otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks,
            subjectIsRemoved: [:],
            open: { app in
                app.nav.send(.opened(.schedule))
                try await app.open(panel: "DateFormSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["DateFormSheet"], with: "a date it changes", otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks,
            subjectIsRemoved: [.date: .locks],
            open: { app in
                app.nav.send(.opened(.date(WholeApp.date)))
                try await app.open(panel: "DateFormSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["GroupEventFormSheet"], with: "a new event", otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks,
            subjectIsRemoved: [:],
            open: { app in
                app.nav.send(.opened(.schedule))
                try await app.open(panel: "GroupEventFormSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["GroupEventFormSheet"], with: "an event it changes", otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks,
            signInEnds: .locks,
            subjectIsRemoved: [.event: .locks],
            open: { app in
                app.nav.send(.opened(.event(WholeApp.event)))
                try await app.open(panel: "GroupEventFormSheet")
                try await app.type(typed)
            }),
        Row(
            pages: ["AssignSheet", "AddRoleRow"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks,
            subjectIsRemoved: [:],
            open: { app in
                app.nav.send(.opened(.schedule))
                try await app.open(panel: "AssignSheet")
                try await app.press("Drums, ")
                try await app.press("Add a role")
                try await app.type(typed)
            }),
        Row(
            pages: ["AwayDatesSheet"], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                app.nav.send(.opened(.schedule))
                try await app.open(panel: "AwayDatesSheet")
                try await app.pick(day: day)
            }, work: { app in app.datePickers.contains { Calendar.current.isDate($0.date, inSameDayAs: day) } }),
        Row(
            pages: ["LineupSongSheet"], otherGroupOpens: .locks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks,
            subjectIsRemoved: [.song: .locks, .date: .locks],
            open: { app in
                app.nav.send(.opened(.lineupEditor(FormGroup(app.store))))
                try await app.open(panel: "LineupSongSheet")
                try await app.type(typed)
            }),
    ]

    // MARK: Library

    private static let library = [
        Row(
            pages: ["SongEditorScreen", "SongTagEditor"], with: "a song it changes", otherGroupOpens: .asks, groupIsLost: .stays, lastGroupIsLost: .stays,
            signInEnds: .asks, subjectIsRemoved: [.song: .stays],
            open: { app in
                library(app, .songEditor(WholeApp.song))
                try await app.type(typed, in: "John Newton")
            }),
        Row(
            pages: ["SongEditorScreen"], with: "a song it left with no title", otherGroupOpens: .asks, groupIsLost: .stays, lastGroupIsLost: .stays,
            signInEnds: .kept, subjectIsRemoved: [.song: .stays],
            open: { app in
                library(app, .songEditor(WholeApp.song))
                try await app.type(typed, in: "John Newton")
                try await app.clear("Amazing Grace")
            }),
        Row(
            pages: ["SongEditorScreen"], with: "a new song", otherGroupOpens: .asks, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .kept,
            subjectIsRemoved: [:],
            open: { app in
                library(app, .newSong(.group(WholeApp.church)))
                try await app.type(typed, in: "John Newton")
            }),
        Row(
            pages: ["CombineScreen"], otherGroupOpens: .asks, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .kept,
            subjectIsRemoved: [.song: .locks],
            open: { app in
                library(app, .combine(.group(WholeApp.church)))
                try await app.type(typed)
            }),
        Row(
            pages: ["ImportReviewScreen"], otherGroupOpens: .asks, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .kept, subjectIsRemoved: [:],
            open: { app in
                library(app, .importReview(read, .group(WholeApp.church)))
            }),
        Row(
            pages: ["LookSheet"], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                library(app)
                try await app.open(panel: "LookSheet")
                try await app.press("Heart")
            }, work: { app in app.isPicked("Heart") }),
        Row(
            pages: ["LookSheet"], with: "a group's", otherGroupOpens: .stays, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .locks,
            subjectIsRemoved: [:],
            open: { app in
                app.nav.send(.tab(.team))
                app.nav.send(.groupPage(false))
                try await app.open(panel: "LookSheet")
                try await app.press("Heart")
            }, work: { app in app.isPicked("Heart") }),
        Row(
            pages: ["SongbookPickerSheet"], with: "for a group", otherGroupOpens: .stays, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .kept,
            subjectIsRemoved: [:],
            open: { app in
                app.store.addTarget = .group(WholeApp.church)
                library(app)
                try await app.open(panel: "AddSongSheet")
                try await app.arrive { try await app.press("Pick from the Songbook") }
                try await app.press("Abide with Me, ")
            }, work: { app in app.shows("Abide with Me, Henry F. Lyte, key E♭, Picked") }),
        Row(
            pages: ["SongbookPickerSheet"], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                library(app)
                try await app.open(panel: "SongbookPickerSheet")
                try await app.press("Abide with Me, ")
            }, work: { app in app.shows("Abide with Me, Henry F. Lyte, key E♭, Picked") }),
    ]

    private static func library(_ app: WholeApp, _ page: LibraryRoute? = nil) {
        app.nav.send(.tab(.library))
        if let page { app.nav.send(.libraryOpened(page, onTop: true)) }
    }

    // MARK: A song's page

    /// The song page offers all its sheets as one panel per kind, in the order `SongPageSheets` lists them for the Mac smoke check.
    private static let listenPanel = 3
    private static let songPage = [
        Row(
            pages: ["SongEditHost"], launch: SongLaunch(songID: WholeApp.song, edit: "all"), otherGroupOpens: .asks, groupIsLost: .stays,
            lastGroupIsLost: .stays, signInEnds: .asks, subjectIsRemoved: [.song: .stays],
            open: { app in
                library(app, .song(WholeApp.song))
                try await app.act("Edit chord")
                try await app.press("Remove chord")
            }, work: { app in app.shows("Edit as text") && !app.shows("No changes") }),
        Row(
            pages: ["ChordPickerSheet"], launch: SongLaunch(songID: WholeApp.song, edit: "all"), otherGroupOpens: .stays, groupIsLost: .stays,
            lastGroupIsLost: .stays, signInEnds: .kept, subjectIsRemoved: [.song: .stays],
            open: { app in
                library(app, .song(WholeApp.song))
                try await app.arrive { try await app.act("Add a chord") }
                try await app.type(typed)
            }),
        Row(
            pages: ["WordEditSheet"], launch: SongLaunch(songID: WholeApp.song, edit: "all"), otherGroupOpens: .stays, groupIsLost: .stays,
            lastGroupIsLost: .stays, signInEnds: .kept, subjectIsRemoved: [.song: .stays],
            open: { app in
                library(app, .song(WholeApp.song))
                try await app.arrive { try await app.act("Add a chord") }
                try await app.press("Edit the word")
                try await app.type(typed, in: "Word")
            }),
        Row(
            pages: ["LineNoteSheet"], otherGroupOpens: .stays, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .kept,
            subjectIsRemoved: [.song: .locks],
            open: { app in
                library(app, .song(WholeApp.song))
                try await app.arrive { try await app.act("Add a note to this line") }
                try await app.type(typed)
            }),
        Row(
            pages: ["SongOrderSheet"], launch: SongLaunch(songID: WholeApp.song, sheet: "order"), otherGroupOpens: .locks, groupIsLost: .locks,
            lastGroupIsLost: .locks, signInEnds: .kept, subjectIsRemoved: [.song: .locks],
            open: { app in
                library(app, .song(WholeApp.song))
                try await app.act("Move down")
            }, work: { app in app.labels.lastIndex(of: "Chorus") ?? 0 < app.labels.lastIndex(of: "Verse 1") ?? 0 }),
        Row(
            pages: ["ListenSheet"], otherGroupOpens: .stays, groupIsLost: .locks, lastGroupIsLost: .locks, signInEnds: .kept, subjectIsRemoved: [.song: .locks],
            open: { app in
                library(app, .song(WholeApp.song))
                try await app.open(panel: "ListenSheet", listenPanel)
                try await app.type(typed, in: "open.spotify.com/track/…")
            }),
    ]

    // MARK: Owner admin

    private static let owner = [
        ownerRow("AnnouncementSheet") { try await $0.open(panel: "AnnouncementSheet") },
        ownerRow("ConfigSheet") { try await $0.open(panel: "ConfigSheet") },
        ownerRow("NewSwitchSheet") { try await $0.open(panel: "NewSwitchSheet") },
        ownerRow("BlockSheet") { try await $0.open(panel: "BlockSheet") },
        ownerRow("NewCatalogSongSheet") { try await $0.open(panel: "NewCatalogSongSheet") },
        ownerRow("SwitchSheet") { app in try await app.arrive { try await app.press("backing-band") } },
    ]

    /// Every sheet of the owner's page fares the same.
    private static func ownerRow(_ page: String, open: @escaping @MainActor (WholeApp) async throws -> Void) -> Row {
        Row(
            pages: [page], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .locks, subjectIsRemoved: [:],
            open: { app in
                SyncStub.routes["GET admin/flags"] = { _ in (200, #"[{"key":"backing-band","enabled":false,"churches":[]}]"#) }
                SyncStub.routes["GET admin/catalog/songs"] = { _ in (200, "[]") }
                settings(app, .ownerAdmin)
                try await open(app)
                try await app.type(typed)
            })
    }

    // MARK: First run

    private static let firstRun = [
        Row(
            pages: ["CreateGroupStep"], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .stays, subjectIsRemoved: [:],
            followsSignIn: true,
            open: { app in
                team(app)
                try await app.open(panel: "StartGroupSheet")
                try await app.press("With my church team")
                try await app.type(typed, in: "New Life Church")
            }),
        Row(
            pages: ["StartBandStep"], otherGroupOpens: .stays, groupIsLost: .stays, lastGroupIsLost: .stays, signInEnds: .stays, subjectIsRemoved: [:],
            followsSignIn: true,
            open: { app in
                team(app)
                try await app.open(panel: "StartGroupSheet")
                try await app.press("With my band")
                try await app.type(typed, in: "The Wanderers")
            }),
        Row(
            pages: ["JoinStep", "InviteCodeField"], firstRun: .join, otherGroupOpens: .kept, groupIsLost: .kept, lastGroupIsLost: .stays, signInEnds: .stays,
            subjectIsRemoved: [:],
            open: { app in
                try await app.type("RVS")
            }, work: { app in app.shows("RVS") }),
        Row(
            pages: ["AddYourNameSheet"], firstRun: .join, otherGroupOpens: .kept, groupIsLost: .kept, lastGroupIsLost: .stays, signInEnds: .stays,
            subjectIsRemoved: [:],
            open: { app in
                try await app.wait("the page") { app.shows("Invite code") }
                try await app.rest()
                try await app.arrive { app.account.showNameQuestion() }
                try await app.type(typed)
            }),
    ]

    /// The pages the scan finds that have no row, and why.
    static let holdsNothing: [(why: String, pages: [String])] = [
        (
            "a page to read, choose from or go on from",
            [
                "StackSongPage", "ToolsPage", "LibraryPage", "PlaceholderScreen", "StepPage", "GroupForm", "WelcomeScreen", "ChooseStep", "ReadingGroupsStep",
                "MadeStep", "InviteStep", "EarlierDatesScreen", "GroupsScreen", "LineupScreen", "LibraryScreen", "LibraryLooksScreen", "ContactPrivacyScreen",
                "PrivacyPolicyScreen", "DatePageScreen", "GroupEventScreen", "NextDateScreen", "ScheduleScreen", "PracticeScreen", "JustMeGroupsScreen",
                "ProfileScreen", "SettingsScreen", "SongScreen", "StageFocusSetupScreen", "TeamScreen", "ToolsScreen", "OwnerAdminScreen",
                "GroupWhereThingsSheet", "WhereThingsSheet", "PlusSheet", "NewReleasesSheet", "SetlistPlaylistSheet", "ChordSheet", "StageRunPage",
            ]
        ),
        (
            "one press does what it offers",
            [
                "InstrumentStep", "StartGroupSheet", "SignInSheet", "LeaveGroupSheet", "CatalogSongSheet", "AddSongSheet", "CombineSongSheet",
                "AddToLineupSheet", "ChordMenuSheet", "VersionsSheet",
            ]
        ),
        (
            "keeps each change as it is made",
            [
                "LineupEditorScreen", "NotificationsScreen", "KeySheet", "CapoSheet", "DisplaySheet", "LadderSheet", "SongLadderSheet", "MetronomeSoundSheet",
                "TunerPickerSheet",
            ]
        ),
        ("shows the app's draft for the page inside it, which has its own row", ["DraftPage", "LocalForm"]),
        ("the page it stands on holds its work: the import review, and the photo's frame", ["PictureCheckScreen", "ProfilePhotoSection"]),
        ("the key it found is found again from the same recording", ["KeyDetectionSheet"]),
        ("only for a person playing alone, who has no group and no sign-in to lose", ["SetlistEditorSheet"]),
    ]
}
