// the app's own announcements, maintenance messages and feature switches (`AppStatusTests`: the banner, the account
// that is the owner by checking the server's `/admin/config` route, the switches' enable calls, and the last switch
// values kept on the phone through an offline relaunch until a sign-out; a switch reads off in an app older than its
// minimum version, for a group set apart too; empty and whitespace-only config values are trimmed and sent as nil to
// clear them; a save after a failed config read sends nothing, the owner's page reads the minimum the server applies
// again after a save, a failed counts read says so, and an older status that comes last is dropped)

import XCTest

@testable import PraiseLineup

/// Intent (PLS-288, PRD 6.1 H): everyone sees the owner's announcement as a banner, and only the owner's account gets the admin screen.
/// The server is replaced by canned answers in the shapes `AdminRoutes.swift` of the backend encodes (GET /app-status and /admin/...);
/// the server's own tests own who may call the admin routes, so these tests check what the app does with each answer.
@MainActor
final class AppStatusTests: XCTestCase {
    private var dir: URL!
    private var defaults: UserDefaults!
    private var suite: String!
    private let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let groupID = "E982D215-C45E-4CA3-89E8-7E19F253B3B7"
    private let announcementID = "0F6D5C0A-6A59-4D0C-9E0D-1D6F2C9B7A11"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-status-\(UUID().uuidString)", isDirectory: true)
        suite = "pl-status-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        StubServer.reset()
    }
    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
        defaults.removePersistentDomain(forName: suite)
    }

    private func signedIn(owner: Bool, status: String? = nil) async -> (AccountModel, AppStatusModel) {
        let user = #"{"ageConfirmed16":true,"displayName":"Roj","id":"\#(userID)"}"#
        StubServer.routes = [
            "POST auth/test": (200, #"{"user":\#(user),"token":"tok"}"#),
            "GET churches": (200, "[]"),
            "GET app-status": (200, status ?? self.status()),
            "GET admin/config": owner ? (200, #"{"minAppVersion":"1.2"}"#) : (404, ""),
        ]
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: Store(directory: dir), storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!,
            session: URLSession(configuration: config))
        await account.signInForTest(id: "roj", name: "Roj")
        return (account, AppStatusModel(account: account, defaults: defaults, now: { Self.clock }))
    }

    private static let clock = ISO8601DateFormatter().date(from: "2026-11-12T12:00:00Z")!

    private func status(ends: String = "2026-11-20T12:00:00Z", maintenance: String? = nil) -> String {
        let message = maintenance.map { #""\#($0)""# } ?? "null"
        return
            #"{"announcements":[{"id":"\#(announcementID)","title":"Update 1.2","body":"Charts load faster.","startsAt":"2026-11-10T08:00:00Z","endsAt":"\#(ends)"}],"maintenanceMessage":\#(message),"minimumAppVersion":"1.1","flags":[{"key":"backing-band","enabled":true},{"key":"new-feed","enabled":false}],"groupFlags":[{"key":"new-feed","churchID":"\#(groupID)","enabled":true}]}"#
    }

    // MARK: Banner

    func testSignedInPersonSeesTheRunningAnnouncementUntilTheyCloseIt() async {
        let (_, model) = await signedIn(owner: false)
        await model.refresh()
        XCTAssertEqual(model.visibleAnnouncements.map(\.title), ["Update 1.2"])
        model.dismiss(model.visibleAnnouncements[0])
        XCTAssertTrue(model.visibleAnnouncements.isEmpty)
        let (_, again) = await signedIn(owner: false)
        await again.refresh()
        XCTAssertTrue(again.visibleAnnouncements.isEmpty, "a closed announcement stays closed on the next launch")
    }

    /// Intent (#1575): of two reads on their way at once, the phone keeps what the newer one says. Signing in and coming back to the app each read.
    func testAnOlderStatusThatComesLastIsDropped() async {
        let (_, model) = await signedIn(owner: false, status: status(maintenance: "Saving is off until 6 PM."))
        let older = StubServer.routes["GET app-status"]
        StubServer.hold("GET app-status")
        let first = Task { await model.refresh() }
        await StubServer.waitUntilHeld("GET app-status")
        StubServer.stopHolding("GET app-status")
        StubServer.routes["GET app-status"] = (200, status())
        await model.refresh()
        StubServer.routes["GET app-status"] = older
        StubServer.release("GET app-status")
        await first.value
        XCTAssertNil(model.maintenanceMessage)
    }

    func testAnAnnouncementThatHasEndedIsNotShown() async {
        let (_, model) = await signedIn(owner: false, status: status(ends: "2026-11-11T12:00:00Z"))
        await model.refresh()
        XCTAssertTrue(model.visibleAnnouncements.isEmpty)
    }

    func testMaintenanceMessageComesFromTheServer() async {
        let (_, model) = await signedIn(owner: false, status: status(maintenance: "Back at 10:00"))
        await model.refresh()
        XCTAssertEqual(model.maintenanceMessage, "Back at 10:00")
    }

    func testOfflineKeepsTheLastAnswerAndAServerWithoutTheRouteClearsIt() async {
        let (_, model) = await signedIn(owner: false)
        await model.refresh()
        StubServer.routes["GET app-status"] = (500, #"{"reason":"down"}"#)
        await model.refresh()
        XCTAssertEqual(model.visibleAnnouncements.count, 1, "a failed read keeps what the person already saw")
        StubServer.routes["GET app-status"] = nil
        await model.refresh()
        XCTAssertTrue(model.visibleAnnouncements.isEmpty, "a 404 means this server has no status")
    }

    func testSignedOutReadsNothing() async {
        let (account, model) = await signedIn(owner: true)
        await model.refresh()
        account.signOut()
        StubServer.log = []
        await model.refresh()
        XCTAssertTrue(model.visibleAnnouncements.isEmpty)
        XCTAssertFalse(model.isOwner)
        XCTAssertTrue(StubServer.log.isEmpty, "no request without a session")
    }

    // MARK: Who is the owner

    func testOnlyTheAccountTheServerAcceptsIsTheOwner() async {
        let (_, other) = await signedIn(owner: false)
        await other.refresh()
        XCTAssertFalse(other.isOwner, "the server answers 404 to everyone but the owner")
        let (_, owner) = await signedIn(owner: true)
        await owner.refresh()
        XCTAssertTrue(owner.isOwner)
        StubServer.routes["GET admin/config"] = (404, "")
        await owner.refresh()
        XCTAssertFalse(owner.isOwner, "removing the owner secret on the server takes the row away")
    }

    func testOwnerStaysKnownOfflineAndNotForAnotherAccount() async {
        let (_, owner) = await signedIn(owner: true)
        await owner.refresh()
        StubServer.routes["GET admin/config"] = (500, "")
        await owner.refresh()
        XCTAssertTrue(owner.isOwner, "a failed read is not a no")
        XCTAssertEqual(defaults.string(forKey: "plAppOwnerAccount"), userID)
        // Another account on the same phone is not the owner, whatever was kept.
        defaults.set(UUID().uuidString, forKey: "plAppOwnerAccount")
        let (_, stranger) = await signedIn(owner: false)
        XCTAssertFalse(stranger.isOwner)
    }

    // MARK: Switches

    func testAGroupsOwnSettingBeatsTheGlobalSwitch() async {
        let (_, model) = await signedIn(owner: false)
        await model.refresh()
        let group = UUID(uuidString: groupID)!
        XCTAssertTrue(model.isEnabled("backing-band"))
        XCTAssertFalse(model.isEnabled("new-feed"))
        XCTAssertTrue(model.isEnabled("new-feed", in: group), "the owner turned it on for this group first")
        XCTAssertFalse(model.isEnabled("new-feed", in: UUID()))
        XCTAssertFalse(model.isEnabled("never-made"))
        XCTAssertTrue(model.isEnabled("never-made", fallback: true))
    }

    func testLastKnownSwitchesSurviveARelaunchOfflineAndGoOnSignOut() async {
        let (account, model) = await signedIn(owner: false)
        let group = UUID(uuidString: groupID)!
        XCTAssertFalse(model.isEnabled("backing-band"), "off before anything was read")
        await model.refresh()
        // A new launch with no network reads the values kept on the phone.
        StubServer.routes["GET app-status"] = (500, #"{"reason":"down"}"#)
        let relaunched = AppStatusModel(account: account, defaults: defaults, now: { Self.clock })
        XCTAssertTrue(relaunched.isEnabled("backing-band"))
        XCTAssertTrue(relaunched.isEnabled("new-feed", in: group))
        await relaunched.refresh()
        XCTAssertTrue(relaunched.isEnabled("backing-band"), "a failed read keeps the kept values")
        // The owner turns a switch off: the next read replaces the kept value.
        StubServer.routes["GET app-status"] = (
            200, status().replacingOccurrences(of: #"{"key":"backing-band","enabled":true}"#, with: #"{"key":"backing-band","enabled":false}"#)
        )
        await relaunched.refresh()
        XCTAssertFalse(AppStatusModel(account: account, defaults: defaults, now: { Self.clock }).isEnabled("backing-band"))
        // Signing out forgets them.
        account.signOut()
        await relaunched.refresh()
        XCTAssertFalse(AppStatusModel(account: account, defaults: defaults, now: { Self.clock }).isEnabled("new-feed", in: group))
    }

    /// `new-feed` is on for one group only and `backing-band` for everyone, both with the minimum version 1.4.
    private var statusWithMinimums: String {
        status()
            .replacingOccurrences(of: #""key":"backing-band","enabled":true"#, with: #""key":"backing-band","enabled":true,"minAppVersion":"1.4""#)
            .replacingOccurrences(of: #""key":"new-feed","enabled":false"#, with: #""key":"new-feed","enabled":false,"minAppVersion":"1.4""#)
    }

    /// Intent (issue #1272): "An app older than a switch's minimum version, set in Owner admin, reads that switch as off."
    func testAnAppOlderThanASwitchsMinimumReadsItAsOff() async {
        let (account, _) = await signedIn(owner: false, status: statusWithMinimums)
        let group = UUID(uuidString: groupID)!
        let older = AppStatusModel(account: account, defaults: defaults, now: { Self.clock }, appVersion: "1.3.9")
        await older.refresh()
        XCTAssertFalse(older.isEnabled("backing-band"), "on for everyone, from 1.4")
        XCTAssertFalse(older.isEnabled("backing-band", fallback: true), "a fallback is for a switch the owner never made")
        XCTAssertFalse(older.isEnabled("new-feed", in: group), "the minimum holds for a group the owner turned it on for too")
        for version in ["1.4.0", "1.10"] {
            let model = AppStatusModel(account: account, defaults: defaults, now: { Self.clock }, appVersion: version)
            await model.refresh()
            XCTAssertTrue(model.isEnabled("backing-band"), version)
            XCTAssertTrue(model.isEnabled("new-feed", in: group), version)
            XCTAssertFalse(model.isEnabled("new-feed"), "\(version): reaching the minimum turns nothing on")
        }
    }

    func testAnUpdateToTheMinimumTurnsAKeptSwitchOnOffline() async {
        let (account, _) = await signedIn(owner: false, status: statusWithMinimums)
        await AppStatusModel(account: account, defaults: defaults, now: { Self.clock }, appVersion: "1.3.9").refresh()
        StubServer.routes["GET app-status"] = (500, #"{"reason":"down"}"#)
        XCTAssertFalse(AppStatusModel(account: account, defaults: defaults, now: { Self.clock }, appVersion: "1.3.9").isEnabled("backing-band"))
        XCTAssertTrue(AppStatusModel(account: account, defaults: defaults, now: { Self.clock }, appVersion: "1.4.0").isEnabled("backing-band"))
    }

    /// Intent (PLS-610): a read that answers after the person signed out keeps nothing, whichever of its two reads was waiting.
    private func assertReadAnsweringAfterSignOutKeepsNothing(held: String) async {
        let (account, model) = await signedIn(owner: true)
        let group = UUID(uuidString: groupID)!
        StubServer.hold(held)
        let read = Task { await model.refresh() }
        await StubServer.waitUntilHeld(held)
        account.signOut()
        StubServer.release(held)
        await read.value
        XCTAssertTrue(model.visibleAnnouncements.isEmpty, "\(held): no banner for a signed-out person")
        XCTAssertNil(model.maintenanceMessage)
        XCTAssertFalse(model.isEnabled("backing-band"))
        XCTAssertFalse(model.isEnabled("new-feed", in: group))
        XCTAssertFalse(model.isOwner)
        XCTAssertNil(defaults.data(forKey: "plLastKnownSwitches"), "\(held): nothing kept on the phone")
        XCTAssertNil(defaults.string(forKey: "plAppOwnerAccount"))
    }

    func testStatusAnsweringAfterSignOutKeepsNothing() async { await assertReadAnsweringAfterSignOutKeepsNothing(held: "GET app-status") }
    func testOwnerCheckAnsweringAfterSignOutKeepsNothing() async { await assertReadAnsweringAfterSignOutKeepsNothing(held: "GET admin/config") }

    // MARK: Owner admin

    private func admin() async -> OwnerAdminModel {
        let (account, _) = await signedIn(owner: true)
        StubServer.routes["GET admin/announcements"] = (
            200, #"[{"id":"\#(announcementID)","title":"Update 1.2","body":"Charts load faster.","startsAt":"2026-11-10T08:00:00Z"}]"#
        )
        StubServer.routes["GET admin/config"] = (200, #"{"minAppVersion":"1.2","maintenanceMessage":"Back at 10:00"}"#)
        StubServer.routes["GET admin/flags"] = (200, #"[{"key":"new-feed","enabled":false,"churches":[{"churchID":"\#(groupID)","enabled":true}]}]"#)
        StubServer.routes["GET admin/stats"] = (200, #"{"churches":12,"blockedChurches":1,"users":80,"activeChurchesThisWeek":9,"publishedLineups":40}"#)
        return OwnerAdminModel(api: account.api)
    }

    func testTheScreenReadsEverythingTheOwnerManages() async {
        let model = await admin()
        await model.load()
        XCTAssertEqual(model.announcements.first?.title, "Update 1.2")
        XCTAssertNil(model.announcements.first?.endsAt, "an announcement without an end runs until removed")
        XCTAssertEqual(model.config, AdminConfigDTO(minAppVersion: "1.2", maintenanceMessage: "Back at 10:00"))
        XCTAssertEqual(model.switches.first?.churches.count, 1)
        XCTAssertEqual(model.stats?.activeChurchesThisWeek, 9)
        XCTAssertNil(model.failure)
    }

    func testPostingAnAnnouncementSendsTitleTextAndTheEndOfItsRun() async throws {
        let model = await admin()
        StubServer.routes["POST admin/announcements"] = (200, #"{"id":"\#(announcementID)","title":"T","body":"B","startsAt":"2026-11-12T12:00:00Z"}"#)
        let posted = await model.post(title: "Update 1.3", text: "New metronome.", days: 7)
        XCTAssertTrue(posted)
        let sent = try JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["POST admin/announcements"])) as? [String: Any]
        XCTAssertEqual(sent?["title"] as? String, "Update 1.3")
        XCTAssertEqual(sent?["body"] as? String, "New metronome.")
        XCTAssertNotNil(sent?["startsAt"])
        XCTAssertNotNil(sent?["endsAt"])
        XCTAssertTrue(StubServer.log.contains("GET admin/announcements"), "the list is read again after a change")
        _ = await model.post(title: "Forever", text: "No end", days: nil)
        let forever = try JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["POST admin/announcements"])) as? [String: Any]
        XCTAssertNil(forever?["endsAt"])
    }

    func testTheServersReasonIsShownWhenItRefusesAChange() async {
        let model = await admin()
        await model.load()
        StubServer.routes["PUT admin/config"] = (400, #"{"error":true,"reason":"minAppVersion looks like 1.4 or 1.4.2"}"#)
        let saved = await model.saveConfig(minAppVersion: "soon", maintenanceMessage: "")
        XCTAssertFalse(saved)
        XCTAssertEqual(model.failure, "minAppVersion looks like 1.4 or 1.4.2")
    }

    func testSwitchesAndBlockingUseTheRoutesOfTheirOwn() async {
        let model = await admin()
        let flag = #"{"key":"new-feed","enabled":true,"churches":[]}"#
        StubServer.routes["PUT admin/flags/new-feed"] = (200, flag)
        StubServer.routes["PUT admin/flags/new-feed/churches/\(groupID)"] = (200, flag)
        StubServer.routes["DELETE admin/flags/new-feed/churches/\(groupID)"] = (204, "")
        StubServer.routes["PUT admin/churches/\(groupID)/block"] = (200, #"{"churchID":"\#(groupID)","blocked":true}"#)
        let group = UUID(uuidString: groupID)!
        let results = [
            await model.setSwitch("new-feed", enabled: true, minAppVersion: "1.3"),
            await model.setSwitch("new-feed", in: group, enabled: true),
            await model.clearSwitch("new-feed", in: group),
            await model.setBlocked(group, blocked: true),
        ]
        XCTAssertEqual(results, [true, true, true, true])
        XCTAssertEqual(
            try? JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["PUT admin/churches/\(groupID)/block"])) as? [String: Bool], ["blocked": true])
    }

    // Intent (PLS-310): only the owner fills the licensed catalog, and ends a song's licence or takes it out from Owner admin.
    private let catalogSongID = "6B9E2F10-1C2D-4E3F-8A4B-5C6D7E8F9A01"
    private var catalogSong: String {
        #"{"id":"\#(catalogSongID)","starter":false,"title":"Probe Anthem","artist":"Probe Writers","writers":"A. Writer","copyright":"© 2024 Probe Music","publisher":"","ccliSongNumber":"1234567","chordpro":"{title: Probe Anthem}\n[G]Holy","key":"G","tempo":72,"timeSignature":"4\/4","stageNote":"","feel":"","countIn":true,"archived":false,"version":1,"licensor":"PraiseCharts","licenceReference":"INV-2026-01","licensedFrom":"2026-11-01T00:00:00Z"}"#
    }

    func testAServerWithoutTheCatalogLeavesTheSectionAwayWithoutAFailure() async {
        let model = await admin()
        await model.load()
        XCTAssertNil(model.catalog)
        XCTAssertNil(model.failure)
    }

    func testEndingALicenceSendsTheSongBackWithItsEndAndARefusedRemovalSaysWhy() async throws {
        let model = await admin()
        StubServer.routes["GET admin/catalog/songs"] = (200, "[\(catalogSong)]")
        await model.load()
        let song = try XCTUnwrap(model.catalog?.first)
        XCTAssertEqual(song.licenceReference, "INV-2026-01")
        let path = "admin/catalog/songs/\(catalogSongID)"
        StubServer.routes["PUT \(path)"] = (200, catalogSong)
        let end = Date(timeIntervalSince1970: 1_800_000_000)
        let ended = await model.endLicence(of: song, at: end)
        XCTAssertTrue(ended)
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["PUT \(path)"])) as? [String: Any])
        XCTAssertEqual(sent["licensedUntil"] as? String, ISO8601DateFormatter().string(from: end), "the licence ends now")
        XCTAssertEqual(sent["licensor"] as? String, "PraiseCharts", "and the rest of the song goes back as the server holds it")
        XCTAssertEqual(sent["chordpro"] as? String, song.chordpro)
        XCTAssertEqual(sent["copyright"] as? String, song.copyright)
        StubServer.routes["DELETE \(path)"] = (409, #"{"error":true,"reason":"A setlist uses this song. End its licence instead."}"#)
        let removed = await model.removeCatalogSong(song)
        XCTAssertFalse(removed)
        XCTAssertEqual(model.failure, "A setlist uses this song. End its licence instead.")
    }

    func testSwitchKeysFollowTheServersRule() {
        XCTAssertTrue(OwnerAdminModel.isValidSwitchKey("backing-band.v2_x"))
        XCTAssertFalse(OwnerAdminModel.isValidSwitchKey(""))
        XCTAssertFalse(OwnerAdminModel.isValidSwitchKey("Backing"))
        XCTAssertFalse(OwnerAdminModel.isValidSwitchKey("has space"))
        XCTAssertFalse(OwnerAdminModel.isValidSwitchKey(String(repeating: "a", count: 65)))
    }

    func testEmptyStringsAreMappedToNilBeforeSending() async throws {
        let model = await admin()
        await model.load()
        StubServer.routes["PUT admin/config"] = (200, #"{"minAppVersion":null,"maintenanceMessage":null}"#)

        let saved = await model.saveConfig(minAppVersion: "", maintenanceMessage: "")
        XCTAssertTrue(saved, "empty strings should be accepted and sent as nil")
    }

    func testWhitespaceOnlyStringsAreMappedToNilBeforeSending() async throws {
        let model = await admin()
        await model.load()
        StubServer.routes["PUT admin/config"] = (200, #"{"minAppVersion":null,"maintenanceMessage":null}"#)

        let saved = await model.saveConfig(minAppVersion: "   ", maintenanceMessage: "   ")
        XCTAssertTrue(saved, "whitespace-only strings should be trimmed and sent as nil")
    }

    func testValidStringsWithLeadingTrailingWhitespaceAreTrimmed() async throws {
        let model = await admin()
        await model.load()
        StubServer.routes["PUT admin/config"] = (200, #"{"minAppVersion":"1.4","maintenanceMessage":"Scheduled"}"#)

        let saved = await model.saveConfig(minAppVersion: "  1.4  ", maintenanceMessage: "Scheduled  ")
        XCTAssertTrue(saved, "valid strings with whitespace should be trimmed and sent")
    }

    // MARK: Owner admin: a failed read must not turn into a save (PLS-529, shell-fixes)

    func testSavingAMaintenanceMessageAfterAFailedConfigReadDoesNotClearTheMinimumVersion() async {
        let model = await admin()
        StubServer.routes["GET admin/config"] = (500, #"{"error":true,"reason":"Try again"}"#)
        StubServer.routes["PUT admin/config"] = (200, #"{"minAppVersion":null,"maintenanceMessage":"Back at 10:00"}"#)
        await model.load()
        XCTAssertEqual(model.configState, .failed)
        let saved = await model.saveConfig(minAppVersion: "", maintenanceMessage: "Back at 10:00")
        XCTAssertFalse(saved, "the page does not know what the server holds, so a save would overwrite it with empty fields")
        XCTAssertNil(StubServer.bodies["PUT admin/config"], "nothing was sent")
        // Once the read works, the same save goes through.
        StubServer.routes["GET admin/config"] = (200, #"{"minAppVersion":"1.2"}"#)
        await model.load()
        XCTAssertEqual(model.configState, .read)
        let again = await model.saveConfig(minAppVersion: "1.2", maintenanceMessage: "Back at 10:00")
        XCTAssertTrue(again)
    }

    func testThePageReadsTheMinimumTheServerAppliesAgainAfterASave() async {
        let model = await admin()
        await model.load()
        XCTAssertEqual(model.serverMinimum, "1.1", "app-status names the minimum the server applies")
        StubServer.routes["PUT admin/config"] = (200, #"{"minAppVersion":"1.4","maintenanceMessage":null}"#)
        StubServer.routes["GET app-status"] = (200, #"{"announcements":[],"maintenanceMessage":null,"minimumAppVersion":"1.4","flags":[],"groupFlags":[]}"#)
        let saved = await model.saveConfig(minAppVersion: "1.4", maintenanceMessage: "")
        XCTAssertTrue(saved)
        XCTAssertEqual(model.serverMinimum, "1.4", "a save reads the applied minimum again, not the one from before")
    }

    func testAFailedCountsReadSaysSoInsteadOfStillReading() async {
        let model = await admin()
        XCTAssertEqual(model.statsState, .reading)
        StubServer.routes["GET admin/stats"] = (500, #"{"error":true,"reason":"Try again"}"#)
        await model.load()
        XCTAssertEqual(model.statsState, .failed)
        XCTAssertNil(model.stats)
        StubServer.routes["GET admin/stats"] = (200, #"{"churches":1,"blockedChurches":0,"users":1,"activeChurchesThisWeek":1,"publishedLineups":0}"#)
        await model.load()
        XCTAssertEqual(model.statsState, .read)
    }
}
