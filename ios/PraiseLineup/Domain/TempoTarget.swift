import Foundation

/// Where a drummer's "Save for team" opens from: a chart or Tools in the Library, or a chart opened from a date's setlist.
enum TempoPlace: Equatable {
    case library
    /// This Sunday's lineup, whichever date that is now: its chart, and Tools' click.
    case thisSunday
    /// Another date's lineup, a chart opened from that date's page.
    case date(String)
}

/// Where "Save for team" writes the tempo, which is also whether it is offered at all. One value per song and place, answered by
/// `ChurchStore.tempoTarget(for:from:)`; `ChurchStore.saveTeamTempo(_:for:from:)` is the only writer and moves by it (PLS-492, Team tempo).
enum TempoTarget: Equatable {
    /// The lineup of the date the chart was opened from: the date's tempo, sent as a tempo change. A member may save it too.
    case date
    /// A group song a leader (or a Just me player) changes: the song's own tempo, sent to the group.
    case groupSong
    /// A song of the person's own: saved as any edit of it is, never sent to a group (PLS-487).
    case ownSong
    /// A starter song for a Just me player: the tempo stays on this phone, since nobody else plays it.
    case thisPhone
    /// Nothing to save for the team: a member on a group song, a starter song in a group (as Edit chart does for starter songs),
    /// a parked group's song, a song that left the date's lineup, or a date that has passed.
    case notOffered

    var isOffered: Bool { self != .notOffered }
}

extension ChurchStore {
    /// Whether the song is on this Sunday's lineup, which is what makes a chart opened from there a date's chart.
    func isOnThisSunday(_ songID: String) -> Bool { isOnLineup(songID, of: thisSunday.id) }

    /// Whether the song is on a date's lineup, which makes a chart opened from that date's page the date's chart.
    func isOnLineup(_ songID: String, of dateID: String) -> Bool { lineup(for: dateID).contains(songID) }

    /// The one rule for Save for team. Edit chart shares its half: who changes a group song's own values (`mayChangeGroupSong`).
    func tempoTarget(for songID: String, from place: TempoPlace) -> TempoTarget {
        switch place {
        case .thisSunday:
            return tempoTarget(for: songID, from: .date(thisSunday.id))
        case .date(let id):
            // A date that has passed is read-only, as its page is.
            return service(id) != nil && isOnLineup(songID, of: id) ? .date : .notOffered
        case .library:
            guard let song = song(songID), !isParkedSong(songID) else { return .notOffered }
            if song.own == true { return .ownSong }
            let inCustomSongs = state.customSongs.contains { $0.id == songID }
            if isJustMe { return inCustomSongs ? .groupSong : .thisPhone }
            return mayChangeGroupSong(song) && inCustomSongs ? .groupSong : .notOffered
        }
    }

    /// A leader changes a group's songs for everyone, except the starter songs, which stay as charted, and the licensed catalog's,
    /// which stay as licensed.
    func mayChangeGroupSong(_ song: Song) -> Bool { isLeader && !song.starter && !song.isCatalog && !isParkedSong(song.id) }

    /// Save for team, from a chart, the drummer's panel or Tools: writes where `tempoTarget` says, and does nothing when it offers nothing.
    func saveTeamTempo(_ bpm: Int, for songID: String, from place: TempoPlace) {
        switch tempoTarget(for: songID, from: place) {
        case .date: writeDateTempo(bpm, for: songID, on: place.dateID ?? thisSunday.id)
        case .groupSong, .ownSong, .thisPhone: writeSongTempo(bpm, for: songID)
        case .notOffered: break
        }
    }

    /// The tempo for a date's lineup, leaving the song's own tempo alone (PRD 6.1 D: "a drummer's saved tempo change for one lineup does not
    /// change the song's master tempo"). A leader saves the setlist as well. A member may not (the server refuses a date or lineup save from anyone
    /// but a leader), so their own copy takes the tempo, for their chart and stage view, and only the tempo goes to the server, which the team may save.
    private func writeDateTempo(_ bpm: Int, for songID: String, on dateID: String) {
        let serviceID = state.currentServiceID(dateID)
        var current = lineup(for: serviceID)
        guard let i = current.entries.firstIndex(where: { $0.songID == songID }) else { return }
        current.entries[i].bpm = bpm == song(songID)?.bpm ? nil : bpm
        update(songID) { $0.practiceBpm = nil }
        if isLeader {
            saveLineup(current, for: serviceID, tweak: true)
        } else {
            mutate { state in
                var lineups = state.lineups ?? [:]
                lineups[serviceID] = current
                state.lineups = lineups
            }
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

extension TempoPlace {
    /// The date a place names; nil for the Library and for This Sunday, which is whichever date that is now.
    fileprivate var dateID: String? { if case .date(let id) = self { id } else { nil } }
}
