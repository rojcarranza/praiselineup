import Domain
import Foundation

extension Store {
    /// What Today's practice works toward on the first tab. A person in several groups practises for Lineup's next date in any group whose songs this device knows; one
    /// group practises for its next date; a band with nothing planned and a Just me player practise the songs they marked Learning, else
    /// their own setlist. nil when there is nothing to practise from: no date with songs, no song marked Learning and an empty setlist.
    func practiceTarget(now: Date = PLClock.now) -> PracticeTarget? {
        if hasSeveralGroups {
            // A parked group this device never opened knows only how many songs its date has, so the card practises for the next
            // date whose songs it knows.
            if let target = lineupDates(now: now).lazy.compactMap(practiceTarget(for:)).first { return target }
        } else if !isJustMe && (!words.isBand || hasPlannedDate) {
            let service = nextDate
            let songs = lineup
            if !songs.isEmpty {
                return PracticeTarget(
                    source: .date(group: contentState.account?.church?.id, id: service.id, date: service.date),
                    songs: songs.filter { !isReady($0.id) }, total: songs.count)
            }
        }
        let learning = songs.filter { prefs($0.id).progress == .learning }
        if !learning.isEmpty { return PracticeTarget(source: .learning, songs: learning, total: learning.count) }
        let own = setlistSongs
        return own.isEmpty ? nil : PracticeTarget(source: .setlist, songs: own, total: own.count)
    }

    /// Lineup's next date: the open group's from its own rows, a parked group's from the rows kept for it.
    private func practiceTarget(for next: LineupDate) -> PracticeTarget? {
        let id = next.date.id
        let source = PracticeTarget.Source.date(group: next.group.id, id: id, date: next.date.date)
        if next.group.isOpen {
            let songs = lineupSongs(for: id)
            return songs.isEmpty ? nil : PracticeTarget(source: source, songs: songs.filter { !isReady($0.id, on: id) }, total: songs.count)
        }
        guard let parked = contentState.visibleParked[next.group.id.uuidString] else { return nil }
        let ids = parked.rows.lineups?[id]?.songIDs ?? []
        let songs = ids.compactMap { song in parked.songs.first { $0.id == song } ?? self.song(song) }
        guard !songs.isEmpty else { return nil }
        let marks = parked.rows.readyMarks
        return PracticeTarget(source: source, songs: songs.filter { !marks.isReady($0.id, on: id) }, total: songs.count)
    }
}
