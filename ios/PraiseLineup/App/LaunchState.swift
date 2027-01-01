import ChordKit
import Domain
import Foundation
import PencilKit

/// Where the Library stack goes: a song chart, the Combine songs screen, the review of files being imported, the editor on a song, or a new
/// song, blank or on the text pasted in Add song. A page that makes songs carries where Add to stood when it was opened, so the Library's
/// plus button beside it on an iPad cannot change where Save puts them.
enum LibraryRoute: Hashable {
    case song(String)
    case combine(AddTarget)
    case importReview(ImportReview, AddTarget)
    case songEditor(String)
    case newSong(AddTarget, pasted: String? = nil)

    var isSong: Bool { if case .song = self { true } else { false } }
    var isImportReview: Bool { if case .importReview = self { true } else { false } }
}

/// Launch argument `-plState key=A,capo=2,lyricsOnly=1,notes=0,practice=60,playing=1,autoScroll=1,size=18,fit=0,columns=2,focus=1,sheet=chord:G,ready=1,part=drums,page=1,sharedInk=1,movedNote=1,mixedInk=1,loop=1,ladder=1`
/// sets up the routed song for screenshots and tests (`edit=me` or `edit=all` opens Edit chart in that scope), and `me=member,readySongs=holy+fount,offline=1,announce=0,unscheduled=1,stageSong=2`
/// sets up This Sunday and stage mode; `team=14` makes the sample band that many people; `band=1,rehearsalSetlist=1` gives the sample band's rehearsal a setlist of its own; `reported=sample-prayer` reports those posts (ids joined by +) as this person; `editor=sample` pastes PRD 7.5's Amazing Grace
/// into the song editor (`editor=pasted`, on route `song-editor`, fills the chart box with a chord sheet laid out above the words); `away=Ruth Jansen:2026-11-15` marks people away (`sampleAway`);
/// `appleLink=well` gives that song of this Sunday's lineup an Apple Music link, as a leader would paste it (ids joined by +).
/// `groups=2,large=400` adds a big church to the two groups (400 songs in the church, a third as many in the band, a year of dates): the speed tests' church.
/// `-plDataRoot <id>` starts from an empty store first, and keeps what the launch saves in a root of its own (`DataRoot`).
struct LaunchState {
    var values: [String: String] = [:]

