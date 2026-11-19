import SwiftUI

struct PhoneShell: View {
    @Environment(ChurchStore.self) private var store
    @Environment(ImportRunHost.self) private var imports
    @Environment(PushModel.self) private var push
    @Environment(LeaveGate.self) private var gate
    @Binding var section: AppSection
    @Binding var settingsPath: [SettingsRoute]
    @Binding var libraryPath: [LibraryRoute]
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    /// Songs, the schedule and Settings (behind the avatar) all push on the Sunday stack.
    @State private var sundayNav = NavigationPath(LaunchRoute.current.sundayPath)

    var body: some View {
        TabView(selection: $section.timed()) {
            ForEach(AppSection.tabs) { s in
                Tab(s.title(store), systemImage: PLIcon.symbols[s.icon] ?? s.icon, value: s) {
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
                                    if case .song(let id) = route { SongScreen(songID: id) }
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
                                    case .song(let id): SongScreen(songID: id, inLineup: true)
                                    case .schedule: ScheduleScreen()
                                    case .lineupEditor: LineupEditorScreen()
                                    case .date(let id): DatePageScreen(serviceID: id)
                                    case .event(let id): ChurchEventScreen(eventID: id)
                                    }
                                }
                                // The leader's Edit on a lineup song opens the song editor over the chart.
                                .navigationDestination(for: LibraryRoute.self) { route in
                                    if case .songEditor(let id) = route { SongEditorScreen(songID: id) }
                                }
                                .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
                        }
                    } else if s == .tools {
                        NavigationStack { ToolsScreen(segment: LaunchRoute.current.toolSegment ?? .metronome) }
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
            }
        }
        // A held import review waits above the tab bar, where every screen, pushed ones too, keeps its own bottom bar clear of it.
        .tabViewBottomAccessory(isEnabled: imports.run.heldReview) { ImportReviewBar(card: false) }
        .onAppear {
            // Settings is behind the avatar on iPhone, so a launch route to it opens it from Sunday.
            if section == .settings {
                section = .sunday
                sundayNav.append(SettingsRoute.root)
                for route in settingsPath { sundayNav.append(route) }
            }
        }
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
    /// `.song` is the chart open beside This Sunday; `.schedule` is pushed over This Sunday in its column.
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

    /// Full screen chart hides the sidebar and the song list (design: focus).
    private func focus(_ columns: Binding<NavigationSplitViewVisibility>) -> Binding<Bool> {
        Binding(get: { columns.wrappedValue == .detailOnly }, set: { columns.wrappedValue = $0 ? .detailOnly : .all })
    }

    private var sundaySong: String? { sundayPath.compactMap { if case .song(let id) = $0 { id } else { nil } }.first }
    private static func isSong(_ route: SundayRoute) -> Bool { if case .song = route { true } else { false } }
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
                                    case .pasteChords: SongEditorScreen(songID: nil, pasting: true, onSaved: { libraryPath = [.song($0.id)] })
                        case nil:
                            ContentUnavailableView { Label("Choose a song", systemImage: "music.note.list") } description: { Text("Pick a song from the list to see its chart.") }
                                .plScreenBackground(PLColor.surfaceCard)
                        }
                    }
                    // The leader's Edit on a song's chart pushes the song editor over it in this column.
                    .navigationDestination(for: LibraryRoute.self) { route in
                        if case .songEditor(let id) = route { SongEditorScreen(songID: id) }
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
                    GroupsTab(onGroups: onGroups)
                }
            }
            .navigationSplitViewStyle(.balanced)
        } else if section == .sunday && !store.isJustMe {
            NavigationSplitView(columnVisibility: $sundayColumns) {
                PadSidebar(section: $section, group: $openGroup)
            } content: {
                NavigationStack(path: columnPath) {
                    SundayScreen(selection: sundaySong.map(store.currentSongID), onOpen: { route in
                        switch route {
                        // One song, at the front: the detail shows the first song in the path.
                        case .song:
                            let next = [route] + sundayPath.filter { !Self.isSong($0) }
                            guard sundayPath != next else { return }
                            gate.request { sundayPath = next }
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
                        if let id = sundaySong {
                            SongScreen(songID: id, focus: focus($sundayColumns), inLineup: true).id(id)
                        } else {
                            ContentUnavailableView { Label("Choose a song", systemImage: "music.note.list") } description: { Text("Pick a song from the setlist to see its chart.") }
                                .plScreenBackground(PLColor.surfaceCard)
                        }
                    }
                    .navigationDestination(for: LibraryRoute.self) { route in
                        if case .songEditor(let id) = route { SongEditorScreen(songID: id) }
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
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
                        case .tools: ToolsScreen(segment: LaunchRoute.current.toolSegment ?? .metronome)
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
enum SidebarItem: Hashable { case section(AppSection), group(UUID) }

struct PadSidebar: View {
    @Binding var section: AppSection
    /// The group whose page the Groups section shows; nil when it shows the list of groups.
    @Binding var group: UUID?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(LeaveGate.self) private var gate
    @GestureState private var pressed: SidebarItem? = nil

    /// The group row that is open: the one the sidebar opened, as long as it is still the open group.
    private var openGroup: UUID? { section == .team && group == store.account?.church?.id ? group : nil }
    private var selected: SidebarItem { openGroup.map(SidebarItem.group) ?? .section(section) }

    /// A row that leaves a screen holding unsaved work asks first; a row for where the person already is does not.
    private func choose(_ item: SidebarItem) {
        guard item != selected else { return }
        gate.request {
            switch item {
            case .section(let s): group = nil; section = s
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
        let sections = AppSection.allCases.filter { $0 != .settings }.map(SidebarItem.section)
        let groups = store.hasSeveralGroups ? store.groups.map { SidebarItem.group($0.church.id) } : []
        return sections + groups + [.section(.settings)]
    }

    var body: some View {
            List(selection: Binding<SidebarItem?>(get: { selected }, set: { if let item = $0 { choose(item) } })) {
                Image(scheme == .dark ? "LogoReversed" : "Logo").resizable().scaledToFit().frame(width: 150)
                    .accessibilityLabel("PraiseLineup").listRowBackground(Color.clear).listRowSeparator(.hidden).padding(.bottom, PLSpace.s4)
                ForEach(items, id: \.self) { item in
                    rowLabel(item)
                        .tag(item).frame(minHeight: PLLayout.hitMin)
                        // The open row is solid in the app tint, drawn here so the name's colour always sits on it, at every text size (PLS-343);
                        // a pressed, not yet open row gets a wash until the finger lifts.
                        .listRowBackground(rowFill(item))
                        .simultaneousGesture(DragGesture(minimumDistance: 0).updating($pressed) { _, state, _ in state = item })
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

    @ViewBuilder private func rowFill(_ item: SidebarItem) -> some View {
        if selected == item { RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).fill(PLColor.accentFill).padding(.horizontal, 4) }
        else if pressed == item { RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).fill(PLColor.accent.opacity(0.16)).padding(.horizontal, 4) }
        else { Color.clear }
    }

    @ViewBuilder private func rowLabel(_ item: SidebarItem) -> some View {
        switch item {
        case .section(let s): sectionLabel(s)
        case .group(let id): groupLabel(id)
        }
    }

    /// A group by name, with its own icon and color, indented beneath Groups.
    @ViewBuilder private func groupLabel(_ id: UUID) -> some View {
        let open = selected == .group(id)
        let name = store.groups.first { $0.church.id == id }?.church.name ?? ""
        let title = Text(name).plText(.body, color: open ? PLColor.textOnAccent : PLColor.textPrimary)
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
    @ViewBuilder private func sectionLabel(_ s: AppSection) -> some View {
        // The name and icon follow the selection: white on the green row in light, near-black on lime in dark.
        let open = selected == .section(s)
        let title = Text(s.title(store)).plText(.body, color: open ? PLColor.textOnAccent : PLColor.textPrimary)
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
        case .tools: (nil, String(localized: "The tuner, metronome and own-audio player arrive in a later build."))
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
