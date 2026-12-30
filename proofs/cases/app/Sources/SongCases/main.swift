import Domain
import Foundation

@testable import PraiseLineup

// Answers the cases of R17 and R33 (proofs/cases/R17.txt and R33.txt) with the app's own store: one case a line in, one line out.
// A case is a person, then what they do in order, such as "church:leader,band:member combine zion kindle church; change zion".
// The answer is every song left, each with its library, how often it was changed, the groups or the catalog whose words it has, and whether
// this person may change it now.
// proofs/Rules/SongCases.lean answers the same lines from the definitions the rules are proved of.

let churchID = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
let bandID = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!

struct Unreadable: Error {}

@MainActor final class Phone {
    private let store = Store(directory: nil)
    /// Each song by its name in the cases, in the order the songs came. A copy starts at its source's tempo, so each has its own to count from.
    private var ids: [(name: String, id: String, bpm: Int)] = []
    /// The words that show a song was taken from, and the library that song was in.
    private var marks: [(words: String, library: String)] = []
    private var typed = 0
    private var made = 0

    init(_ person: String) throws {
        var leads: [String: Bool] = [:]
        for part in person == "alone" ? [] : person.split(separator: ",") {
            let words = part.split(separator: ":").map(String.init)
            guard words.count == 2, ["church", "band"].contains(words[0]), ["leader", "member"].contains(words[1]) else { throw Unreadable() }
            leads[words[0]] = words[1] == "leader"
        }
        let me = UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true)
        var state = SavedState()
        state.showStarterSongs = true
        state.customSongs = [song("kindle", in: "mine") { $0.own = true }]
        var sync = SyncState(churchID: churchID)
        sync.starters = [song("abide", in: "songbook") { $0.starter = true }]
        var bandSync = sync
        bandSync.churchID = bandID
        if let leader = leads["church"] {
            sync.catalog = [song("cornerstone", in: "catalog") { $0.licence = SongLicence(licensor: "PraiseCharts") }]
            state.customSongs.append(song("zion", in: "church"))
            let church = GroupDTO(id: churchID, name: "New Life", country: "NL", ccliLicenceNumber: nil, role: leader ? .leader : .member)
            state.account = AccountSnapshot(user: me, church: church)
        }
        state.sync = sync
        if let leader = leads["band"] {
            let band = GroupDTO(id: bandID, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: leader ? .leader : .member, kind: .band)
            let aaron = song("aaron", in: "band")
            if leads["church"] == nil {
                state.account = AccountSnapshot(user: me, church: band)
                state.sync = bandSync
                state.customSongs.append(aaron)
            } else {
                state.parked = [bandID.uuidString: ParkedGroup(church: band, songs: [aaron], sync: bandSync, owner: me.id)]
            }
        }
        if leads.isEmpty { state.justMe = true }
        store.mutate { $0 = state }
    }

    /// A song of the start, whose words name it so that a copy of them can be found in another song.
    private func song(_ name: String, in library: String, _ change: (inout Song) -> Void = { _ in }) -> Song {
        // A group's song has an id from the server, as on every phone but the one that made it: the app reads any other id as a song the server
        // never took.
        let id = ["church", "band"].contains(library) ? UUID().uuidString.lowercased() : name
        var song = Self.song(id, words: "words of \(name)")
        change(&song)
        ids.append((name, id, song.bpm))
        marks.append(("words of \(name)", library))
        return song
    }

    private static func song(_ id: String, words: String) -> Song {
        Song(
            id: id, title: id, artist: "Trad", key: "G", time: "4/4", bpm: 80, starter: false,
            chordPro: "{start_of_verse: Verse 1}\n[G]\(words)\n{end_of_verse}")
    }

    /// Every song on the phone that is not deleted, with its library, read from the saved rows and not from the lists the screens draw.
    private var rows: [(song: Song, library: String)] {
        let state = store.state
        let open = state.account?.church?.id
        func name(_ id: UUID?) -> String { id == churchID ? "church" : id == bandID ? "band" : "nowhere" }
        var rows = state.customSongs.map { ($0, $0.own == true ? "mine" : name(open)) }
        rows += (state.sync?.starters ?? []).map { ($0, "songbook") }
        rows += (state.sync?.catalog ?? []).map { ($0, "catalog") }
        for group in state.parked.values where group.church.id != open {
            rows += group.songs.map { ($0, name(group.church.id)) }
            rows += (group.rows.sync?.catalog ?? []).map { ($0, "catalog") }
        }
        return rows.filter { $0.0.archived != true }.map { (song: $0.0, library: $0.1) }
    }

    private func target(_ word: String) throws -> AddTarget {
        guard let target = ["mine": AddTarget.mine, "church": .group(churchID), "band": .group(bandID)][word] else { throw Unreadable() }
        return target
    }

    private func group(_ word: String) throws -> UUID {
        guard case .group(let id) = try target(word) else { throw Unreadable() }
        return id
    }

    func act(_ words: [String]) throws {
        var before = Set(rows.map(\.song.id))
        // A name the phone has no song for goes to the store as it is, as the id of a song that is gone would.
        func id(_ at: Int) -> String { ids.first { $0.name == words[at] }?.id ?? words[at] }
        switch (words.first, words.count) {
        case ("open", 2): store.open(group: try group(words[1]))
        case ("write", 2):
            typed += 1
            let words = (to: try target(words[1]), text: "typed words \(typed).")
            store.add(Self.song("typed-\(typed)", words: words.text), to: words.to)
            if let new = rows.first(where: { !before.contains($0.song.id) }) { marks.append((words.text, new.library)) }
        case ("combine", 4):
            let picks: [Store.CombinePick] = [.init(songID: id(1), sectionIndex: 0), .init(songID: id(2), sectionIndex: 0)]
            store.saveMix(name: "Mix", first: id(1), second: id(2), picks: picks, key: "G", to: try target(words[3]))
        case ("share", 3): _ = store.copyToGroup(id(1), group: try group(words[2]))
        case ("pick", 3): store.copySongbookSongs([id(1)], toGroup: try group(words[2]))
        case ("change", 2):
            let bpm = rows.first { $0.song.id == id(1) }?.song.bpm ?? 80
            store.saveTeamTempo(bpm + 1, for: id(1), from: .library)
        case ("delete", 2): store.removeSong(id(1))
        case ("again", 2), ("again", 3) where words.count == 2 || words[2] == "demoted":
            let old = id(1)
            if saveAgain(old, leads: words.count == 2) {
                // The new song may take the id the delete left free, and is a new song all the same.
                ids.removeAll { $0.id == old }
                before.remove(old)
            }
        default: throw Unreadable()
        }
        for row in rows where !before.contains(row.song.id) {
            made += 1
            ids.append(("new\(made)", row.song.id, row.song.bpm))
        }
    }

    /// The song editor's Save as a new song, with Add to left where the last new song put it. `leads` false: the person was made a member of
    /// the song's group while the editor was open, and leads it again afterwards. True when the app says it saved.
    private func saveAgain(_ id: String, leads: Bool) -> Bool {
        // A deleted group song stays archived until the server took the delete, and no page opens the editor on it.
        guard let song = store.song(id), song.archived != true, song.own == true || store.mayChangeGroupSong(song) else { return false }
        let opening = store.editorOpening(song)
        let draft = SongEditorDraft(song: song)
        if song.own == true { store.removeSong(id) } else { store.mutate { $0.customSongs.removeAll { $0.id == id } } }
        let role = store.state.account?.church?.role
        if !leads, song.own != true { store.mutate { $0.account?.church?.role = .member } }
        let saved = store.saveAgain(draft, as: store.newSongID(ccli: draft.ccli, title: draft.title), openedOn: opening) != nil
        if !leads, song.own != true, let role { store.mutate { $0.account?.church?.role = role } }
        return saved
    }

    var answer: String {
        let rows = rows
        return ids.compactMap { name, id, bpm in
            guard let row = rows.first(where: { $0.song.id == id }) else { return nil }
            let from = [row.library] + marks.filter { row.song.chordPro.contains($0.words) }.map(\.library)
            let held = ["church", "band", "catalog"].filter(from.contains)
            let may = row.song.own == true || store.mayChangeGroupSong(row.song)
            return "\(name)=\(row.library)/\(row.song.bpm - bpm)/\(held.isEmpty ? "-" : held.joined(separator: "+"))/\(may ? "may" : "no")"
        }.joined(separator: " ")
    }
}

while let line = readLine() {
    do {
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { throw Unreadable() }
        let phone = try Phone(parts[0])
        for action in parts[1].split(separator: ";") { try phone.act(action.split(separator: " ").map(String.init)) }
        print(phone.answer)
    } catch { print("unreadable case") }
}
