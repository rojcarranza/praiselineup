import SwiftUI

struct PhoneShell: View {
    @Environment(ChurchStore.self) private var store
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
                                    case .importReview(let review, let target): ImportReviewScreen(review: review, target: target, onSaved: { _ in libraryPath = [] })
                                    case .songEditor(let id): SongEditorScreen(songID: id, onSaved: { libraryPath = [.song($0.id)] })
                                    case .pasteChords: SongEditorScreen(songID: nil, pasting: true, onSaved: { libraryPath = [.song($0.id)] })
                                    }
                                }
                        }
                    } else if s == .sunday && store.hasSeveralGroups {
                        LineupTab()
                    } else if s == .sunday && store.isJustMe {
                        NavigationStack(path: $sundayNav) {
                            PracticeScreen(onOpen: { sundayNav.append(SundayRoute.song($0)) }, onStage: onStage, onGroups: onGroups, onLibrary: { section = .library })
                                .toolbar {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        NavigationLink(value: SettingsRoute.root) { ToolbarAvatar(name: store.me.name) }
                                            .accessibilityLabel("Settings, \(store.me.name)")
                                    }
                                }
                                .navigationDestination(for: SundayRoute.self) { route in
                                    if case .song(let id, _) = route { SongScreen(songID: id) }
                                }
                                .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
                        }
                    } else if s == .sunday {
                        NavigationStack(path: $sundayNav) {
                            SundayScreen(onOpen: { sundayNav.append($0) }, onStage: onStage)
                                .toolbar {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        NavigationLink(value: SettingsRoute.root) { ToolbarAvatar(name: store.me.name) }
                                            .accessibilityLabel("Settings, \(store.me.name)")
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
            case .date(let id): push.page = nil; sundayNav = NavigationPath([SundayRoute.date(id)])
            case .event(let id): push.page = nil; sundayNav = NavigationPath([SundayRoute.event(id)])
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
    @Binding var sundayPath: [SundayRoute]
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    @Environment(ChurchStore.self) private var store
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

    /// The chart open in the detail column and the setlist it plays as.
    private var sundaySong: (songID: String, setlist: SongScreen.Setlist)? {
        sundayPath.lazy.compactMap { if case .song(let id, let setlist) = $0 { (id, setlist) } else { nil } }.first
    }
    /// The open chart when it plays as This Sunday's setlist, so This Sunday lights its row; one opened from another date lights that date's.
    private var thisSundaySong: String? {
        guard let shown = sundaySong else { return nil }
        switch shown.setlist {
        case .thisSunday: return store.currentSongID(shown.songID)
        case .date(let id): return store.state.currentServiceID(id) == store.thisSunday.id ? store.currentSongID(shown.songID) : nil
        }
    }
    private static func isSong(_ route: SundayRoute) -> Bool { if case .song = route { true } else { false } }

    /// One song, at the front: the detail shows the first song in the path, and the page it was opened from stays in its column. Asks
    /// first when the chart there holds unsaved work.
    private static func openSong(_ route: SundayRoute, in path: Binding<[SundayRoute]>, gate: LeaveGate) {
        let next = [route] + path.wrappedValue.filter { !isSong($0) }
        guard path.wrappedValue != next else { return }
        gate.request { path.wrappedValue = next }
    }

    /// A date page in the content column opens its songs in the detail column, as This Sunday does.
    private var dateSongOpener: DateSongOpener {
        DateSongOpener(shown: sundaySong) { [path = $sundayPath, gate] songID, dateID in
            Self.openSong(.song(songID, from: .date(dateID)), in: path, gate: gate)
        }
    }
    /// The schedule and the lineup editor push over This Sunday in its column; the song stays in the detail column.
    private var columnPath: Binding<[SundayRoute]> {
        Binding(get: { sundayPath.filter { !Self.isSong($0) } },
                set: { new in sundayPath = sundayPath.filter(Self.isSong) + new })
    }

    var body: some View {
        sections
            // A tapped "Schedule changed" push opens the date over This Sunday in its column; with several groups Lineup opens it.
            .onChange(of: push.page, initial: true) { _, page in
                guard !store.hasSeveralGroups, !store.isJustMe else { return }
                switch page {
                case .date(let id): push.page = nil; sundayPath = sundayPath.filter(Self.isSong) + [.date(id)]
                case .event(let id): push.page = nil; sundayPath = sundayPath.filter(Self.isSong) + [.event(id)]
                default: return
                }
            }
    }

    @ViewBuilder private var sections: some View {
        if section == .library {
            NavigationSplitView(columnVisibility: $libraryColumns) {
                PadSidebar(section: $section, group: $openGroup)
            } content: {
                LibraryScreen(selection: libraryPath.first.flatMap { if case .song(let id) = $0 { store.currentSongID(id) } else { nil } }, librariesInSidebar: true) { route in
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
                                    case .pasteChords: SongEditorScreen(songID: nil, pasting: true, onSaved: { libraryPath = [.song($0.id)] })
                        case nil:
                            ContentUnavailableView { Label("Choose a song", systemImage: "music.note.list") } description: { Text("Pick a song from the list to see its chart.") }
                                .plScreenBackground(PLColor.surfaceCard)
                        }
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
        } else if section == .sunday && store.hasSeveralGroups {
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
        } else if section == .sunday && !store.isJustMe {
            NavigationSplitView(columnVisibility: $sundayColumns) {
                PadSidebar(section: $section, group: $openGroup)
            } content: {
                NavigationStack(path: columnPath) {
                    SundayScreen(selection: thisSundaySong, onOpen: { route in
                        switch route {
                        case .song: Self.openSong(route, in: $sundayPath, gate: gate)
                        case .schedule, .lineupEditor, .date, .event: sundayPath.append(route)
                        }
                    }, onStage: onStage)
                    .toolbar {
                        // In portrait the sidebar, and the name card in it, tucks away beside This Sunday's two columns, so
                        // the bar carries the avatar that opens Settings, as it does on iPhone.
                        if portrait {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { gate.request { section = .settings } } label: { ToolbarAvatar(name: store.me.name) }
                                    .accessibilityLabel("Settings, \(store.me.name)")
                            }
                        }
                    }
                    .navigationDestination(for: SundayRoute.self) { route in
                        switch route {
                        case .schedule: ScheduleScreen()
                        case .lineupEditor: LineupEditorScreen()
                        case .date(let id): DatePageScreen(serviceID: id)
                        case .event(let id): ChurchEventScreen(eventID: id)
                        case .song: EmptyView()
                        }
                    }
                }
                .navigationSplitViewColumnWidth(min: 320, ideal: 372)
            } detail: {
                NavigationStack {
                    Group {
                        if let shown = sundaySong {
                            SongScreen(songID: shown.songID, focus: focus($sundayColumns), setlist: shown.setlist).id(SundayRoute.song(shown.songID, from: shown.setlist))
                        } else {
                            ContentUnavailableView { Label("Choose a song", systemImage: "music.note.list") } description: { Text("Pick a song from the setlist to see its chart.") }
                                .plScreenBackground(PLColor.surfaceCard)
                        }
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
            // On the split view, not the column's stack: a page the stack pushes does not see what is set on the stack, and every date page
            // here, from a route, the Schedule's Earlier list or All earlier dates, opens its songs in the chart's column.
            .environment(\.openDateSong, dateSongOpener)
            .onGeometryChange(for: Bool.self) { $0.size.width < $0.size.height } action: { portrait = $0 }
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
                        case .sunday: PadPractice(onStage: onStage, onGroups: onGroups, onLibrary: { section = .library })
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
enum SidebarItem: Hashable { case section(AppSection), group(UUID), library(String) }

struct PadSidebar: View {
    @Binding var section: AppSection
    /// The group whose page the Groups section shows; nil when it shows the list of groups.
    @Binding var group: UUID?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(LeaveGate.self) private var gate
    @Environment(LibraryNav.self) private var libraryNav
    /// The row a finger rests on, washed until it lifts or moves.
    @State private var pressed: SidebarItem?
    @State private var renamingMine = false

    /// The group row that is open: the one the sidebar opened, as long as it is still the open group.
    private var openGroup: UUID? { section == .team && group == store.account?.church?.id ? group : nil }
    /// Each library sits under Library (PLS-765).
    private var libraries: [LibraryEntry] { store.libraryEntries }
    private func selected(in libraries: [LibraryEntry]) -> SidebarItem {
        if section == .library, !libraries.isEmpty, case .library(let id) = store.libraryPlace(libraryNav.place, in: libraries) { return .library(id) }
        return openGroup.map(SidebarItem.group) ?? .section(section)
    }

    /// A row that leaves a screen holding unsaved work asks first; a row for where the person already is does not.
    private func choose(_ item: SidebarItem) {
        let libraries = self.libraries
        guard item != selected(in: libraries) else { return }
        gate.request {
            switch item {
            case .section(let s):
                group = nil
                section = s
                if s == .library, !libraries.isEmpty { libraryNav.place = .home }
            case .library(let id): group = nil; section = .library; libraryNav.place = .library(id)
            case .group(let id):
                store.open(group: id)
                group = id
                section = .team
                Task { await account.refresh() }
            }
        }
    }

    /// Row order: the sections, then each group by name below Groups, then Settings.
    private func items(_ libraries: [LibraryEntry]) -> [SidebarItem] {
        let libraries = libraries.map { SidebarItem.library($0.id) }
        let sections = AppSection.allCases.filter { $0 != .settings }.flatMap { section -> [SidebarItem] in section == .library ? [.section(section)] + libraries : [.section(section)] }
        let groups = store.hasSeveralGroups ? store.groups.map { SidebarItem.group($0.church.id) } : []
        return sections + groups + [.section(.settings)]
    }

    var body: some View {
            let libraries = self.libraries
            let current = selected(in: libraries)
            // The getter reads the selection afresh, never `current`: the split view reads it back after a tap sets it, and only when it
            // reads a new row does it take the detail column back to its first page. A value kept from before the tap reads as no move, and
            // a Settings page left open would still be there when the person comes back to Settings.
            List(selection: Binding<SidebarItem?>(get: { selected(in: libraries) }, set: { if let item = $0 { choose(item) } })) {
                Image(scheme == .dark ? "LogoReversed" : "Logo").resizable().scaledToFit().frame(width: 150)
                    .accessibilityLabel("PraiseLineup").listRowBackground(Color.clear).listRowSeparator(.hidden).padding(.bottom, PLSpace.s4)
                ForEach(items(libraries), id: \.self) { item in
                    rowLabel(item, selected: current, libraries: libraries)
                        .tag(item).frame(minHeight: PLLayout.hitMin)
                        // The open row is solid in the app tint, drawn here so the name's colour always sits on it, at every text size (PLS-343);
                        // a pressed, not yet open row gets a wash until the finger lifts or moves.
                        .listRowBackground(rowFill(item, selected: current))
                        .gesture(RowPress { down in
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
        if selected == item { RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).fill(PLColor.accentFill).padding(.horizontal, 4) }
        else if pressed == item { RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).fill(PLColor.accent.opacity(0.16)).padding(.horizontal, 4) }
        else { Color.clear }
    }

    @ViewBuilder private func rowLabel(_ item: SidebarItem, selected: SidebarItem, libraries: [LibraryEntry]) -> some View {
        let open = selected == item
        switch item {
        case .section(let s): sectionLabel(s, open: open)
        case .group(let id): groupLabel(id, open: open)
        case .library(let id): libraryLabel(id, open: open, libraries: libraries).renamableMine(item, $renamingMine)
        }
    }

    /// A library by name under Library, with its tile. The song count stays on Library's home: a count beside the name in the sidebar failed
    /// the Dynamic Type and clipping audit at every size.
    @ViewBuilder private func libraryLabel(_ id: String, open: Bool, libraries: [LibraryEntry]) -> some View {
        if let entry = libraries.first(where: { $0.id == id }) {
            let name = PLWholeWords(entry.name).plText(.body, color: open ? PLColor.textOnAccent : PLColor.textPrimary)
            // From accessibility 3 the tile goes above the name, as a group's mark does, so the name takes the sidebar's width.
            Group {
                if typeSize >= .accessibility3 {
                    VStack(alignment: .leading, spacing: PLSpace.s3) {
                        LibraryTile(entry: entry, size: 24, decorative: true)
                        name
                    }
                } else {
                    Label {
                        name
                    } icon: {
                        LibraryTile(entry: entry, size: 24, decorative: true)
                    }
                }
            }
            .padding(.leading, PLSpace.s5).accessibilityIdentifier("sidebar-library-\(id)")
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
                VStack(alignment: .leading, spacing: PLSpace.s3) { mark; title }
            } else {
                Label { title } icon: { mark }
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
            VStack(alignment: .leading, spacing: PLSpace.s3) { icon; title }
        } else {
            Label { title } icon: { icon }
        }
    }

    /// The name card opens Settings, as the avatar in the bar does on iPhone.
    private var nameCard: some View {
        Button { gate.request { section = .settings } } label: {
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
    @Environment(ChurchStore.self) private var store
    let section: AppSection

    private var copy: (eyebrow: String?, message: String) {
        switch section {
        case .sunday: (nil, "")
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
        .navigationTitle(section == .sunday ? store.words.homeTitle : section.title(store.words))
    }
}

/// The avatar as a picture, for the navigation bar, whose text the system does not scale with Dynamic Type.
struct ToolbarAvatar: View {
    let name: String
    @Environment(\.displayScale) private var displayScale
    @Environment(ChurchStore.self) private var store
    @Environment(ProfilePhotos.self) private var photos: ProfilePhotos?

    var body: some View {
        // The renderer draws outside this view's environment, so the picture goes in by hand; reading it here redraws this when it arrives.
        let _ = store.account.flatMap { photos?.image(of: $0.user.id) }
        let renderer = ImageRenderer(content: PLAvatar(name: name, userID: store.account?.user.id, size: 32).environment(photos))
        let _ = renderer.scale = displayScale
        if let image = renderer.uiImage {
            Image(uiImage: image).renderingMode(.original).accessibilityHidden(true)
        }
    }
}

extension View {
    /// Holding the sidebar's Mine row offers Rename, as holding Mine on a phone's Library home does.
    @ViewBuilder fileprivate func renamableMine(_ item: SidebarItem, _ renaming: Binding<Bool>) -> some View {
        if item == .library("Mine") {
            contextMenu { Button("Rename", systemImage: "pencil") { renaming.wrappedValue = true } }
                .plSheet(isPresented: renaming, detent: .auto, takesTyping: true) { LibraryNameSheet { renaming.wrappedValue = false } }
        } else {
            self
        }
    }
}
