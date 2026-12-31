// what stays on the phone when a person leaves it, with the app's own objects as `AppDependencies` joins them, over two launches and the next
// person's sign-in, and what earlier builds let a shared web page keep (`LeavingThePhoneTests`); every other place, way out, full phone and restart is played by
// `proofs/cases/app/Sources/NothingLeftReplay`

import Foundation
import Testing
import WebKit

@testable import Domain
@testable import PraiseLineup

/// Intent (docs/PRD.md 6.6, rule 1: "A group's songs, dates and feed are shown to nobody outside the group"; the bugs: after Sign out with Keep my
/// songs, a store file set aside unread and the recordings picked for a group's songs stayed on the phone, for the next person too): nothing of a
/// group is left once its member signs out, and their own songs and picks are.
@MainActor
@Suite(.serialized)
final class LeavingThePhoneTests {
    private let defaults = DataRoot.defaults
    private let folder = Store.defaultDirectory!
    private var setAside: URL { folder.appendingPathComponent("church-unreadable-20261030T105554Z.json") }

    init() {
        // Where nothing listens, so the sign-out is told to no server.
        UserDefaults.standard.set(ServerConfig.deadServer.absoluteString, forKey: "plServer")
        Self.launch().store.wipe()
    }

    /// Each test calls it as it ends: Swift Testing may free a suite off the main actor, where a `deinit` cannot open the app.
    private func putBack() {
        Self.launch().store.wipe()
        KeychainSessionStorage().token = nil
        UserDefaults.standard.removeObject(forKey: "plServer")
    }

    private static func launch() -> AppDependencies { .make(LaunchState()) }

    private static let band = GroupDTO(
        id: UUID(uuidString: "5B0F5B0E-2C55-4A0B-9A39-0B6D8E9C1F11")!, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .churchAdmin,
        kind: .band)
    private static let bandSong = "22222222-2222-2222-2222-222222222222", ownSong = "mine-1"

    private static func song(_ id: String, _ title: String) -> Song {
        Song(id: id, title: title, artist: "", key: "E", time: "4/4", bpm: 120, chordPro: "[E]Rise", own: id == ownSong)
    }

    private func signIn(_ name: String, church: GroupDTO?, to app: AppDependencies) {
        KeychainSessionStorage().token = "session of \(name)"
        app.store.startSession(AccountSnapshot(user: UserDTO(id: UUID(), displayName: name, ageConfirmed16: true), church: church))
        if let church { app.store.mutate { $0.sync = SyncState(churchID: church.id) } }
    }

    /// The songs that still have a pick in Listen, whatever kind.
    private var pickedFor: Set<String> {
        let picks = RememberedRecordings(defaults: defaults)
        return Set([Self.ownSong, Self.bandSong].filter { picks.link(for: $0) != nil || picks.track(for: $0) != nil })
    }

    @Test func nothingOfTheBandIsLeftOnceRuthSignsOutKeepingHerSongs() async throws {
        defer { putBack() }
        let app = Self.launch()
        app.store.startJustMe()
        try #require(app.store.add(Self.song(Self.ownSong, "Ruth's own"), to: .mine))
        signIn("Ruth", church: Self.band, to: app)
        try #require(app.store.add(Self.song(Self.bandSong, "Rising Sun"), to: .group(Self.band.id)))
        let picks = RememberedRecordings(defaults: defaults)
        for id in [Self.ownSong, Self.bandSong] {
            picks.set(URL(string: "https://open.spotify.com/track/1"), for: id)
            picks.setTrack(SpotifyTrack(uri: "spotify:track:1", title: "Rising Sun", artist: ""), for: id)
        }
        let found = RecordingFinder.Found(title: "Rising Sun", artist: "", duration: 200, id: "1")
        RecordingFinder.Store(defaults: defaults).keep(.init(found: found, asked: Date()), "search|rising sun|")
        // Not the app's own words: a file no build can read, as a write cut short leaves it.
        try Data(#"{"groups":[{"title":"Rising Sun""#.utf8).write(to: setAside)

        await app.account.signOut(.keepSongs)

        func check(_ app: AppDependencies, _ moment: Comment) throws {
            #expect(app.store.groups.isEmpty, moment)
            #expect(app.store.state.ownSongs.map(\.title) == ["Ruth's own"], moment)
            #expect(pickedFor == [Self.ownSong], moment)
            #expect(RecordingFinder.Store(defaults: defaults).entry("search|rising sun|") == nil, moment)
            #expect(!FileManager.default.fileExists(atPath: setAside.path), moment)
            let saved = try String(decoding: Data(contentsOf: folder.appendingPathComponent("church.json")), as: UTF8.self)
            #expect(!saved.contains("Rising Sun") && !saved.contains("Wanderers"), moment)
        }
        try check(app, "right after")
        let next = Self.launch()
        try check(next, "opened again")
        signIn("Ben", church: nil, to: next)
        try check(next, "once Ben signed in")
    }

    /// Intent (docs/PRIVACY-POLICY.md, "Cookies": "the site may set its own cookies, which the app does not keep"; earlier builds kept them): the
    /// first launch of this build clears them from the store WebKit keeps for the app.
    @Test(.timeLimit(.minutes(1))) func theFirstLaunchClearsWhatEarlierBuildsKeptOfWebPages() async throws {
        defer { putBack() }
        let done = "earlierPagesForgotten"
        // The launch before this test's own. The time limit only cancels a test, so a wait that ignored it would hold up the whole run.
        while !defaults.bool(forKey: done), !Task.isCancelled { await Task.yield() }
        // The erase in `init` empties the same store in a task of its own: by the time this returns, that one has been asked too.
        await SharedPageWebView.clearKeptPages()
        let cookies = WKWebsiteDataStore.default().httpCookieStore
        let name = "visitor-\(UUID().uuidString)"
        let cookie = HTTPCookie(properties: [.domain: "chords.example", .path: "/", .name: name, .value: "7", .expires: Date.distantFuture])
        await cookies.setCookie(try #require(cookie))
        defaults.removeObject(forKey: done)

        _ = Self.launch()

        while !defaults.bool(forKey: done), !Task.isCancelled { await Task.yield() }
        let kept = await cookies.allCookies()
        #expect(!kept.contains { $0.name == name })
    }

    /// Intent (the bug: on a phone with no free space the server ended a sign-in, the emptied store could not be saved, and the next launch without a
    /// connection showed the groups again): a launch that finds nobody's sign-in shows no group, and keeps them for the same person's return.
    @Test func aLaunchWithTheSignInGoneShowsNoGroup() throws {
        defer { putBack() }
        let app = Self.launch()
        signIn("Ruth", church: Self.band, to: app)
        try #require(app.store.add(Self.song(Self.bandSong, "Rising Sun"), to: .group(Self.band.id)))
        KeychainSessionStorage().token = nil

        let next = Self.launch()

        #expect(next.store.groups.isEmpty)
        #expect(next.store.state.groups.keys.sorted() == [Self.band.id.uuidString], "they wait for Ruth")
    }
}