    static let current: LaunchState = {
        guard let raw = UserDefaults.standard.string(forKey: "plState") else { return LaunchState() }
        var values: [String: String] = [:]
        for pair in raw.split(separator: ",") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 { values[String(kv[0])] = String(kv[1]) }
        }
        return LaunchState(values: values)
    }()

    /// `-plTestSignIn <id>` (with `-plTestName <name>`) signs in through the test server's sign-in instead of Apple's sheet.
    /// Debug builds only; the server refuses the sign-in in production anyway.
    static var testSignIn: (id: String, name: String?)? {
        #if DEBUG
            guard let id = UserDefaults.standard.string(forKey: "plTestSignIn") else { return nil }
            return (id, UserDefaults.standard.string(forKey: "plTestName"))
        #else
            return nil
        #endif
    }

    /// `-plOpenLink <url>` opens an invite link as if it had been tapped, for tests and pictures.
    static var openLink: URL? { UserDefaults.standard.string(forKey: "plOpenLink").flatMap(URL.init(string:)) }

    /// `-plOpenPush <payload JSON>` opens a push as if it had been tapped, for tests and pictures: the server's payload, such as
    /// `{"kind":"moved","teamID":"...","sundayID":"..."}`. With `-plState pushOn=tools` (a tab of the iPhone) it is tapped each time the app
    /// comes back from the background with that tab in front, as a tap on a notification brings it, not at launch. Debug builds only.
    static var openPush: [AnyHashable: Any]? { current["pushOn"] == nil ? pushPayload : nil }
    static func openPush(on tab: AppSection) -> [AnyHashable: Any]? { current["pushOn"] == tab.rawValue ? pushPayload : nil }

    private static var pushPayload: [AnyHashable: Any]? {
        #if DEBUG
            // Read from the arguments themselves: the defaults would read a value that starts with a brace as a property list.
            let arguments = CommandLine.arguments
            guard let flag = arguments.firstIndex(of: "-plOpenPush"), arguments.indices.contains(flag + 1) else { return nil }
            return (try? JSONSerialization.jsonObject(with: Data(arguments[flag + 1].utf8))) as? [AnyHashable: Any]
        #else
            return nil
        #endif
    }

    /// `-plStore ok|empty|offline` sells Plus from a fake store (no Apple ID, no server), for pictures and UI tests. Debug builds only.
    static var fakeStore: String? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "plStore")
        #else
            nil
        #endif
    }

    /// `-showStarterSongs 1` (or `0`) sets the Starter songs switch for a run, and the server's answer does not change it.
    /// Tests that read starter songs from a list launch with it on.
    static var forcedStarterSongs: Bool? {
        UserDefaults.standard.object(forKey: "showStarterSongs") == nil ? nil : UserDefaults.standard.bool(forKey: "showStarterSongs")
    }

    /// `-plSwitchesOn some-switch+other` turns those feature switches on for a run, whatever the server says. Debug builds only.
    static var switchedOn: Set<String> {
        #if DEBUG
            Set((UserDefaults.standard.string(forKey: "plSwitchesOn") ?? "").split(separator: "+").map(String.init))
        #else
            []
        #endif
    }

    /// `-plTimingReadout` shows what each song's timing came to, as an accessibility element, for the UI test of timing ahead. Debug builds only.
    static var timingReadout: Bool {
        #if DEBUG
            CommandLine.arguments.contains("-plTimingReadout")
        #else
            false
        #endif
    }

    /// `-plTimingStore /path/file.json` keeps this run's timings in that file, even with a data root, so a second launch with the same file meets what
    /// the first one kept. Debug builds only.
    static var timingStoreFile: URL? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "plTimingStore").map { URL(fileURLWithPath: $0) }
        #else
            nil
        #endif
    }

    /// `-plTimingServices offline|tempoFails` makes the timing's lookups fail for a run: both services (the phone has no network), or the tempo
    /// service alone. Debug builds only.
    static var timingServices: String? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "plTimingServices")
        #else
            nil
        #endif
    }

    /// A launch with a data root (`-plDataRoot`, the UI tests) is a new install on its first launch: it holds no session, no Spotify sign-in and
    /// no diagnostics, and its date is pinned. What it saves is in its root, so nothing needs forgetting.
    static var resetsStore: Bool { DataRoot.current != nil }

    /// `-plSilentAudio` renders the audio engine into memory instead of the speaker (ios/README.md, "Silent audio").
    static var silentAudio: Bool { CommandLine.arguments.contains("-plSilentAudio") }

    /// `-plPayments` turns Plus on for one run, for the purchase code's UI tests. Debug builds only.
    static var paymentsOn: Bool {
        #if DEBUG
            CommandLine.arguments.contains("-plPayments")
        #else
            false
        #endif
    }

    /// `-plImport /path/one.pdf|/path/folder` reads those song files at launch for the import review (`-plRoute import`);
    /// with `-plImportSave` they are saved straight away, for pictures and tests of imported charts.
    static var importURLs: [URL] {
        (UserDefaults.standard.string(forKey: "plImport") ?? "").split(separator: "|").map { URL(fileURLWithPath: String($0)) }
    }
    /// `-plImportLineup`, with `-plImportSave`, makes the saved songs this Sunday's whole lineup. Debug builds only.
    static var importsIntoLineup: Bool {
        #if DEBUG
            CommandLine.arguments.contains("-plImportLineup")
        #else
            false
        #endif
    }
    static var importSaves: Bool { CommandLine.arguments.contains("-plImportSave") }

    subscript(_ key: String) -> String? { values[key] }
    func flag(_ key: String) -> Bool? { values[key].map { $0 == "1" || $0 == "true" } }
    func int(_ key: String) -> Int? { values[key].flatMap(Int.init) }

    /// Sets who this person is and how This Sunday stands, for every route: `me=member` is Daniel Bakker (keys), any other
    /// value a member's name; `readySongs` lists song ids joined by +; `progress` lists song progress marks as id:mark joined by +, such as
    /// `holy:by-heart+fount:learning`; `offline=1` forces the offline banner; `announce=0`
    /// dismisses the leader's announcement; `unscheduled=1` takes this person off this Sunday.
    @MainActor func applyChurch(to store: Store, settings: DisplaySettings) {
        if let part = values["part"].flatMap({ PLPart(rawValue: $0.capitalized) }) { settings.myPart = part }
        if let size = int("smallest") { settings.smallestTextSize = size }
        if let me = values["me"] { store.setMe(me == "member" ? "Daniel Bakker" : me == "leader" ? "Anna Visser" : me) }
        if let ready = values["readySongs"] { for id in ready.split(separator: "+") { store.setReady(true, for: String(id)) } }
        if let marks = values["progress"] {
            for pair in marks.split(separator: "+") {
                let parts = pair.split(separator: ":", maxSplits: 1).map(String.init)
                if parts.count == 2, let mark = SongProgress(rawValue: parts[1]) { store.setProgress(mark, for: parts[0]) }
            }
        }
        if flag("offline") == true { Connectivity.shared.forcedOffline = true }
        if flag("announce") == false { store.dismissAnnouncement() }
        if flag("unscheduled") == true { store.unscheduleMeNextDate() }
        if let reported = values["reported"] { for id in reported.split(separator: "+") { store.report(String(id)) } }
        // `own=N` gives a Just me player N songs of their own (with `justMe=1`), for pictures and tests of the free count.
        if flag("justMe") == true { store.startJustMe() }
        if let own = int("own"), store.isJustMe, store.ownSongCount == 0 {
            for n in 1...max(own, 1) where own > 0 {
                store.add(
                    Song(
                        id: "own-\(n)", title: "My song \(n)", artist: "Me", key: "G", time: "4/4", bpm: 90,
                        chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la [G]la\n{end_of_verse}"))
            }
        }
        // `ownSetlist=1` puts those songs in the Just me player's setlist, for Today's practice with no date.
        if flag("ownSetlist") == true, let own = int("own"), store.isJustMe, store.setlist.songIDs.isEmpty {
            store.saveSetlist(PersonalSetlist(name: "Sunday", songIDs: (1...max(own, 1)).map { "own-\($0)" }))
        }
        // `artistSong=1` adds a song of the group's own by a named artist, so New releases has an artist to ask about.
        if flag("artistSong") == true {
            store.add(
                Song(
                    id: "artist-song", title: "Living Hope", artist: "Phil Wickham, Brian Johnson", key: "G", time: "4/4", bpm: 72,
                    chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la [G]la\n{end_of_verse}"))
        }
        if flag("plus") == true { store.grantPlus() }
        if let forced = Self.forcedStarterSongs { store.mutate { $0.showStarterSongs = forced } }
        if flag("band") == true {
            store.startSampleBand()
            #if DEBUG
                if flag("rehearsalSetlist") == true { store.seedRehearsalSetlist() }
            #endif
        }
        // The two groups and the large church are the seeds the speed stage's optimized build keeps (`PL_SPEED`); the rest are Debug only.
        #if DEBUG || PL_SPEED
            if seedsGroups {
                store.seedTwoGroups(repro: values["repro"])
                #if DEBUG
                    if flag("earlier") == true {
                        store.seedEarlierDates()
                        if flag("lastused") == true { store.seedLastUsed() }
                    }
                #endif
            }
            if seedsGroups, let n = int("large") { store.seedLargeChurch(songs: n) }
        #endif
        #if DEBUG
            if let events = values["events"] { store.seedGroupEvents(events) }
            if flag("notSent") == true { seedNotSent(in: store) }
        #endif
        // `offApp=<name>` adds a person who is not on the app to a synced group, so the list of them shows.
        if let name = values["offApp"] { store.mutate { $0.sync?.people = [PersonDTO(id: UUID(), displayName: name, userID: nil)] } }
        // `date=<id>` adds a date with that id a week from now, so `-plRoute date-<id>` has a page to open.
        if let id = values["date"] {
            let day = Calendar.current.date(byAdding: .day, value: 7, to: PLClock.now) ?? PLClock.now
            let dates = store.fullSchedule + [GroupDate(id: id, date: day)]
            store.mutate { $0.services = dates }
        }
        #if DEBUG
            seedAway(in: store)
            if let linked = values["appleLink"] { for id in linked.split(separator: "+") { store.seedAppleMusicLink(on: String(id)) } }
        #endif
    }

    /// `groups=2` seeds Ruth Jansen in two groups, for pictures and tests: New Life Church (open) and The Wanderers, a band. Sync stays off, as
    /// there is no server behind them.
    var seedsGroups: Bool { int("groups") == 2 }

    /// A seeded group (`groups=2`, `events=...` or `band=1`) has no session on any server, so no sign-in restore or sync round runs, and a launch
    /// does not take its missing sign-in for one the server ended.
    var hasNoServer: Bool { seedsGroups || values["events"] != nil || flag("band") == true }

    /// Writes the song settings the state names into the store, for the song the route opens.
    @MainActor func apply(to store: Store, settings: DisplaySettings, songID: String) {
        if let ready = flag("ready") { store.setReady(ready, for: songID) }
        store.update(songID) { p in
            if let key = values["key"] { p.key = KeyNames.normalized(key) }
            if let capo = int("capo") { p.capo = capo }
            if let v = flag("lyricsOnly") { p.lyricsOnly = v }
            if let v = flag("notes") { p.showNotes = v }
            if let v = flag("diagrams") { p.showDiagrams = v }
            if let v = flag("nashville") { p.nashville = v }
            if let v = flag("fit") { p.fit = v }
            if let v = int("size") {
                p.size = v
                p.fit = false
            }
            if let v = int("columns") { p.columns = v }
            if let v = int("practice") { p.practiceBpm = v }
            if let v = flag("autoScroll") {
                p.autoScroll = v
                p.light = v
            }
        }
        // `sharedInk=1` stands in for a server on a lineup song: the sample lineup's entry for this song gets a lineup song id, so a leader can share
        // a drawing on it, and a member (`me=member`) finds Anna's drawing shared on it, so pictures and tests show both sides without a server.
        #if DEBUG
            if flag("sharedInk") == true { store.seedSharedInk(on: songID) }
            if flag("movedNote") == true { store.seedMovedNote(on: songID) }
            if flag("mixedInk") == true { store.seedMixedInk(on: songID) }
        #endif
    }
}

#if DEBUG
    extension Store {
        /// The sample lineup's entry for the song gets the Apple Music link of a song page, for pictures and tests of a setlist's playlist.
        func seedAppleMusicLink(on songID: String) {
            let sunday = nextDate.id
            var entries = lineup(for: sunday)
            guard let i = entries.entries.firstIndex(where: { $0.songID == songID }) else { return }
            entries.entries[i].links = ["https://music.apple.com/us/song/\(songID)/1000000001"]
            mutate { state in
                var all = state.lineups ?? [:]
                all[sunday] = entries
                state.lineups = all
            }
        }

        /// The sample lineup's entry for the song gets a lineup song id; for a member, Anna's drawing is shared on it: a ring round the second line's
        /// third chord, in the key the lineup shows, drawn the way a finger draws it.
        func seedSharedInk(on songID: String) {
            let sunday = nextDate.id
            var entries = lineup(for: sunday)
            guard let i = entries.entries.firstIndex(where: { $0.songID == songID }) else { return }
            let lineupSongID = "5A1B2C3D-0000-4000-8000-00000000A110"
            entries.entries[i].lineupSongID = lineupSongID
            mutate { state in
                var all = state.lineups ?? [:]
                all[sunday] = entries
                state.lineups = all
            }
            guard !isLeader, let song = lineupSong(songID) else { return }
            let layer = InkLayer(
                key: song.key, capo: 0, lyricsOnly: false, groups: Self.sampleRing(on: InkAnchor(section: 0, line: 1, segment: 2)),
                noteID: "sample-shared-ink", lineupSongID: lineupSongID, shared: true, author: "Anna Visser")
            setSharedInk([layer], for: songID)
        }

        /// This person's own two drawings in the view the lineup shows, kept under both names of its key: one shared with the team, one private.
        /// On a song no lineup holds, such as one of a group that is not open, they are in the view its Library page shows.
        func seedMixedInk(on songID: String) {
            guard let song = lineupSong(songID) ?? song(songID) else { return }
            let lineupSongID = nextDateLineupSongID(songID)
            mutate {
                $0.ink[songID] = [
                    InkLayer(
                        key: song.key + "m", capo: 0, lyricsOnly: false, groups: Self.sampleRing(on: InkAnchor(section: 0, line: 1, segment: 2)),
                        lineupSongID: lineupSongID, shared: true),
                    InkLayer(key: song.key, capo: 0, lyricsOnly: false, groups: Self.sampleRing(on: InkAnchor(section: 0, line: 2, segment: 1))),
                ]
            }
        }

        private static func sampleRing(on anchor: InkAnchor) -> [InkGroup] {
            let ink = PKInk(.pen, color: .label)
            let points = stride(from: 0.0, through: 2 * Double.pi, by: Double.pi / 12).map { angle -> PKStrokePoint in
                PKStrokePoint(
                    location: CGPoint(x: 11 + 13 * cos(angle), y: 9 + 11 * sin(angle)), timeOffset: angle, size: CGSize(width: 3, height: 3),
                    opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            let drawing = PKDrawing(strokes: [PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: .now))])
            return InkMath.groups(of: drawing, frames: [anchor: CGRect(x: 0, y: 0, width: 60, height: 40)], unit: 16)
        }

        /// The first section's heading shows two notes of this person's: one shared with the team, and a private one whose line a chart edit took out.
        func seedMovedNote(on songID: String) {
            mutate {
                $0.lineNotes[songID] = [
                    LineNote(section: 0, line: LineNote.heading, text: "build here", shared: true),
                    LineNote(section: 0, line: 90, text: "watch my left hand"),
                ]
            }
        }
    }
#endif
