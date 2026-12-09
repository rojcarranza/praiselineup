import Foundation

/// Today's practice (PRD 6.2): the first tab's small card with one or two songs to practise today, spread over the days before the next date,
/// and this week's practice days against the person's own weekly goal. It sits behind a feature switch (TECH-SPEC section 13) that stays
/// off until the owner turns it on; while it is off the card, the practice log and the reminder are all absent.
enum TodaysPractice {
    /// The feature switch, read through `AppStatusModel.isEnabled` with the default `fallback: false`.
    static let switchKey = "practice-today"

    /// Release builds: set to true in the release that shows signed-out people the card. They have no server switch to read, so they follow
    /// this one (TECH-SPEC section 13). Debug builds turn it on for one run with `-plTodaysPractice`.
    static let releaseEnabled = true

    #if DEBUG
        nonisolated(unsafe) static var forced = CommandLine.arguments.contains("-plTodaysPractice")
        /// A Debug launch with `-plTodaysPracticeOff` turns it off whatever the build-time switch says, for the tests of the switch-off look now that
        /// signed-out people have it on.
        nonisolated(unsafe) static var forcedOff = CommandLine.arguments.contains("-plTodaysPracticeOff")
    #else
        static let forced = false
        static let forcedOff = false
    #endif

    static func isOn(signedIn: Bool, serverSwitch: () -> Bool) -> Bool {
        if forcedOff { return false }
        if forced { return true }
        return signedIn ? serverSwitch() : releaseEnabled
    }

    /// Three days a week unless the person sets another goal: a goal most players keep, below the daily practice a streak would ask for.
    static let defaultGoal = 3
    static let goalRange = 1...7
    /// Today's songs are never more than two: the card is a small start, not a plan for the whole set.
    static let mostSongs = 2

    /// The songs to practise today, from `candidates` in the order they are played: enough to reach every one of them in the `daysLeft`
    /// days before the date (at least one, at most `mostSongs`), the ones played longest ago first and a song never played before
    /// any played one. Only days before today count, so a song practised today stays on the card for the rest of the day.
    static func songs(from candidates: [String], daysLeft: Int, log: PracticeLog, today: PracticeDay) -> [String] {
        guard !candidates.isEmpty else { return [] }
        let days = max(daysLeft, 1)
        let count = min(max((candidates.count + days - 1) / days, 1), mostSongs, candidates.count)
        let last = Dictionary(candidates.map { ($0, log.lastPractised($0, before: today)?.key ?? "") }, uniquingKeysWith: { a, _ in a })
        let ranked = candidates.enumerated().sorted { a, b in
            let la = last[a.element] ?? ""
            let lb = last[b.element] ?? ""
            return la != lb ? la < lb : a.offset < b.offset
        }
        var picked: [String] = []
        for (_, id) in ranked where !picked.contains(id) && picked.count < count { picked.append(id) }
        return picked
    }

    /// The days left to practise before a date on `dateDay`: today up to the day before it, and today alone on the day itself.
    static func daysLeft(today: PracticeDay, dateDay: PracticeDay) -> Int { max(today.days(to: dateDay), 1) }

    /// The days of the week holding `today`, starting on the first weekday of the person's region (Monday in most of Europe, Sunday in the US).
    static func week(of today: PracticeDay, firstWeekday: Int = Calendar.current.firstWeekday) -> [PracticeDay] {
        let weekday = PracticeDay.gregorian(.current).component(.weekday, from: today.noon())
        let start = today.adding(days: -((weekday - firstWeekday + 7) % 7))
        return (0..<7).map { start.adding(days: $0) }
    }

    /// How many days of `week` hold practice.
    static func practisedDays(in week: [PracticeDay], log: PracticeLog) -> Int { week.filter(log.isPractiseDay).count }
}

/// What the card practises toward: the next date's songs not yet marked Ready, or, with no date coming, the songs the person marked Learning,
/// else their own setlist.
struct PracticeTarget: Equatable {
    enum Source: Equatable {
        /// The next date: its group, its id (a song opens as that date's setlist plays it) and when it is.
        case date(group: UUID?, id: String, date: Date)
        /// No date: the songs this person marked Learning (song progress marks).
        case learning
        /// No date and no song marked Learning: this person's own setlist.
        case setlist
    }

    var source: Source
    /// The songs still to practise, in the order they are played.
    var songs: [Song]
    /// The date's whole setlist, to say when every song is ready.
    var total: Int

    var dateID: String? { if case .date(_, let id, _) = source { id } else { nil } }
}

extension ChurchStore {
    /// Whether Today's practice is on for this person (`TodaysPractice.isOn`); the app sets `practiceTodaySwitch` at launch.
    var practiceTodayOn: Bool { practiceTodaySwitch() }

    /// What Today's practice works toward on the first tab. A person in several groups practises for Lineup's next date in any group whose songs this device knows; one
    /// group practises for its next date; a band with nothing planned and a Just me player practise the songs they marked Learning, else
    /// their own setlist. nil when there is nothing to practise from: no date with songs, no song marked Learning and an empty setlist.
    func practiceTarget(now: Date = PLClock.now) -> PracticeTarget? {
        if hasSeveralGroups {
            // A parked group this device never opened knows only how many songs its date has, so the card practises for the next
            // date whose songs it knows.
            if let target = lineupDates(now: now).lazy.compactMap(practiceTarget(for:)).first { return target }
        } else if !isJustMe && (!words.isBand || hasPlannedDate) {
            let service = thisSunday
            let songs = lineup
            if !songs.isEmpty {
                return PracticeTarget(
                    source: .date(group: state.account?.church?.id, id: service.id, date: service.date),
                    songs: songs.filter { !isReady($0.id) }, total: songs.count)
            }
        }
        let learning = songProgressOn ? songs.filter { prefs($0.id).progress == .learning } : []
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
        guard let parked = state.visibleParked[next.group.id.uuidString] else { return nil }
        let ids = parked.rows.lineups?[id]?.songIDs ?? []
        let songs = ids.compactMap { song in parked.songs.first { $0.id == song } ?? self.song(song) }
        guard !songs.isEmpty else { return nil }
        let marks = parked.rows.readyMarks ?? ReadyMarks()
        return PracticeTarget(source: source, songs: songs.filter { !marks.isReady($0.id, on: id) }, total: songs.count)
    }
}
