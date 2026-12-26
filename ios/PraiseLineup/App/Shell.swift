import Domain
import SwiftUI

struct PhoneShell: View {
    @Environment(Store.self) private var store
    @Environment(ImportRunHost.self) private var imports
    @Environment(PushModel.self) private var push
    @Environment(LeaveGate.self) private var gate
    @Binding var section: AppSection
    @Binding var libraryPath: [LibraryRoute]
    /// Songs, the schedule and Settings (behind the avatar) all push on the Sunday stack. The root view holds it, so it survives a swap to the iPad shell.
    @Binding var sundayNav: NavigationPath
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    /// Whether Tools shows the Metronome or the Tuner, and the metronome's song and side (`ToolsScreen`), kept for as long as this shell shows.
    @State private var toolSegment = LaunchRoute.current.toolSegment ?? .metronome
    @State private var walk = MetronomeWalk()

    var body: some View {
        TabView(selection: $section.timed()) {
            ForEach(AppSection.tabs) { s in
                Tab(s.title(store), systemImage: PLIcon.symbols[s.icon] ?? s.icon, value: s) {
                    Group {
                        if s == .library {
                            NavigationStack(path: $libraryPath) {
                                LibraryScreen { route in gate.request { libraryPath.append(route) } }.equatable()
                                    .navigationDestination(for: LibraryRoute.self) { route in
                                        switch route {
                                        case .song(let id): SongScreen(songID: id)
                                        case .combine: CombineScreen(onSaved: { libraryPath = [.song($0.id)] })
                                        case .importReview(let review, let target):
                                            ImportReviewScreen(review: review, target: target, onSaved: { _ in libraryPath = [] })
                                        case .songEditor(let id): SongEditorScreen(songID: id, onSaved: { libraryPath = [.song($0.id)] })
                                        case .pastedSong(let text): SongEditorScreen(songID: nil, pasted: text, onSaved: { libraryPath = [.song($0.id)] })
                                        }
                                    }
                            }
                        } else if s == .lineup && store.hasSeveralGroups {
                            LineupTab()
                        } else if s == .lineup && store.isJustMe {
                            NavigationStack(path: $sundayNav) {
                                PracticeScreen(
                                    onOpen: { sundayNav.append(DateRoute.song($0)) }, onStage: onStage, onGroups: onGroups, onLibrary: { section = .library }
                                )
                                .toolbar {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        NavigationLink(value: SettingsRoute.root) { ToolbarAvatar(name: store.me.name) }
                                            .accessibilityLabel("Settings, \(store.me.name)")
                                    }
                                }
                                .navigationDestination(for: DateRoute.self) { route in
                                    if case .song(let id, _) = route { SongScreen(songID: id) }
                                }
                                .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
                            }
                        } else if s == .lineup {
                            NavigationStack(path: $sundayNav) {
                                NextDateScreen(onOpen: { sundayNav.append($0) }, onStage: onStage)
                                    .toolbar {
                                        ToolbarItem(placement: .topBarTrailing) {
                                            NavigationLink(value: SettingsRoute.root) { ToolbarAvatar(name: store.me.name) }
                                                .accessibilityLabel("Settings, \(store.me.name)")
                                        }
                                    }
                                    .navigationDestination(for: DateRoute.self) { route in
                                        switch route {
                                        case .song(let id, let setlist): SongScreen(songID: id, setlist: setlist)
                                        case .schedule: ScheduleScreen()
                                        case .lineupEditor: LineupEditorScreen()
                                        case .date(let id): DatePageScreen(serviceID: id)
                                        case .event(let id): GroupEventScreen(eventID: id)
                                        }
                                    }
                                    .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
                            }
                        } else if s == .tools {
                            NavigationStack { ToolsScreen(segment: $toolSegment, walk: $walk) }
                        } else if s == .team && store.hasSeveralGroups {
                            GroupsTab(onGroups: onGroups)
                        } else if s == .team && store.isJustMe {
                            NavigationStack { JustMeGroupsScreen(onGroups: onGroups) }
                        } else if s == .team {
                            NavigationStack { TeamScreen(segment: LaunchRoute.current.teamSegment ?? .feed) }
                        } else {
                            NavigationStack { PlaceholderScreen(section: s) }
                        }
                    }
                    // The tab's content is built and on its way to the screen: this is where the switch the speed test times ends.
                    .onAppear { TabSwitchTiming.arrived(at: s) }
                }
            }
        }
        // A held import review waits above the tab bar, where every screen, pushed ones too, keeps its own bottom bar clear of it.
        .tabViewBottomAccessory(isEnabled: imports.run.heldReview) { ImportReviewBar(card: false) }
        // A tapped "Schedule changed" push opens the date over This Sunday; with several groups Lineup opens it.
        .onChange(of: push.page, initial: true) { _, page in
            guard !store.hasSeveralGroups, !store.isJustMe else { return }
            switch page {
            case .date(let id):
                push.page = nil
                sundayNav = NavigationPath([DateRoute.date(id)])
            case .event(let id):
                push.page = nil
                sundayNav = NavigationPath([DateRoute.event(id)])
            default: return
            }
        }
    }
}

