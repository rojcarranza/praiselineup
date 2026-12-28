import Domain
import Foundation

extension Store {
    /// Whether the song is on this Sunday's lineup, which is what makes a chart opened from there a date's chart.
    func isOnNextDate(_ songID: String) -> Bool { isOnLineup(songID, of: nextDate.id) }

    /// Whether the song is on a date's lineup, which makes a chart opened from that date's page the date's chart.
    func isOnLineup(_ songID: String, of dateID: String) -> Bool { lineup(for: dateID).contains(songID) }

    /// The one rule for Save for team. Edit chart shares its half: who changes a group song's own values (`mayChangeGroupSong`).
    func tempoTarget(for songID: String, from place: TempoPlace) -> TempoTarget {
        switch place {
        case .nextDate:
            return tempoTarget(for: songID, from: .date(nextDate.id))
        case .date(let id):
            // A date that has passed is read-only, as its page is.
            return service(id) != nil && isOnLineup(songID, of: id) ? .date : .notOffered
        case .library:
            guard let song = song(songID), !isParkedSong(songID) else { return .notOffered }
            if song.own == true { return .ownSong }
            let inCustomSongs = contentState.customSongs.contains { $0.id == songID }
            if isJustMe { return inCustomSongs ? .groupSong : .thisPhone }
            return mayChangeGroupSong(song) && inCustomSongs ? .groupSong : .notOffered
        }
    }

    /// A leader changes a group's songs for everyone, except the starter songs, which stay as charted, and the licensed catalog's,
    /// which stay as licensed.
    func mayChangeGroupSong(_ song: Song) -> Bool { isLeader && !song.starter && !song.isCatalog && !isParkedSong(song.id) }

    /// Save for team, from a chart, the drummer's panel or Tools: writes where `tempoTarget` says, and does nothing when it offers nothing.
    func saveTeamTempo(_ bpm: Int, for songID: String, from place: TempoPlace) {
        if inEndedGroup(ofSong: songID, { $0.saveTeamTempo(bpm, for: songID, from: place) }) != nil { return }
        switch tempoTarget(for: songID, from: place) {
        case .date: writeDateTempo(bpm, for: songID, on: place.dateID ?? nextDate.id)
        case .groupSong, .ownSong, .thisPhone: writeSongTempo(bpm, for: songID)
        case .notOffered: break
        }
    }

    /// The tempo for a date's lineup, leaving the song's own tempo alone (PRD 6.1 D: "a drummer's saved tempo change for one lineup does not
    /// change the song's master tempo"). This phone's copy of the date takes it, for the chart and stage view, and only the tempo goes to the
    /// server, from a leader too: a setlist sent along would replace the server's with this phone's, and take off a song another leader
    /// added since this phone last asked. The setlist's phase stays as it is.
    private func writeDateTempo(_ bpm: Int, for songID: String, on dateID: String) {
        let serviceID = state.currentServiceID(dateID)
        var current = lineup(for: serviceID)
        guard let i = current.entries.firstIndex(where: { $0.songID == songID }) else { return }
        current.entries[i].bpm = bpm
        update(songID) { $0.practiceBpm = nil }
        mutate { state in
            var lineups = state.lineups ?? [:]
            lineups[serviceID] = current
            state.lineups = lineups
        }
        if isSynced { enqueue(.tempo(serviceID, songID)) }
    }

    /// The song's own tempo. A song of the person's own is saved as any edit of it is, with the time its own-song sync sends; a group song is
    /// queued for the group; a starter song for a Just me player stays on this phone.
    private func writeSongTempo(_ bpm: Int, for songID: String) {
        let i = state.customSongs.firstIndex { $0.id == songID }
        let own = i.map { state.customSongs[$0].own == true } ?? false
        mutate { state in
            if let i {
                state.customSongs[i].bpm = bpm
                if own { state.customSongs[i].changedAt = Self.now() }
            } else {
                state.teamBpm[songID] = bpm
            }
        }
        update(songID) { $0.practiceBpm = nil }
        if i != nil, !own { enqueue(.song(songID)) }
    }
}
