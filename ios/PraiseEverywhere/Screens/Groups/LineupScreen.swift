import SwiftUI

/// Where Lineup's stack goes: the group a tapped date belongs to, opened on its own first page.
enum LineupRoute: Hashable { case group }

/// The first tab for a person in two or more groups (PRD 7.3 screen 27): every group's coming dates in one list.
struct LineupTab: View {
    var onStage: () -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            LineupScreen(onOpen: { id in
                store.open(group: id)
                path.append(LineupRoute.group)
                Task { await account.refresh() }
            }, onStage: onStage)
            .toolbar {
                if sizeClass == .compact {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink(value: SettingsRoute.root) { ToolbarAvatar(name: store.me.name) }
                            .accessibilityLabel("Settings, \(store.me.name)")
                    }
                }
            }
            .navigationDestination(for: LineupRoute.self) { _ in SundayScreen(onOpen: { path.append($0) }, onStage: onStage) }
            .navigationDestination(for: SundayRoute.self) { route in
                switch route {
                case .song(let id): SongScreen(songID: id, inLineup: true)
                case .schedule: ScheduleScreen()
                case .lineupEditor: LineupEditorScreen()
                }
            }
            .navigationDestination(for: LibraryRoute.self) { route in
                if case .songEditor(let id) = route { SongEditorScreen(songID: id) }
            }
            .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
        }
    }
}

/// Lineup: the next date in any group as a large card, then every group's dates soonest first, each tagged with its group's kind.
struct LineupScreen: View {
    var onOpen: (UUID) -> Void
    var onStage: () -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(SyncEngine.self) private var sync

    var body: some View {
        let dates = store.lineupDates()
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                Text("This week").peText(.overline, color: PEColor.accent)
                if let next = dates.first {
                    nextCard(next)
                    PEListGroup(header: "Coming up", inset: false) {
                        ForEach(Array(dates.enumerated()), id: \.element.id) { index, date in
                            LineupDateRow(date: date, highlight: index == 0) { onOpen(date.group.id) }
                        }
                    }
                } else {
                    PECard(variant: .tint) {
                        Text("Nothing is planned in any of your groups yet. A leader plans a date in the group's Schedule.").peText(.body)
                    }
                    .accessibilityIdentifier("lineup-empty")
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .peScreenBackground()
        .refreshable { await sync.syncNow() }
        .navigationTitle("Lineup")
    }

    private func nextCard(_ next: LineupDate) -> some View {
        let service = Service(id: next.date.id, date: next.date.date)
        return PECard(padding: 18) {
            VStack(alignment: .leading, spacing: PESpace.s5) {
                Text("\(service.longDate) · \(service.time) · \(next.group.church.kind == .band ? "Gig" : "Church")").peText(.overline, color: PEColor.accent)
                HStack(spacing: PESpace.s4) {
                    PEGroupMark(look: store.look(of: next.group.id), size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.group.church.name).peText(.headline)
                        Text(next.date.myPart.map { "You're on \($0.lowercased())" } ?? "Not serving this time").peText(.subhead, color: PEColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                PEButton(title: "Start stage mode", size: .lg, icon: "play", full: true) {
                    store.open(group: next.group.id)
                    onStage()
                }
                .accessibilityIdentifier("lineup-stage")
            }
        }
    }
}

/// One date: weekday and day, what it is, the group and my part, and a tag with the group's kind.
struct LineupDateRow: View {
    let date: LineupDate
    var highlight = false
    var action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let look = store.look(of: date.group.id)
        let service = Service(id: date.date.id, date: date.date.date)
        let weekday = date.date.date.formatted(.dateTime.weekday(.abbreviated)).uppercased()
        let day = date.date.date.formatted(.dateTime.day())
        Button(action: action) {
            HStack(spacing: PESpace.s5) {
                VStack(spacing: 0) {
                    Text(weekday).font(PEFont.sans(600, 11, relativeTo: .caption2))
                    Text(day).font(PEFont.sans(700, 20, relativeTo: .title3))
                }
                .foregroundStyle(highlight ? look.color.glyph : look.color.text)
                .frame(width: 48, height: 52)
                .background(highlight ? look.color.solid : look.color.soft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    let titleLine = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: PESpace.s3)) : AnyLayout(HStackLayout(spacing: PESpace.s3))
                    titleLine {
                        Text(date.title).peText(.headline)
                        PEGroupTag(look: look, name: date.group.church.name)
                    }
                    Text("\(date.subtitle) · \(service.time)").peText(.subhead, color: PEColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PEIcon(name: "chevron-right", size: 18, color: PEColor.textTertiary)
            }
            .padding(.horizontal, PESpace.s6).padding(.vertical, PESpace.s4)
            .frame(minHeight: PELayout.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PERowPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(service.longDate), \(date.title), \(date.kindTag), \(date.subtitle)")
        .accessibilityIdentifier("lineup-date-\(date.id)")
    }
}