struct PadShell: View {
    @Binding var section: AppSection
    @Binding var settingsPath: [SettingsRoute]
    @Binding var libraryPath: [LibraryRoute]
    /// `.song` is the chart open beside This Sunday, or beside a date page it was opened from; `.schedule` is pushed over This Sunday in its column.
    @Binding var sundayPath: [DateRoute]
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    @Environment(Store.self) private var store
    @Environment(PushModel.self) private var push
    @Environment(LeaveGate.self) private var gate
    @State private var libraryColumns: NavigationSplitViewVisibility = .all
    @State private var sundayColumns: NavigationSplitViewVisibility = .all
    @State private var portrait = false
    /// The group a sidebar row opened on the Groups section; nil shows the list of groups.
    @State private var openGroup: UUID?
    /// Whether Tools shows the Metronome or the Tuner, and the metronome's song and side (`ToolsScreen`), kept here because the detail
    /// column builds Tools again on each sidebar pick.
    @State private var toolSegment = LaunchRoute.current.toolSegment ?? .metronome
    @State private var walk = MetronomeWalk()

    /// Full screen chart hides the sidebar and the song list (design: focus).
    private func focus(_ columns: Binding<NavigationSplitViewVisibility>) -> Binding<Bool> {
        Binding(get: { columns.wrappedValue == .detailOnly }, set: { columns.wrappedValue = $0 ? .detailOnly : .all })
    }

    /// The song the open chart shows now, with the song it was opened as: a drummer's Prev and Next move the chart off the song it opened on.
    @State private var chartShows: (opened: String, shown: String)?
    /// Counts the taps that build the chart again for a song the path already holds.
    @State private var chartReopened = 0

    /// The first song in the path and the setlist it plays as, whatever the setlist now holds.
    private var openedSong: (songID: String, setlist: SongScreen.Setlist)? {
        sundayPath.lazy.compactMap { route -> (songID: String, setlist: SongScreen.Setlist)? in
            if case .song(let id, let setlist) = route { (id, setlist) } else { nil }
        }.first
    }
    /// The song the chart shows by the id it goes by now; the path may hold an id since renamed on the server.
    private func shownID(_ open: (songID: String, setlist: SongScreen.Setlist)) -> String {
        store.currentSongID(chartShows.flatMap { $0.opened == open.songID ? $0.shown : nil } ?? open.songID)
    }
    /// The chart open in the detail column and the setlist it plays as, by the song it was opened as. A song the leader took out of its
    /// setlist is no longer shown: the column goes back to "Choose a song", but while Edit chart holds unsaved changes on it the song stays,
    /// so the removal never drops that work unasked.
    private var sundaySong: (songID: String, setlist: SongScreen.Setlist)? {
        guard let open = openedSong else { return nil }
        let dateID: String
        switch open.setlist {
        case .nextDate: dateID = store.nextDate.id
        case .date(let id): dateID = store.currentServiceID(id)
        }
        let onSetlist = store.lineup(for: dateID).entries.contains { $0.songID == shownID(open) }
        return onSetlist || gate.holdsChartEdit ? open : nil
    }
    /// The chart open in the detail column by the song it shows now, for the rows that light it.
    private var shownSundaySong: (songID: String, setlist: SongScreen.Setlist)? {
        sundaySong.map { (shownID($0), $0.setlist) }
    }
    /// The open chart when it plays as This Sunday's setlist, so This Sunday lights its row; one opened from another date lights that date's.
    private var nextDateSong: String? {
        guard let shown = shownSundaySong else { return nil }
        switch shown.setlist {
        case .nextDate: return shown.songID
        case .date(let id): return store.currentServiceID(id) == store.nextDate.id ? shown.songID : nil
        }
    }
    private static func isSong(_ route: DateRoute) -> Bool { if case .song = route { true } else { false } }

