import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the case asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// One person's phone: the app's own store, sign-in, sync and stage session. Each change is made with the call its screen makes.
@MainActor
final class Phone {
    let store: Store, account: AccountModel, engine: SyncEngine
    let stage = StageSession(count: 1)
    let follow: LeaderFollow

    init(_ name: String, in folder: URL) async {
        store = Store(directory: folder.appendingPathComponent(name))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TeamServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://r21.invalid")!, session: URLSession(configuration: config))
        await account.signInForTest(id: name, name: name)
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        follow = LeaderFollow(role: store.isLeader ? .leader : .follower, link: TeamLiveLink())
        await engine.syncNow()
        // The leader opens stage mode first and leads; the member's phone finds them leading and follows.
        await follow.pollOnce(stage, songIDs: [TeamServer.song])
        await follow.settled()
    }

    private var played: Song { store.lineupSong(TeamServer.song, on: TeamServer.date)! }
    private var prefs: SongPrefs { store.prefs(TeamServer.song) }

    private func context(_ edit: ChartEditSession? = nil) -> SongContext {
        let settings = SongSettings(drums: false, chords: true, smallestTextSize: 12, showSongOrder: false, lastEditScope: .all, rememberEditScope: { _ in })
        return SongContext(
            store: store, settings: settings, timer: ChordTimer(), setlist: .date(TeamServer.date), edit: edit, drawing: false, listenClosed: true)
    }

    func make(_ change: String, _ value: String, _ other: String?) async {
        let song = played
        let id = song.id
        switch change {
        case "key": store.update(id) { $0.choose(KeyNames.normalized(value), on: song) }  // SongPageSheets, the Key sheet
        case "capo": store.update(id) { $0.capo = Int(value)! }  // SongPageSheets, the Capo sheet
        case "lyrics": store.update(id) { $0.lyricsOnly = value == "on" }  // SongDock and the Display sheet
        case "practice": store.update(id) { $0.practiceBpm = Int(value)! == song.bpm ? nil : Int(value)! }  // SongClick.setPractice
        case "stagetempo": stage.tempos[id] = Int(value)! == song.bpm ? nil : Int(value)!  // StageView.setTempo
        case "pages": stage.pageCount = Int(value)!  // StageView, after a view change fits the chart again
        case "turn", "turnback":
            let moves = stage.moves
            if change == "turn" { stage.advance() } else { stage.back() }
            if stage.moves != moves { follow.turned(LivePosition(songID: id, index: stage.index, page: stage.page)) }  // StageView's onChange
            await follow.settled()
        case "teamkey": if store.isLeader { store.setLineupKey(KeyNames.normalized(value), for: id, on: TeamServer.date) }
        case "teamtempo": store.saveTeamTempo(Int(value)!, for: id, from: .date(TeamServer.date))
        case "songtempo": store.saveTeamTempo(Int(value)!, for: id, from: .library)
        case "chord": pick(other!, at: Int(value)!, on: song)
        default: fatalError("no change is named \(change)")
        }
    }

    /// A leader's Edit chart for everyone: the chord wanted, as it is played in this person's key and capo, is written back the way
    /// `SongPageSheets.picked` does. The name they pick is worked out from the keys, not asked of the display under test.
    private func pick(_ wanted: String, at place: Int, on song: Song) {
        guard context().canEditTeam(song) else { return }
        let id = song.id
        var edit = ChartEditSession(song: store.song(id)!, marks: [], scope: .all, base: store.state.sync?.songVersions[id])
        let spell = context(edit).display(song, prefs)
        let shape = KeyNames.shifted(song.chartKey(prefs), by: -prefs.capo)
        let played = ChordPro.transposed(chord: wanted, by: Transposition(from: KeyNames.note(store.song(id)!.key), to: KeyNames.note(shape)))
        let written = ChordPro.transposed(chord: played, by: spell.transposition.inverse)
        let now = edit.song.chart.chords[place]
        edit.changeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: place), chord: now, offset: place * 3), to: written)
        _ = store.saveChart(&edit)
    }

    /// What this person sees and hears: key, capo, view, the tempo of the song page and of stage mode, and the chords as the chart draws them.
    var sees: String {
        let song = played
        let context = context()
        let spell = context.display(song, prefs)
        let chords = context.sections(song).flatMap(\.lines).flatMap(\.segments).compactMap(\.chord).map(spell.shown(for:))
        return [
            song.chartKey(prefs), "\(prefs.capo)", context.lyricsOnly(prefs) ? "lyrics" : "chords", "\(prefs.practiceBpm ?? song.bpm)",
            "\(stage.tempos[song.id] ?? song.bpm)", chords.joined(separator: ","),
        ].joined(separator: " ")
    }
}
