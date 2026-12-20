import SwiftUI

/// Where Lineup's stack goes: the page of the date a person tapped, in the group it belongs to (PRD 7.3 screen 28).
enum LineupRoute: Hashable {
    case date(String)
    case earlier
    case event(String)
}

/// The first tab for a person in two or more groups (PRD 7.3 screen 27): every group's coming dates in one list.
struct LineupTab: View {
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(PushModel.self) private var push
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var path = NavigationPath()

    private func openEvent(_ item: LineupEvent) {
        store.open(group: item.group.id)
        path.append(LineupRoute.event(item.event.id))
        Task { await account.refresh() }
    }

    private func open(_ date: LineupDate) {
        store.open(group: date.group.id)
        path.append(LineupRoute.date(date.date.id))
        Task { await account.refresh() }
    }

    var body: some View {
        NavigationStack(path: $path) {
            LineupScreen(onOpen: open, onOpenEvent: openEvent, onAll: { path.append(LineupRoute.earlier) }, onRoute: { path.append($0) })
                .toolbar {
                    if sizeClass == .compact {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink(value: SettingsRoute.root) { ToolbarAvatar(name: store.me.name) }
                                .accessibilityLabel("Settings, \(store.me.name)")
                        }
                    }
                }
                .navigationDestination(for: LineupRoute.self) { route in
                    switch route {
                    case .date(let id): DatePageScreen(serviceID: id)
                    case .earlier: EarlierDatesScreen(onOpen: open)
                    case .event(let id): ChurchEventScreen(eventID: id)
                    }
                }
                .navigationDestination(for: SundayRoute.self) { route in
                    switch route {
                    case .song(let id, let setlist): SongScreen(songID: id, setlist: setlist)
                    case .schedule: ScheduleScreen()
                    case .lineupEditor: LineupEditorScreen()
                    case .date(let id): DatePageScreen(serviceID: id)
                    case .event(let id): ChurchEventScreen(eventID: id)
                    }
                }
                .navigationDestination(for: LibraryRoute.self) { route in
                    if case .songEditor(let id) = route { SongEditorScreen(songID: id) }
                }
                .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
        }
        // A tapped "Schedule changed" push opens that date's page, as a tap on its row does; the root view opened its group.
        .onChange(of: push.page, initial: true) { _, page in
            switch page {
            case .date(let id):
                push.page = nil
                path = NavigationPath([LineupRoute.date(id)])
            case .event(let id):
                push.page = nil
                path = NavigationPath([LineupRoute.event(id)])
            default: return
            }
        }
    }
}

/// Lineup: the next date in any group as a large card, then every group's dates soonest first, each tagged with its group's kind.
struct LineupScreen: View {
    var onOpen: (LineupDate) -> Void
    /// A church event's row: opens its church, then the event's page.
    var onOpenEvent: (LineupEvent) -> Void = { _ in }
    var onAll: () -> Void = {}
    /// A Getting started step's page, pushed over Lineup.
    var onRoute: (SundayRoute) -> Void = { _ in }

    @Environment(\.startStage) private var startStage
    @Environment(ChurchStore.self) private var store
    @Environment(SyncEngine.self) private var sync

    var body: some View {
        let dates = store.lineupDates()
        let items = LineupItem.merged(dates: dates, events: store.lineupEvents())
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                AppStatusBanners()
                if store.showsGroupGuide { GroupGettingStartedCard(onRoute: onRoute, onStage: { startStage(nil) }) }
                Text("This week").plText(.overline, color: PLColor.accent)
                if !items.isEmpty {
                    if let next = dates.first { nextCard(next) }
                    TodaysPracticeCard(onOpen: openPractice)
                    PLListGroup(header: "Coming up", inset: false) {
                        ForEach(items) { item in
                            switch item {
                            case .date(let date): LineupDateRow(date: date, highlight: date.id == dates.first?.id) { onOpen(date) }
                            case .event(let event): LineupEventRow(item: event) { onOpenEvent(event) }
                            }
                        }
                    }
                } else {
                    PLCard(variant: .tint) {
                        Text("Nothing is planned in any of your groups yet. A leader plans a date in the group's Schedule.").plText(.body)
                    }
                    .accessibilityIdentifier("lineup-empty")
                    TodaysPracticeCard(onOpen: openPractice)
                }
                EarlierDatesBlock(onOpen: onOpen, onAll: onAll)
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .plScreenBackground()
        .plRefreshable { await sync.syncNow() }
        .navigationTitle("Lineup")
    }