    /// One song, at the front: the detail shows the first song in the path, and the page it was opened from stays in its column. Asks
    /// first when the chart there holds unsaved work. A tap on the song the chart shows does nothing; a tap on another opens it, even when
    /// the path still holds it from before a drummer's Next, which `reopened` counts so the chart is built again. What the chart showed is
    /// forgotten, since a chart that has left the setlist never reports again to replace it.
    private static func openSong(
        _ route: DateRoute, shown: (songID: String, setlist: SongScreen.Setlist)?, store: Store,
        in path: Binding<[DateRoute]>, reopened: Binding<Int>, chartShows: Binding<(opened: String, shown: String)?>,
        gate: LeaveGate
    ) {
        if case .song(let id, let setlist) = route, let shown, shown.songID == store.currentSongID(id), shown.setlist == setlist { return }
        let next = [route] + path.wrappedValue.filter { !isSong($0) }
        gate.request {
            chartShows.wrappedValue = nil
            if path.wrappedValue == next { reopened.wrappedValue += 1 } else { path.wrappedValue = next }
        }
    }

    /// A date page in the content column opens its songs in the detail column, as This Sunday does.
    private var dateSongOpener: DateSongOpener {
        DateSongOpener(shown: shownSundaySong) {
            [path = $sundayPath, reopened = $chartReopened, chartShows = $chartShows, shown = shownSundaySong, store, gate] songID, dateID in
            Self.openSong(.song(songID, from: .date(dateID)), shown: shown, store: store, in: path, reopened: reopened, chartShows: chartShows, gate: gate)
        }
    }
    /// The schedule and the lineup editor push over This Sunday in its column; the song stays in the detail column.
    private var columnPath: Binding<[DateRoute]> {
        Binding(
            get: { sundayPath.filter { !Self.isSong($0) } },
            set: { new in sundayPath = sundayPath.filter(Self.isSong) + new })
    }

    var body: some View {
        sections
            // A tapped "Schedule changed" push opens the date over This Sunday in its column; with several groups Lineup opens it.
            .onChange(of: push.page, initial: true) { _, page in
                guard !store.hasSeveralGroups, !store.isJustMe else { return }
                switch page {
                case .date(let id):
                    push.page = nil
                    sundayPath = sundayPath.filter(Self.isSong) + [.date(id)]
                case .event(let id):
                    push.page = nil
                    sundayPath = sundayPath.filter(Self.isSong) + [.event(id)]
                default: return
                }
            }
    }

