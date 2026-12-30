import Domain
import Foundation
import UserNotifications

@testable import PraiseLineup

/// Puts something in every place the app keeps anything. What is Anna's own says so ("Anna's own"), and what is a group's carries the group's
/// mark or id, so each place shows afterwards whose things it still holds. `Places` fails when a place stayed empty.
@MainActor
enum Fill {
    static let own = "mine-1"
    static let starter = SampleGroup.bundled[0].id
    static let copy = "church-unreadable-20261030T105554Z.json"

    /// `signedIn`: Anna began in Just me and then signed in, so she has songs of her own and two groups. Otherwise she never signed in.
    /// `onStage`: stage mode runs, so the Lock Screen shows it.
    static func every(_ phone: Phone, signedIn: Bool, onStage: Bool) async {
        let app = phone.app!
        app.store.startJustMe()
        app.store.add(Song(id: own, title: "Anna's own song", artist: "Anna", key: "C", time: "4/4", bpm: 70, chordPro: "[C]La", own: true), to: .mine)
        if signedIn {
            await app.account.signInForTest(id: "anna", name: "Anna")
            await app.engine.syncNow()
            app.store.addAway(AwayRange(startsOn: "2036-12-01", endsOn: "2036-12-02"))
            await app.engine.syncNow()
            for group in GroupsServer.groups {
                await app.account.open(group: UUID(uuidString: group.id)!)
                await app.account.photos.downloaded()
            }
            await app.account.open(group: UUID(uuidString: GroupsServer.groups[0].id)!)
            await app.account.photos.downloaded()
        }
        for choice in Choices.names { await Choices.make(choice, in: app, settings: phone.settings, panel: phone.panel) }
        let groups = signedIn ? GroupsServer.groups : []
        state(app.store, groups)
        listen(phone, groups)
        files(phone, groups)
        if signedIn {
            phone.signIn.token = "anna-1"
            // The server has the look she picked, so no later round changes how it is kept.
            await app.account.sendLibraryLooks()
        }
        if onStage { app.surfaces.startStage() }
        await app.rest()
    }

    private static func state(_ store: Store, _ groups: [GroupsServer.Group]) {
        let songs = [(own, "Anna's own")] + groups.map { ($0.song, "in-\($0.name)") }
        store.mutate { s in
            s.deletedOwnSongs["mine-1-old"] = Date(timeIntervalSince1970: 1_700_000_000)
            s.setlist = PersonalSetlist(name: "Anna's own set", songIDs: [own])
            s.revisions = [:]
            for (id, words) in songs {
                s.prefs[id] = SongPrefs()
                s.prefs[id]?.capo = 3
                s.revisions?[id] = [SongRevision(date: Date(timeIntervalSince1970: 1_700_000_000), song: song(id, words), number: 1)]
                s.ink[id] = [InkLayer(key: "C", capo: 0, lyricsOnly: false)]
                s.lineNotes[id] = [LineNote(section: 0, line: 0, text: "Softly \(words)")]
            }
            s.prefs[starter] = SongPrefs()
            s.prefs[starter]?.capo = 2
            for group in groups { s.groupGuide[group.id] = GettingStartedState(hidden: true) }
            if let me = s.account?.user.id {
                s.memberName = "Anna's own name"
                s.starterPrefsUnsent = UnsentStarterPrefs(userID: me)
            }
        }
        for group in groups {
            let filled: Void? = store.inGroup(UUID(uuidString: group.id)!) { store in
                store.mutate { s in
                    s.teamBpm[group.song] = 90
                    // Not the date's own song: with every song ready no practice reminder is planned.
                    s.readyEvent(.marked(date: group.date, song: starter))
                    s.sharedInk[group.song] = [InkLayer(key: "D", capo: 0, lyricsOnly: false)]
                    s.sharedLineNotes[group.song] = [LineNote(section: 0, line: 0, text: "All in-\(group.name)")]
                }
            }
            precondition(filled != nil, "the phone does not hold \(group.name)")
        }
    }

    private static func song(_ id: String, _ words: String) -> Song {
        Song(id: id, title: "Earlier \(words)", artist: "Anna", key: "C", time: "4/4", bpm: 70, chordPro: "[C]La", own: id == own)
    }

    /// What Listen and the lists of the last things opened keep.
    private static func listen(_ phone: Phone, _ groups: [GroupsServer.Group]) {
        let settings = phone.settings
        let picks = RememberedRecordings(defaults: phone.settings)
        let app = phone.app!
        let timings = ChordTimingStore(file: phone.caches.appendingPathComponent("ChordTimings.json"))
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var practised = 0
        for (id, words) in [(starter, "Anna's own"), (own, "Anna's own")] + groups.map({ ($0.song, "in-\($0.name)") }) {
            let spotify = SpotifyTrack(uri: "spotify:track:1", title: words, artist: "Anna")
            let apple = AppleMusicTrack(id: "1", title: words, artist: "Anna", duration: 200)
            picks.set(URL(string: "https://open.spotify.com/track/1"), for: id)
            picks.setTrack(spotify, for: id)
            picks.setAppleTrack(apple, for: id)
            picks.setSingAlongTrack(spotify, for: id)
            picks.setAppleSingAlongTrack(apple, for: id)
            picks.setMode(.singAlong, for: id)
            let found = RecordingFinder.Found(title: words, artist: "Anna", duration: 200, id: "search:1")
            RecordingFinder.Store(defaults: settings).keep(.init(found: found, asked: now), "search|\(words)|anna")
            RecordingTempo.Store(defaults: settings).keep(.init(tempo: 80, asked: now), for: LRCLib.Recording(title: words, artist: "Anna", duration: 200))
            timings.keep(.init(key: .init(songID: id, chart: "1", recording: "1"), outcome: .notTimed(.noTimedLyrics), at: now))
            app.recent.opened(id)
            practised += 1
            app.practice.send(.played(song: id, seconds: 60 * practised, day: PracticeDay(now)))
        }
        for group in groups { RememberedPlaylists(defaults: settings).set("p-\(group.name)", for: group.date) }
        ShareHandOff.remember(groups.first.map { .group(UUID(uuidString: $0.id)!) } ?? .mine, in: phone.panel)
    }

    private static func files(_ phone: Phone, _ groups: [GroupsServer.Group]) {
        let words = (["Anna's own song"] + groups.map { "Holy in-\($0.name)" }).joined(separator: ", ")
        try! Data("[\(words)".utf8).write(to: phone.store.appendingPathComponent(copy))
        try! ShareHandOff.write(SharedSongFile(song: song("shared-1", "Anna's own shared"), target: .mine, savedAt: Date()), in: phone.shared)
        phone.spotify.tokens = SpotifyTokens(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, signedInAt: Date(), displayName: "Anna's own")
        phone.app.push.settings.keepPushToken("this phone")
        for page in Phone.pages.filter({ page in groups.contains { page.url!.path.contains($0.id) } || page.url!.path.contains(own) }) {
            let response = HTTPURLResponse(url: page.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            phone.web.storeCachedResponse(CachedURLResponse(response: response, data: Data("{}".utf8)), for: page)
        }
        phone.paste(words)
        // As on a phone that updates from a build that let them stay, before this build's first launch there ended.
        phone.pageCookies = "chords.example read \(words)"
        phone.settings.removeObject(forKey: "earlierPagesForgotten")
    }
}