    /// A song of Today's practice opens in its date's group, as that date's setlist plays it.
    private func openPractice(_ song: Song, _ target: PracticeTarget) {
        guard case .date(let group, let id, _) = target.source else {
            onRoute(.song(song.id))
            return
        }
        if let group { store.open(group: group) }
        onRoute(.song(song.id, from: .date(id)))
    }

    private func nextCard(_ next: LineupDate) -> some View {
        let service = Service(id: next.date.id, date: next.date.date)
        return PLCard(padding: 18) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                Text("\(service.longDate) · \(service.time) · \(next.kind.title)").plText(.overline, color: PLColor.accent)
                HStack(spacing: PLSpace.s4) {
                    PLGroupMark(look: store.look(of: next.group.id), size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.group.church.name).plText(.headline)
                        Text(
                            next.date.myPart.map { String(localized: "You're on \(plRoleText($0).lowercased())") } ?? String(localized: "Not serving this time")
                        ).plText(.subhead, color: PLColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let progress = next.progress {
                    HStack(spacing: PLSpace.s4) {
                        PLProgressRing(value: progress.ready, total: progress.songs, size: 40, label: songsReadyText(progress.ready, of: progress.songs))
                        Text(progress.ready == progress.songs ? allSongsReadyText(progress.songs) : songsReadyText(progress.ready, of: progress.songs)).plText(
                            .subhead, color: PLColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("lineup-progress")
                }
                PLButton(title: "Start stage mode", size: .lg, icon: "play", full: true) {
                    store.open(group: next.group.id)
                    startStage(next.date.id)
                }
                .accessibilityIdentifier("lineup-stage")
            }
        }
    }
}

/// What Coming up lists: a group's date or a church's event (PLS-309), soonest first; on a tie the date comes first.
enum LineupItem: Identifiable {
    case date(LineupDate)
    case event(LineupEvent)
    var id: String {
        switch self {
        case .date(let d): "date-\(d.id)"
        case .event(let e): "event-\(e.id)"
        }
    }
    var start: Date {
        switch self {
        case .date(let d): d.date.date
        case .event(let e): e.event.startsAt
        }
    }

    static func merged(dates: [LineupDate], events: [LineupEvent]) -> [LineupItem] {
        let all = dates.map(LineupItem.date) + events.map(LineupItem.event)
        return all.enumerated().sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }.map(\.element)
    }
}

/// One date: weekday and day, what it is, the group and my part, and a tag with the group's kind.
struct LineupDateRow: View {
    let date: LineupDate
    var highlight = false
    /// A date before today: the line under the title says how many songs it had, and the row reads as a past date.
    var earlier = false
    var action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let look = store.look(of: date.group.id)
        let service = Service(id: date.date.id, date: date.date.date)
        let weekday = date.date.date.formatted(.dateTime.weekday(.abbreviated)).uppercased()
        let day = date.date.date.formatted(.dateTime.day())
        Button(action: action) {
            HStack(spacing: PLSpace.s5) {
                VStack(spacing: 0) {
                    Text(weekday).font(PLFont.sans(600, 11, relativeTo: .caption2))
                    Text(day).font(PLFont.sans(700, 20, relativeTo: .title3))
                }
                .foregroundStyle(highlight ? look.color.glyph : look.color.text)
                .frame(width: 48, height: 52)
                .background(highlight ? look.color.solid : look.color.soft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    let tagName = store.tagName(of: date.group.id)
                    let displayTagName = tagName.isEmpty ? date.group.church.name : tagName
                    let titleLine =
                        typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: PLSpace.s3)) : AnyLayout(HStackLayout(spacing: PLSpace.s3))
                    titleLine {
                        Text(date.title).plText(.headline)
                        PLGroupTag(look: look, name: displayTagName, spoken: date.group.church.name)
                    }
                    Text("\(earlier ? date.earlierSubtitle : date.subtitle) · \(service.time)").plText(.subhead, color: PLColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PLIcon(name: "chevron-right", size: 18, color: PLColor.textTertiary)
            }
            .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4)
            .frame(minHeight: PLLayout.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PLRowPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(service.longDate), \(date.title), \(date.kindTag), \(earlier ? date.earlierSubtitle : date.subtitle)")
        .accessibilityIdentifier("\(earlier ? "earlier-date" : "lineup-date")-\(date.id)")
    }
}