    @ViewBuilder private var sections: some View {
        if section == .library {
            NavigationSplitView(columnVisibility: $libraryColumns) {
                PadSidebar(section: $section, group: $openGroup)
            } content: {
                LibraryScreen(selection: libraryPath.first.flatMap { if case .song(let id) = $0 { store.currentSongID(id) } else { nil } }) { route in
                    // A tap that would replace the detail column asks first when it holds typed work, an Edit chart session, a Combine draft or an open review.
                    guard libraryPath != [route] else { return }
                    gate.request { libraryPath = [route] }
                }
                .equatable()
                .navigationSplitViewColumnWidth(min: 320, ideal: 372)
            } detail: {
                NavigationStack {
                    Group {
                        switch libraryPath.first {
                        case .song(let id): SongScreen(songID: id, focus: focus($libraryColumns)).id(id)
                        case .combine: CombineScreen(onSaved: { libraryPath = [.song($0.id)] })
                        case .importReview(let review, let target): ImportReviewScreen(review: review, target: target, onSaved: { _ in libraryPath = [] })
                        case .songEditor(let id): SongEditorScreen(songID: id, onSaved: { libraryPath = [.song($0.id)] })
                        case .pastedSong(let text): SongEditorScreen(songID: nil, pasted: text, onSaved: { libraryPath = [.song($0.id)] }).id(text)
                        case nil:
                            // The system's description grey reads under 4.5:1 on white on iOS 27.3, so the hint takes the design's token.
                            ContentUnavailableView {
                                Label("Choose a song", systemImage: "music.note.list")
                            } description: {
                                Text("Pick a song from the list to see its chart.")
                                    .foregroundStyle(PLColor.textSecondary)
                            }
                            .plScreenBackground(PLColor.surfaceCard)
                        }
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
        } else if section == .lineup && store.hasSeveralGroups {
            NavigationSplitView {
                PadSidebar(section: $section, group: $openGroup)
            } detail: {
                LineupTab()
            }
            .navigationSplitViewStyle(.balanced)
        } else if section == .team && store.hasSeveralGroups {
            NavigationSplitView {
                PadSidebar(section: $section, group: $openGroup)
            } detail: {
                // A group row in the sidebar opens that group's Feed, Schedule and Members (PRD 6.2 L).
                if let id = openGroup, id == store.account?.church?.id {
                    NavigationStack { TeamScreen(segment: LaunchRoute.current.teamSegment ?? .feed) }.id(id)
                } else {
                    // A group opened from the list is the one the sidebar lights, as when its own row is chosen.
                    GroupsTab(onGroups: onGroups, onOpenGroup: { openGroup = $0 })
                }
            }
            .navigationSplitViewStyle(.balanced)
        } else if section == .lineup && !store.isJustMe {
            NavigationSplitView(columnVisibility: $sundayColumns) {
                PadSidebar(section: $section, group: $openGroup)
            } content: {
                NavigationStack(path: columnPath) {
                    NextDateScreen(
                        selection: nextDateSong,
                        onOpen: { route in
                            switch route {
                            case .song:
                                Self.openSong(
                                    route, shown: shownSundaySong, store: store, in: $sundayPath, reopened: $chartReopened, chartShows: $chartShows, gate: gate)
                            case .schedule, .lineupEditor, .date, .event: sundayPath.append(route)
                            }
                        }, onStage: onStage
                    )
                    .toolbar {
                        // In portrait the sidebar, and the name card in it, tucks away beside This Sunday's two columns, so
                        // the bar carries the avatar that opens Settings, as it does on iPhone.
                        if portrait {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button {
                                    gate.request { section = .settings }
                                } label: {
                                    ToolbarAvatar(name: store.me.name)
                                }
                                .accessibilityLabel("Settings, \(store.me.name)")
                            }
                        }
                    }
                    .navigationDestination(for: DateRoute.self) { route in
                        switch route {
                        case .schedule: ScheduleScreen()
                        case .lineupEditor: LineupEditorScreen()
                        case .date(let id): DatePageScreen(serviceID: id)
                        case .event(let id): GroupEventScreen(eventID: id)
                        case .song: EmptyView()
                        }
                    }
                }
                .navigationSplitViewColumnWidth(min: 320, ideal: 372)
            } detail: {
                NavigationStack {
                    Group {
                        if let shown = sundaySong {
                            SongScreen(songID: shown.songID, focus: focus($sundayColumns), setlist: shown.setlist, onShown: { chartShows = (shown.songID, $0) })
                                .id(DateRoute.song(shown.songID, from: shown.setlist)).id(chartReopened)
                        } else {
                            // The system's description grey reads under 4.5:1 on white on iOS 27.3, so the hint takes the design's token.
                            ContentUnavailableView {
                                Label("Choose a song", systemImage: "music.note.list")
                            } description: {
                                Text("Pick a song from the setlist to see its chart.")
                                    .foregroundStyle(PLColor.textSecondary)
                            }
                            .plScreenBackground(PLColor.surfaceCard)
                        }
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
            // On the split view, not the column's stack: a page the stack pushes does not see what is set on the stack, and every date page
            // here, from a route, the Schedule's Earlier list or All earlier dates, opens its songs in the chart's column.
            .environment(\.openDateSong, dateSongOpener)
            .onGeometryChange(for: Bool.self) {
                $0.size.width < $0.size.height
            } action: {
                portrait = $0
            }
            .onAppear {
                // This Sunday opens on the first song still to practise, as the design's iPad view does.
                if sundaySong == nil, let first = store.lineup.first(where: { !store.isReady($0.id) }) ?? store.lineup.first {
                    sundayPath.insert(.song(first.id), at: 0)
                }
            }
        } else {
            NavigationSplitView {
                PadSidebar(section: $section, group: $openGroup)
            } detail: {
                NavigationStack(path: section == .settings ? $settingsPath : .constant([])) {
                    Group {
                        switch section {
                        case .settings: SettingsScreen()
                        case .tools: ToolsScreen(segment: $toolSegment, walk: $walk)
                        case .team where store.isJustMe: JustMeGroupsScreen(onGroups: onGroups)
                        case .team: TeamScreen(segment: LaunchRoute.current.teamSegment ?? .feed)
                        case .lineup: PadPractice(onStage: onStage, onGroups: onGroups, onLibrary: { section = .library })
                        default: PlaceholderScreen(section: section)
                        }
                    }
                    // Inside the stack: outside it, a row's link looks for a column after the detail column, finds none and does nothing (PREB-46).
                    .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
                }
                .id(section)
            }
            .navigationSplitViewStyle(.balanced)
        }
    }
}

/// A row of the iPad sidebar: a section, or one of this person's groups when they are in two or more.
enum SidebarItem: Hashable {
    case section(AppSection)
    case group(UUID)
}

struct PadSidebar: View {
    @Binding var section: AppSection
    /// The group whose page the Groups section shows; nil when it shows the list of groups.
    @Binding var group: UUID?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(LeaveGate.self) private var gate
    /// The row a finger rests on, washed until it lifts or moves.
    @State private var pressed: SidebarItem?

    /// The group row that is open: the one the sidebar opened, as long as it is still the open group.
    private var openGroup: UUID? { section == .team && group == store.account?.church?.id ? group : nil }
    private var selected: SidebarItem { openGroup.map(SidebarItem.group) ?? .section(section) }

    /// A row that leaves a screen holding unsaved work asks first; a row for where the person already is does not.
    private func choose(_ item: SidebarItem) {
        guard item != selected else { return }
        gate.request {
            switch item {
            case .section(let s):
                group = nil
                section = s
            case .group(let id):
                store.open(group: id)
                group = id
                section = .team
                Task { await account.refresh() }
            }
        }
    }

    /// Row order: the sections, then each group by name below Groups, then Settings.
    private var items: [SidebarItem] {
        let sections = AppSection.allCases.filter { $0 != .settings }.map { SidebarItem.section($0) }
        let groups = store.hasSeveralGroups ? store.groups.map { SidebarItem.group($0.church.id) } : []
        return sections + groups + [.section(.settings)]
    }

    var body: some View {
        let current = selected
        // The getter reads the selection afresh, never `current`: the split view reads it back after a tap sets it, and only when it
        // reads a new row does it take the detail column back to its first page. A value kept from before the tap reads as no move, and
        // a Settings page left open would still be there when the person comes back to Settings.
        List(selection: Binding<SidebarItem?>(get: { selected }, set: { if let item = $0 { choose(item) } })) {
            Image(scheme == .dark ? "LogoReversed" : "Logo").resizable().scaledToFit().frame(width: 150)
                .accessibilityLabel("PraiseLineup").listRowBackground(Color.clear).listRowSeparator(.hidden).padding(.bottom, PLSpace.s4)
            ForEach(items, id: \.self) { item in
                rowLabel(item, selected: current)
                    .tag(item).frame(minHeight: PLLayout.hitMin)
                    // The open row is solid in the app tint, drawn here so the name's colour always sits on it, at every text size (PLS-343);
                    // a pressed, not yet open row gets a wash until the finger lifts or moves.
                    .listRowBackground(rowFill(item, selected: current))
                    .gesture(
                        RowPress { down in
                            if down { pressed = item } else if pressed == item { pressed = nil }
                        })
            }
            // At accessibility sizes the card scrolls after the sections instead of covering them.
            if typeSize.isAccessibilitySize {
                nameCard.listRowBackground(Color.clear).listRowSeparator(.hidden).padding(.top, PLSpace.s5)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom) {
            if !typeSize.isAccessibilitySize { nameCard.padding(PLSpace.s5) }
        }
        .plScreenBackground(PLColor.surfaceSunken)
        // Only at the largest text size does "Settings", the longest section name, need more room; every point comes off the page beside the sidebar.
        .navigationSplitViewColumnWidth(typeSize >= .accessibility5 ? 250 : 236)
    }

    @ViewBuilder private func rowFill(_ item: SidebarItem, selected: SidebarItem) -> some View {
        if selected == item {
            RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).fill(PLColor.accentFill).padding(.horizontal, 4)
        } else if pressed == item {
            RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).fill(PLColor.accent.opacity(0.16)).padding(.horizontal, 4)
        } else {
            Color.clear
        }
    }

    @ViewBuilder private func rowLabel(_ item: SidebarItem, selected: SidebarItem) -> some View {
        let open = selected == item
        switch item {
        case .section(let s): sectionLabel(s, open: open)
        case .group(let id): groupLabel(id, open: open)
        }
    }

    /// A group by name, with its own icon and color, indented beneath Groups. The name keeps its words whole, as a section's does: at
    /// accessibility XL "The Wanderers" broke as "The / Wanderer / s" (issue #810).
    @ViewBuilder private func groupLabel(_ id: UUID, open: Bool) -> some View {
        let name = store.groups.first { $0.church.id == id }?.church.name ?? ""
        let title = PLWholeWords(name).plText(.body, color: open ? PLColor.textOnAccent : PLColor.textPrimary)
        let mark = PLGroupMark(look: store.look(of: id), size: 22)
        Group {
            if typeSize >= .accessibility3 {
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    mark
                    title
                }
            } else {
                Label {
                    title
                } icon: {
                    mark
                }
            }
        }
        .padding(.leading, PLSpace.s3)
    }

    /// From accessibility 3 the longer section names no longer fit beside the icon, whose slot in the system's label grows with the
    /// text, and the label breaks them across lines (PREB-39). There the icon sits above the name, as the name card's avatar does.
    /// A name can still be wider than the sidebar, as Dutch's are from accessibility XL ("Biblioth / eek", issue #705), so it keeps its
    /// words whole, and a word too wide scales down to fit.
    @ViewBuilder private func sectionLabel(_ s: AppSection, open: Bool) -> some View {
        // The name and icon follow the selection: white on the green row in light, near-black on lime in dark.
        let title = PLWholeWords(s.title(store)).plText(.body, color: open ? PLColor.textOnAccent : PLColor.textPrimary)
        let icon = PLIcon(name: s.icon, size: 20, color: open ? PLColor.textOnAccent : PLColor.textPrimary)
        if typeSize >= .accessibility3 {
            VStack(alignment: .leading, spacing: PLSpace.s3) {
                icon
                title
            }
        } else {
            Label {
                title
            } icon: {
                icon
            }
        }
    }

    /// The name card opens Settings, as the avatar in the bar does on iPhone.
    private var nameCard: some View {
        Button {
            gate.request { section = .settings }
        } label: {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: PLSpace.s3)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                // The person's own avatar, as the Profile row in Settings shows it (PLS-569); the group is named on the line below.
                PLAvatar(name: store.me.name, userID: store.account?.user.id, size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(store.me.name).font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.textPrimary)
                    Text(store.isJustMe ? "Just me" : "\(store.churchName) · \(store.me.roleLabel)").plText(.caption, color: PLColor.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PLSpace.s5).background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
        }
        .buttonStyle(PLPressStyle())
        .accessibilityLabel("Settings, \(store.me.name)")
        .accessibilityValue(store.isJustMe ? "Just me" : "\(store.churchName) · \(store.me.roleLabel)")
    }
}

/// Tells a sidebar row when a finger rests on it, for its pressed wash. It is a UIKit press that recognizes alongside every other gesture
/// and leaves the touch to the list, so a drag that starts on a row scrolls the sidebar and a tap still opens the row. SwiftUI's drag
/// gesture, and its long press, held the touch: the sidebar did not scroll from its rows, which at the accessibility sizes cover it, and
/// the name card at its foot stayed below the screen (issue #810).
private struct RowPress: UIGestureRecognizerRepresentable {
    var onChange: (Bool) -> Void
    /// How far the finger moves before the press is taken as a scroll: UIKit's own hysteresis before a scroll view pans.
    private static let slop: CGFloat = 10

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0
        press.cancelsTouchesInView = false
        press.delegate = context.coordinator
        return press
    }

    func handleUIGestureRecognizerAction(_ press: UILongPressGestureRecognizer, context: Context) {
        let at = press.location(in: press.view)
        switch press.state {
        case .began:
            context.coordinator.start = at
            onChange(true)
        case .changed:
            if hypot(at.x - context.coordinator.start.x, at.y - context.coordinator.start.y) > Self.slop { onChange(false) }
        default:
            onChange(false)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start = CGPoint.zero
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// Practice on iPad: the Just me home with a chart pushed over it.
struct PadPractice: View {
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    var onLibrary: () -> Void = {}
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            PracticeScreen(onOpen: { path.append($0) }, onStage: onStage, onGroups: onGroups, onLibrary: onLibrary)
                .navigationDestination(for: String.self) { SongScreen(songID: $0) }
        }
    }
}

/// Stands in for each tab until its own piece is built.
struct PlaceholderScreen: View {
    @Environment(Store.self) private var store
    let section: AppSection

    private var copy: (eyebrow: String?, message: String) {
        switch section {
        case .lineup: (nil, "")
        case .library: (nil, String(localized: "Your songs, search and filters arrive in a later build."))
        case .tools: (nil, String(localized: "The tuner and metronome arrive in a later build."))
        case .team: (nil, String(localized: "The team feed, schedule and members arrive in a later build."))
        case .settings: (nil, "")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                if let eyebrow = copy.eyebrow { Text(eyebrow).plText(.overline, color: PLColor.accent) }
                PLCard(variant: .tint) {
                    HStack(alignment: .top, spacing: PLSpace.s5) {
                        PLIcon(name: section.icon, size: 22, color: PLColor.accentSoftText)
                        Text(copy.message).plText(.body)
                    }
                }
                PLBanner(tone: .offline, title: "Offline", message: "Showing what is saved on this device.")
            }
            .padding(.horizontal, PLLayout.screenMargin)
        }
        .background(PLColor.bgApp)
        .navigationTitle(section == .lineup ? store.words.homeTitle : section.title(store.words))
    }
}

/// The avatar as a picture, for the navigation bar, whose text the system does not scale with Dynamic Type.
struct ToolbarAvatar: View {
    let name: String
    @Environment(\.displayScale) private var displayScale
    @Environment(Store.self) private var store
    @Environment(ProfilePhotos.self) private var photos: ProfilePhotos?

    var body: some View {
        // The renderer draws outside this view's environment, so the picture goes in by hand; reading it here redraws this when it arrives.
        let _ = store.account.flatMap { photos?.image(of: $0.user.id) }
        if let image = rendered() {
            Image(uiImage: image).renderingMode(.original).accessibilityHidden(true)
        }
    }

    private func rendered() -> UIImage? {
        let renderer = ImageRenderer(content: PLAvatar(name: name, userID: store.account?.user.id, size: 32).environment(photos))
        renderer.scale = displayScale
        return renderer.uiImage
    }
}
