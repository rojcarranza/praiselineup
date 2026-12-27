import ChordKit
import Domain
import Foundation

/// The leader's lineups (PRD 6.1 D, piece 6): one per service, saved on this device, each song played as the lineup says.
extension Store {
    /// The lineup saved for a service: the sample lineup for this Sunday until the leader changes it, none for other Sundays.
    func lineup(for serviceID: String) -> Lineup { lineupStore.lineup(for: serviceID) }

    /// This Sunday's songs in order, each as the lineup says it is played; a song removed from the library is skipped.
    var lineup: [Song] { lineupSongs(for: nextDate.id) }

    func lineupSongs(for serviceID: String) -> [Song] { lineup(for: serviceID).entries.compactMap(lineupSong) }

    /// A lineup song for one Sunday: the lineup's key moves every chord, and its tempo, time and note stand in for the
    /// song's own. The song in the library keeps its master key and tempo (PRD 6.1 D acceptance).
    func lineupSong(_ entry: LineupEntry) -> Song? {
        guard var song = song(entry.songID) else { return nil }
        // A minor song's team key saved as a major name ("G") moves its chords to Gm, and the setlist, stage mode and its Key sheet name it so.
        if let key = entry.key.map({ KeyNames.inMode($0, of: song.key) }), key != song.key {
            let t = Transposition(from: KeyNames.note(song.key), to: KeyNames.note(key))
            song.chordPro = ChordPro.write(ChordPro.transposed(song.chart, by: t))
            song.key = key
        }
        if let bpm = entry.bpm { song.bpm = bpm }
        if let time = entry.time { song.time = time }
        if let note = entry.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty { song.stageNote = note }
        return song
    }

    /// This Sunday's version of a song.
    func lineupSong(_ songID: String) -> Song? { lineupSong(songID, on: nextDate.id) }

    /// A date's version of a song, for a chart opened from that date's setlist; nil when the song is not on it.
    func lineupSong(_ songID: String, on dateID: String) -> Song? {
        lineup(for: dateID).entries.first { $0.songID == songID }.flatMap(lineupSong)
    }

    /// Saves a service's lineup, each song with the key, tempo and time it is planned with (`LineupEntry.planned`). An edit leaves it a draft, or in a group on the server an edit waiting that the team does not see until the leader publishes again; `publish`
    /// publishes it: at once on this device, and once the server has taken it in a group on the server, until then it reads Publishing.
    /// An edit made before the server has taken a publish goes to the team with it (PRD 6.6 rule 22), so it asks for a publish too.
    func saveLineup(_ lineup: Lineup, for serviceID: String, publish: Bool = false) {
        let publishes = publish || outbox.contains(.publish(serviceID))
        var all = fullSchedule
        // A gig's songs are kept set by set, so the order here is the order the server answers in.
        var lineup = lineup
        if let service = all.first(where: { $0.id == serviceID }) { lineup.entries = lineup.ordered(bySets: service.setCount) }
        lineup.entries = lineup.entries.map { entry in song(entry.songID).map(entry.planned) ?? entry }
        if let i = all.firstIndex(where: { $0.id == serviceID }) {
            let count = lineup.entries.count
            var phase = all[i].lineup.after(.edited(songCount: count, keptForTeam: isSynced))
            if publishes && !lineup.entries.isEmpty {
                phase = phase.after(.publishTapped)
                if !isSynced { phase = phase.after(.serverPublished) }
            }
            all[i].lineup = phase
        }
        mutate { state in
            let date = all.first { $0.id == serviceID }
            let before = date.map { state.sundayBody($0) }
            var lineups = state.lineups ?? [:]
            lineups[serviceID] = lineup
            state.lineups = lineups
            state.services = all
            if let date, let before { state.noteDateEdit(of: serviceID, from: before, to: state.sundayBody(date)) }
        }
        if isSynced {
            enqueue(.sunday(serviceID))
            enqueue(.lineup(serviceID))
            // Behind the edit it shows the team. The server may already have taken a publish that is on its way, so that one is followed by another.
            if publishes { enqueueLast(.publish(serviceID)) }
        }
    }

    /// A leader's "For the team" on a chart opened from a date's setlist: the key for that date's lineup, as the setlist editor sets it.
    /// The song in the library keeps its own key, and the leader's own key for the song is cleared so the chart shows the team's.
    /// Only the key goes to the server, as a saved tempo does (`writeDateTempo`), and the setlist's phase stays as it is.
    func setLineupKey(_ key: String, for songID: String, on dateID: String) {
        let serviceID = state.currentServiceID(dateID)
        var current = lineup(for: serviceID)
        guard let i = current.entries.firstIndex(where: { $0.songID == songID }), let library = song(songID) else { return }
        current.entries[i].key = KeyNames.inMode(key, of: library.key)
        update(songID) { $0.key = nil }
        mutate { state in
            var lineups = state.lineups ?? [:]
            lineups[serviceID] = current
            state.lineups = lineups
        }
        if isSynced { enqueue(.key(serviceID, songID)) }
    }

    // MARK: Song editor

    /// The versions of a song saved on this device, newest first.
    func revisions(of songID: String) -> [SongRevision] {
        (contentState.revisions?[songID] ?? []).sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Saves a song from the editor and keeps the version saved as a revision (the last ten).
    @discardableResult func saveEdited(_ song: Song, at date: Date = .now) -> Int {
        var number = 0
        mutate { state in
            var all = state.revisions ?? [:]
            var mine = all[song.id] ?? []
            number = (mine.compactMap(\.number).max() ?? mine.count) + 1
            mine.append(SongRevision(date: date, song: song, number: number))
            all[song.id] = Array(mine.suffix(10))
            state.revisions = all
        }
        let charts = chartsWithMarks()
        add(song)
        matchMarks(to: charts)
        return number
    }

    /// An id for a new typed song: the CCLI number when there is one, else the title, made unique against the library.
    func newSongID(ccli: String?, title: String) -> String {
        let base = SongImport.songID(ccli: ccli?.isEmpty == false ? ccli : nil, title: title, prefix: "typed")
        guard song(base) != nil else { return base }
        var n = 2
        while song("\(base)-\(n)") != nil { n += 1 }
        return "\(base)-\(n)"
    }
}
