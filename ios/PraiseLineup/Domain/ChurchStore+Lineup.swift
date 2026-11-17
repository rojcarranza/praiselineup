import Foundation

/// The leader's lineups (PRD 6.1 D, piece 6): one per service, saved on this device, each song played as the lineup says.
extension ChurchStore {
    /// The lineup saved for a service: the sample lineup for this Sunday until the leader changes it, none for other Sundays.
    func lineup(for serviceID: String) -> Lineup {
        state.lineup(for: serviceID)
    }

    /// This Sunday's songs in order, each as the lineup says it is played; a song removed from the library is skipped.
    var lineup: [Song] { lineupSongs(for: thisSunday.id) }

    func lineupSongs(for serviceID: String) -> [Song] { lineup(for: serviceID).entries.compactMap(lineupSong) }

    /// A lineup song for one Sunday: the lineup's key moves every chord, and its tempo, time and note stand in for the
    /// song's own. The song in the library keeps its master key and tempo (PRD 6.1 D acceptance).
    func lineupSong(_ entry: LineupEntry) -> Song? {
        guard var song = song(entry.songID) else { return nil }
        if let key = entry.key, KeyNames.normalized(key) != song.key {
            let t = Transposition(from: KeyNames.note(song.key), to: KeyNames.note(key))
            song.chordPro = ChordPro.write(ChordPro.transposed(song.chart, by: t))
            song.key = KeyNames.normalized(key)
        }
        if let bpm = entry.bpm { song.bpm = bpm }
        if let time = entry.time { song.time = time }
        if let note = entry.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty { song.stageNote = note }
        return song
    }

    /// This Sunday's version of a song, for a chart opened from This Sunday or stage mode.
    func lineupSong(_ songID: String) -> Song? {
        lineup(for: thisSunday.id).entries.first { $0.songID == songID }.flatMap(lineupSong)
    }

    /// Saves a service's lineup. An edit returns it to draft until the leader publishes again (also in a group on the server); `publish`
    /// publishes it: at once on this device, and once the server has taken it in a group on the server, until then it reads Publishing.
    func saveLineup(_ lineup: Lineup, for serviceID: String, publish: Bool = false, keepingPhase: Bool = false) {
        var all = fullSchedule
        // A gig's songs are kept set by set, so the order here is the order the server answers in.
        var lineup = lineup
        if let service = all.first(where: { $0.id == serviceID }) { lineup.entries = lineup.ordered(bySets: service.setCount) }
        if let i = all.firstIndex(where: { $0.id == serviceID }) {
            var phase = all[i].lineup.after(.edited(songCount: lineup.entries.count))
            if keepingPhase {
                // A tweak to one song of a setlist (a tempo or key saved for the team, a set clamped) leaves the phase as it is, so a
                // published setlist stays visible to the team. Its lineup save then tells the server to keep it published
                // (`keepPublished`, SyncEngine.sendLineup), so nothing is published again.
                phase = all[i].lineup
            } else if publish && !lineup.entries.isEmpty {
                phase = phase.after(.publishTapped)
                if !isSynced { phase = phase.after(.serverPublished) }
            }
            all[i].lineup = phase
        }
        mutate { state in
            var lineups = state.lineups ?? [:]
            lineups[serviceID] = lineup
            state.lineups = lineups
            state.services = all
        }
        if isSynced {
            enqueue(.sunday(serviceID))
            enqueue(.lineup(serviceID))
            if publish { enqueue(.publish(serviceID)) }
        }
    }

    /// The drummer's "Save for team" on a chart opened from This Sunday and in Tools, Metronome, This Sunday: the tempo for this Sunday's
    /// lineup, leaving the song's own tempo alone (PRD 6.1 D: "a drummer's saved tempo change for one lineup does not change the song's master tempo").
    /// A leader saves the setlist as well. A member may not (the server refuses a date or lineup save from anyone but a leader), so
    /// their own copy takes the tempo, for their chart and stage view, and only the tempo goes to the server, which the team may save.
    func setLineupBpm(_ bpm: Int, for songID: String) {
        let serviceID = thisSunday.id
        var current = lineup(for: serviceID)
        guard let i = current.entries.firstIndex(where: { $0.songID == songID }) else { return }
        current.entries[i].bpm = bpm == song(songID)?.bpm ? nil : bpm
        update(songID) { $0.practiceBpm = nil }
        if isLeader {
            saveLineup(current, for: serviceID, keepingPhase: thisSunday.lineup == .published)
        } else {
            mutate { state in
                var lineups = state.lineups ?? [:]
                lineups[serviceID] = current
                state.lineups = lineups
            }
        }
        if isSynced { enqueue(.tempo(serviceID, songID)) }
    }

    /// A leader's "For the team" on a chart opened from This Sunday: the key for this Sunday's lineup, as the setlist editor sets it.
    /// The song in the library keeps its own key, and the leader's own key for the song is cleared so the chart shows the team's.
    func setLineupKey(_ key: String, for songID: String) {
        var current = lineup(for: thisSunday.id)
        guard let i = current.entries.firstIndex(where: { $0.songID == songID }), let library = song(songID) else { return }
        let normalized = KeyNames.normalized(key)
        current.entries[i].key = normalized == library.key ? nil : normalized
        update(songID) { $0.key = nil }
        saveLineup(current, for: thisSunday.id, keepingPhase: thisSunday.lineup == .published)
    }

    // MARK: Song editor

    /// The versions of a song saved on this device, newest first.
    func revisions(of songID: String) -> [SongRevision] { (state.revisions?[songID] ?? []).sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) } }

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
        add(song)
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
