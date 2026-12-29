import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the case asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// One person's phone: the app's own store, sign-in and sync. Each change is made with the call its screen makes.
@MainActor
final class Phone {
    let store: Store, account: AccountModel, engine: SyncEngine
    private let name: String
    private let date = SetlistServer.date

    init(_ name: String, in folder: URL) async {
        self.name = name
        store = Store(directory: folder.appendingPathComponent(name))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SetlistServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://setlist.invalid")!, session: URLSession(configuration: config))
        await account.signInForTest(id: name, name: name)
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        await engine.syncNow()
    }

    func make(_ change: [String]) {
        var lineup = store.lineup(for: date)
        let song = lineup.entries.first?.songID ?? ""
        switch change[0] {
        case "offline": SetlistServerLink.offline.insert(name)
        case "add":  // LineupEditorScreen, Add from library
            lineup.entries.append(LineupEntry(songID: SetlistServer.songs[change[1]]!))
            store.saveLineup(lineup, for: date)
        case "remove":  // LineupEditorScreen, a song's sheet
            lineup.entries.removeAll { $0.songID == SetlistServer.songs[change[1]]! }
            store.saveLineup(lineup, for: date)
        case "move":  // LineupEditorScreen, a song dragged to another set
            lineup.move(SetlistServer.songs[change[1]]!, toSet: Int(change[2])! - 1, of: store.service(date)!.setCount, before: nil)
            store.saveLineup(lineup, for: date)
        case "first":  // LineupEditorScreen, a song dragged to the top
            lineup.move(SetlistServer.songs[change[1]]!, toSet: 0, of: store.service(date)!.setCount, before: song)
            store.saveLineup(lineup, for: date)
        case "delete": _ = store.removeSong(SetlistServer.songs[change[1]]!)  // The library's Delete
        case "songnote":  // LineupEditorScreen, Save for this Sunday in a song's sheet
            lineup.entries[0].note = change[1]
            store.saveLineup(lineup, for: date)
        case "note":  // LineupEditorScreen, the script note
            lineup.scriptNote = change[1]
            store.saveLineup(lineup, for: date)
        case "link":  // LineupEditorScreen, the reference link
            lineup.link = change[1]
            store.saveLineup(lineup, for: date)
        case "publish": store.saveLineup(lineup, for: date, publish: true)  // LineupEditorScreen, Publish
        case "tempo": store.saveTeamTempo(Int(change[1])!, for: song, from: .date(date))
        case "key": store.setLineupKey(change[1], for: song, on: date)
        case "time":  // LineupEditorScreen, a song's sheet
            lineup.entries[0].time = change[1]
            store.saveLineup(lineup, for: date)
        case "sets":  // The date's own page
            let service = store.service(date)!
            let sets = (0..<Int(change[1])!).map { GigSet(name: "Set \($0 + 1)", minutes: 45) }
            store.updateDate(date, kind: .gig, date: service.date, place: service.place, sets: sets)
        case "place":  // The date's own page
            let service = store.service(date)!
            store.updateDate(date, kind: .gig, date: service.date, place: change[1], sets: service.sets)
        case "songtempo": store.saveTeamTempo(Int(change[1])!, for: song, from: .library)  // Save for team in the library
        case "songkey":  // The song editor, with the chords retyped in the new key
            var edited = store.song(song)!
            let moved = Transposition(from: KeyNames.note(edited.key), to: KeyNames.note(change[1]))
            edited.chordPro = ChordPro.write(ChordPro.transposed(edited.chart, by: moved))
            edited.key = change[1]
            store.saveEdited(edited)
        case "keyname":  // The song editor's Key menu, which leaves the chords
            let opened = store.editorOpening(store.song(song)!)
            var draft = SongEditorDraft(song: opened.song)
            draft.key = change[1]
            store.saveFromEditor(draft.song(existing: opened.song, id: song), openedOn: opened)
        case "mine": store.resolve(store.conflicts[0], choosing: .mine)  // The question a teammate's newer song raises
        case "theirs": store.resolve(store.conflicts[0], choosing: .theirs)
        case "songtime":  // The song editor
            var edited = store.song(song)!
            edited.time = change[1]
            store.saveEdited(edited)
        case "olderapp":  // What the app kept before it held a date's own key, tempo and time: nothing, where they are the song's own.
            let own = store.song(song)!
            for i in lineup.entries.indices where lineup.entries[i].songID == song {
                if lineup.entries[i].key == own.key { lineup.entries[i].key = nil }
                if lineup.entries[i].bpm == own.bpm { lineup.entries[i].bpm = nil }
                if lineup.entries[i].time == own.time { lineup.entries[i].time = nil }
            }
            store.mutate {
                $0.lineups?[date] = lineup
                $0.sync?.plannedValuesRead = false
            }
        case "ready": store.setReady(true, for: song)
        case "ownkey": store.update(song) { $0.key = change[1] }  // The song's page, Key for me
        case "owncapo": store.update(song) { $0.capo = Int(change[1])! }  // The song's page, Capo
        case "owner": SetlistServer.now.ownerSaves(Array(change.dropFirst()))
        default: fatalError("no change is named \(change[0])")
        }
    }

    /// Groups: a band this person is in as well, or their church again. The group they leave stays on the phone as it was last read.
    func open(_ group: String) async throws {
        SetlistServer.now.bandMembers.insert(name)
        try await account.refreshGroupList()
        store.open(group: UUID(uuidString: group == "band" ? SetlistServer.band : SetlistServer.church)!)
    }

    var waits: Int { store.outbox.count }
    /// This person's own key on the date's first song and the chords it makes of the chart, in the server's words.
    var own: String? {
        guard let id = SetlistServer.songs["Holy"], let key = store.prefs(id).key, let song = store.song(id) else { return nil }
        return SetlistServer.own(key, on: song.chordPro, in: song.key)
    }
    var phase: SetlistPhase { store.fullSchedule.first { $0.id == date }!.lineup }

    /// The date's setlist as this phone shows it, in the server's words; nil when it shows no such date.
    var shows: SetlistServer.Setlist? {
        guard let service = store.fullSchedule.first(where: { $0.id == date }) else { return nil }
        let lineup = store.lineup(for: date)
        return SetlistServer.Setlist(
            rows: lineup.entries.map {
                let song = store.lineupSong($0)!
                return .init(
                    id: $0.lineupSongID ?? "", songID: $0.songID, set: $0.set ?? 0, key: song.key, tempo: song.bpm, time: song.time, notes: $0.note ?? "",
                    chords: SetlistServer.chords(song.chordPro))
            }, scriptNote: lineup.scriptNote ?? "", link: lineup.link ?? "",
            sets: service.sets.map { ["name": $0.name, "minutes": $0.minutes] })
    }
}
