import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the case asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// One phone: the app's own store, sign-in, sync and practice days. Each change is made with the call its screen makes.
@MainActor
final class TeamPhone {
    let store: Store, account: AccountModel, engine: SyncEngine, practice: PracticeModel
    private let storage = MemorySessionStorage(), host: String
    /// Songs by their letter in a case: the group's own, and a starter song the app carries, whose settings go another way.
    static let songs = ["S": TeamServer.song, "H": "all-hail"]

    init(_ name: String, host: String, in folder: URL) {
        self.host = host
        store = Store(directory: folder.appendingPathComponent(name))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TeamServerLink.self]
        practice = PracticeModel(defaults: UserDefaults(suiteName: "\(host)-\(name)")!)
        account = AccountModel(
            store: store, practice: practice, storage: storage, baseURL: URL(string: "https://\(host)")!, session: URLSession(configuration: config))
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        // As `AppDependencies` wires it, through `DeviceErase`.
        store.onWiped = { [practice] in practice.forget() }
    }

    var person: String? { account.isSignedIn ? store.account?.user.displayName : nil }

    /// The song as the date plays it, or as Library has it.
    private func played(_ id: String, _ place: String) -> Song { place == "date" ? store.lineupSong(id, on: TeamServer.date)! : store.song(id)! }
    private func tempoPlace(_ place: String) -> TempoPlace { place == "date" ? .date(TeamServer.date) : .library }

    func make(_ step: [String]) async {
        if step[0] == "in" {
            guard person == nil else { return }
            await account.signInForTest(id: step[1], name: step[1])
            precondition(person == step[1], "\(step[1]) could not sign in: \(account.failure ?? "")")
            // `RootView`, once a person is signed in.
            await engine.syncNow()
            return
        }
        guard person != nil else { return }
        let id = step.count > 1 ? Self.songs[step[1]] ?? "" : ""
        switch step[0] {
        case "mark": store.setProgress(step[2] == "none" ? nil : SongProgress(rawValue: step[2])!, for: id)  // SongProgressRow
        case "practise":  // SongClick.setPractice and MetronomeTool.setPractice
            let song = played(id, step[2])
            let bpm = Int(step[3])!
            store.update(id) { $0.practiceBpm = bpm == song.bpm ? nil : bpm }
        case "ladder":  // SongClick.apply, for a tempo the ladder reached
            let song = played(id, step[2])
            store.update(id) { $0.ladderReached(Int(step[3])!, target: song.bpm) }
        case "day":  // LogsPractice, once a click has played long enough for the day to count
            practice.send(.played(song: Self.songs["S"]!, seconds: PracticeLog.practisedSeconds, day: Self.day(Int(step[1])!)))
        case "ready": store.setReady(step[2] == "on", for: id)  // the song page's Mark ready
        case "save":  // SongDock and MetronomeTool, which offer it only where `tempoTarget` says so
            let place = tempoPlace(step[2])
            guard store.tempoTarget(for: id, from: place).isOffered else { return }
            store.saveTeamTempo(store.prefs(id).practiceBpm ?? played(id, step[2]).bpm, for: id, from: place)
        case "setlist":  // LineupEditorScreen's Publish, for a leader
            if store.isLeader { store.saveLineup(store.lineup(for: TeamServer.date), for: TeamServer.date, publish: true) }
        case "sync": await engine.syncLight()
        case "out": await account.signOut(step[1] == "keep" ? .keepSongs : .erase)
        case "end":
            TeamServer.byHost[host]!.refused.insert(storage.token!)
            await engine.syncLight()
            precondition(person == nil, "the server's refusal did not end the sign-in")
        default: fatalError("no step is named \(step[0])")
        }
    }

    private static func day(_ number: Int) -> PracticeDay { PracticeDay(key: "2036-10-0\(number)")! }

    /// What the person signed in here can see of practice: each song's tempos, mark and practice tempo, the practice days, and who is ready.
    var shows: String? {
        guard let person else { return nil }
        let songs = ["S", "H"].map { letter in
            let id = Self.songs[letter]!
            let own = store.prefs(id)
            let team = letter == "S" ? ["\(played(id, "date").bpm)", "\(played(id, "library").bpm)"] : ["\(played(id, "library").bpm)"]
            return ([letter] + team + [own.progress?.rawValue ?? "-", own.practiceBpm.map { "\($0)" } ?? "-"]).joined(separator: " ")
        }
        let days = (1...9).filter { practice.log.isPractiseDay(Self.day($0)) }.map { "\($0)" }
        let team = TeamServer.people.keys.sorted().filter { store.state.serverSaysReady(.account(UUID(uuidString: TeamServer.people[$0]!.id)!)) }
        func text(_ all: [String]) -> String { all.isEmpty ? "-" : all.joined(separator: ",") }
        let mine = store.isReady(Self.songs["S"]!, on: TeamServer.date) ? "ready" : "-"
        return "\(person): \(songs.joined(separator: ", ")), days \(text(days)), \(mine), team \(text(team))"
    }
}
