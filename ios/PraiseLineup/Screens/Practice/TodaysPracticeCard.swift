import SwiftUI

/// Today's practice (PRD 6.2, design TodaysPractice): one or two songs to practise today and this week's practice days against the person's
/// own goal, on the first tab under the next date. Progress only: days are counted, never scored, and a week short of the goal shows the
/// count and nothing else (PRD 7.1). Draws nothing while the feature's switch is off or there is nothing to practise from.
struct TodaysPracticeCard: View {
    /// Opens a song's page from the target: the date's id when the songs come from a date, nil for the person's own setlist.
    var onOpen: (Song, PracticeTarget) -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(PracticeModel.self) private var practice
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if store.practiceTodayOn, let target = store.practiceTarget() {
            card(target)
        }
    }

    private func card(_ target: PracticeTarget) -> some View {
        let today = PracticeDay(PLClock.now)
        let songs = todaysSongs(target, today: today)
        return PLCard(padding: 18) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                VStack(alignment: .leading, spacing: 2) {
                    // Chosen by the text size, not ViewThatFits: the accessibility audit reads text inside ViewThatFits as not following the text
                    // size. From the accessibility sizes the title takes the whole width and the goal stands under it.
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 0) {
                            title
                            goalMenu.fixedSize()
                        }
                    } else {
                        HStack(spacing: PLSpace.s4) {
                            title.frame(maxWidth: .infinity, alignment: .leading)
                            goalMenu.fixedSize()
                        }
                    }
                    Text(subtitle(target)).plText(.subhead, color: PLColor.textSecondary).accessibilityIdentifier("todays-practice-source")
                }
                if !songs.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                            if index > 0 { Rectangle().fill(PLColor.separator).frame(height: 1) }
                            songRow(song, played: practice.log.practised(song.id, on: today)) { onOpen(song, target) }
                        }
                    }
                }
                Rectangle().fill(PLColor.separator).frame(height: 1)
                week(today: today)
            }
        }
        // A container, so its rows keep their own names and identifiers.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("todays-practice")
    }

    private var title: some View {
        PLWholeWords(String(localized: "Today's practice")).plText(.headline).accessibilityAddTraits(.isHeader)
    }

    private func todaysSongs(_ target: PracticeTarget, today: PracticeDay) -> [Song] {
        let days: Int
        if case .date(_, _, let date) = target.source {
            days = TodaysPractice.daysLeft(today: today, dateDay: PracticeDay(date))
        } else {
            days = 7
        }
        let ids = TodaysPractice.songs(from: target.songs.map(\.id), daysLeft: days, log: practice.log, today: today)
        return ids.compactMap { id in target.songs.first { $0.id == id } }
    }

    private func subtitle(_ target: PracticeTarget) -> String {
        switch target.source {
        case .learning: return String(localized: "Songs you're learning")
        case .setlist: return String(localized: "From your setlist")
        case .date(_, _, let date):
            let day = Service(id: "", date: date).shortDate
            if target.songs.isEmpty { return String(localized: "Every song for \(day) is ready.") }
            return String(localized: "\(target.songs.count) songs to go before \(day)")
        }
    }

    // MARK: Songs

    private func songRow(_ song: Song, played: Bool, action: @escaping () -> Void) -> some View {
        let details = [song.artist, song.key, song.bpm > 0 ? "\(song.bpm) BPM" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        // From the accessibility sizes Played stands under the details, so they keep the row's width instead of one word to a line.
        let stacked = typeSize.isAccessibilitySize
        return Button(action: action) {
            HStack(spacing: PLSpace.s5) {
                ZStack {
                    Circle().fill(PLColor.accentSoft)
                    PLIcon(name: "play", size: 14, color: PLColor.accentSoftText)
                }
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    PLWholeWords(song.title).plText(.headline)
                    if !details.isEmpty { PLWholeWords(details).plText(.subhead, color: PLColor.textSecondary) }
                    if played && stacked { playedChip.padding(.top, 2) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if played {
                    if !stacked { playedChip }
                } else {
                    PLIcon(name: "chevron-right", size: 14, color: PLColor.textTertiary).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the song")
        .accessibilityIdentifier("todays-practice-song-\(song.id)")
    }

    private var playedChip: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().fill(PLColor.ready)
                PLIcon(name: "check", size: 12, color: .white)
            }
            .frame(width: 22, height: 22)
            Text("Played").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
        }
        .fixedSize()
    }

    // MARK: The week

    private var goalMenu: some View {
        Menu {
            Picker("Weekly goal", selection: Binding(get: { practice.weeklyGoal }, set: { practice.setWeeklyGoal($0) })) {
                ForEach(TodaysPractice.goalRange, id: \.self) { goal in
                    Text(goal == 7 ? String(localized: "Every day") : String(localized: "\(goal) days a week")).tag(goal)
                }
            }
        } label: {
            Text("Goal: \(practice.weeklyGoal) days").font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
                .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .accessibilityLabel("Weekly goal, \(practice.weeklyGoal) days")
        .accessibilityIdentifier("practice-goal")
    }

    private func week(today: PracticeDay) -> some View {
        let days = TodaysPractice.week(of: today)
        let practised = TodaysPractice.practisedDays(in: days, log: practice.log)
        let letters = Self.weekdayLetters
        return VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("\(practised) of \(practice.weeklyGoal) days this week").plText(.subhead, color: PLColor.textSecondary)
                .accessibilityIdentifier("practice-week-count")
            HStack(spacing: PLSpace.s4) {
                ForEach(days, id: \.self) { day in
                    let on = practice.log.isPractiseDay(day)
                    let weekday = PracticeDay.gregorian(.current).component(.weekday, from: day.noon())
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(on ? PLColor.accent : PLColor.surfaceSunken)
                            if day == today && !on { Circle().strokeBorder(PLColor.accent, lineWidth: 2) }
                            if on { PLIcon(name: "check", size: 12, color: PLColor.textOnAccent) }
                        }
                        .frame(width: 28, height: 28)
                        // Scaled from caption, not caption2: caption2 holds 11 pt from extra small to large, and the Dynamic Type audit
                        // reads that as text that does not follow the text size (PLText.caption2 does the same).
                        Text(letters[weekday - 1]).font(PLFont.sans(600, 11, relativeTo: .caption)).foregroundStyle(PLColor.textSecondary)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("practice-week")
    }

    /// The weekday's first letter in the phone's language, Sunday first as `Calendar.weekday` counts.
    private static var weekdayLetters: [String] {
        let formatter = DateFormatter()
        formatter.locale = Service.displayLocale
        return formatter.veryShortStandaloneWeekdaySymbols ?? ["S", "M", "T", "W", "T", "F", "S"]
    }
}
