import Domain
import SwiftUI

/// The iPhone: four tabs, each a stack.
struct PhoneShell: View {
    @Environment(AppNav.self) private var nav
    @Environment(Store.self) private var store
    @Environment(ImportRunHost.self) private var imports
    @Environment(PushModel.self) private var push
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    @State private var home = HomeActions()

    var body: some View {
        let _ = home.bind(startStage: onStage, openFirstRun: onGroups)
        TabView(selection: Binding(get: { nav.tab }, set: { nav.send(.tab($0)) }).timed()) {
            ForEach(AppSection.tabs) { s in
                Tab(s.title, systemImage: PLIcon.symbols[s.icon] ?? s.icon, value: s) {
                    Group {
                        if s == .library {
                            LibraryStack()
                        } else if s == .lineup {
                            LineupStack(shell: .phone, actions: home)
                        } else if s == .tools {
                            NavigationStack { ToolsPage(nav: nav) }
                        } else if s == .team && store.hasSeveralGroups {
                            GroupsTab(onGroups: onGroups, page: Binding(get: { nav.openGroup != nil }, set: { nav.send(.groupPage($0)) }))
                        } else if s == .team && store.isJustMe {
                            NavigationStack { JustMeGroupsScreen(onGroups: onGroups) }
                        } else if s == .team {
                            NavigationStack { TeamScreen(segment: LaunchRoute.current.teamSegment ?? .feed) }
                        } else {
                            NavigationStack { PlaceholderScreen(section: s) }
                        }
                    }
                    // The tab's content is built and on its way to the screen: this is where the switch the speed test times ends.
                    .onAppear {
                        TabSwitchTiming.arrived(at: s)
                        if let payload = LaunchState.openPush(on: s) { push.open(userInfo: payload) }
                    }
                }
            }
        }
        // A held import review waits above the tab bar, where every screen, pushed ones too, keeps its own bottom bar clear of it.
        .tabViewBottomAccessory(isEnabled: imports.run.heldReview) { ImportReviewBar(card: false) }
    }
}

/// The iPhone's Library: its list with the pages over it.
private struct LibraryStack: View {
    @Environment(AppNav.self) private var nav
    @Environment(LeaveGate.self) private var gate
    /// The song page whose text editor is up. Edit as text pushes the editor itself, so the Library's pages do not hold it.
    @State private var editorOver: LibraryRoute?
    @State private var over = PLPageOver()

    /// The import review opened over a song's text editor: that editor shows it (`PLPageOver`), as in the path it would close the editor.
    private var reviewOverEditor: LibraryRoute? {
        let pages = nav.libraryStack
        guard let review = pages.last, review.isImportReview, let editorOver, pages.dropLast().last == editorOver else { return nil }
        return review
    }

    var body: some View {
        NavigationStack(
            path: Binding(
                get: { reviewOverEditor == nil ? nav.libraryStack : nav.libraryStack.dropLast() }, set: { nav.send(.libraryStack($0)) })
        ) {
            LibraryScreen { route in gate.request { nav.send(.libraryOpened(route, onTop: true)) } }.equatable()
                .navigationDestination(for: LibraryRoute.self) { LibraryPage(route: $0) }
        }
        .environment(\.keptTab, .library)
        .environment(\.plPageOver, over)
        .onChange(of: reviewOverEditor, initial: true) { _, review in
            over.page = review.map { review in PLPageOver.Page(id: review) { AnyView(LibraryPage(route: review)) } }
        }
        .onAppear {
            over.pushed = { up in editorOver = up ? nav.libraryStack.last { !$0.isImportReview } : nil }
            over.closed = { nav.send(.reviewClosed) }
        }
    }
}

/// Tools on both layouts, on the tool and the metronome song the person left it on.
private struct ToolsPage: View {
    /// In state only for the bindings below. SwiftUI takes a `Binding(get:set:)`, and one made with `@Bindable`, as changed each time the tab
    /// is shown or hidden, and drew all of Tools again, twice, on every switch to it and away from it; a binding from state it can compare.
    /// The app makes one `AppNav`, so the first one given is the one to keep.
    @State private var nav: AppNav

    init(nav: AppNav) { _nav = State(initialValue: nav) }

    var body: some View {
        ToolsScreen(segment: $nav.toolSegment, walk: $nav.metronomeWalk)
    }
}

/// A page opened from the Library, on both layouts.
private struct LibraryPage: View {
    let route: LibraryRoute
    /// Hides the iPad's columns beside a chart; nil on an iPhone.
    var focus: Binding<Bool>?
    @Environment(AppNav.self) private var nav
    @Environment(ImportRunHost.self) private var imports

    /// A song saved by the page goes to its chart.
    private func saved(_ song: Song) { nav.send(.libraryStack([.song(song.id)])) }

    var body: some View {
        switch route {
        case .song(let id):
            StackSongPage(opened: id, focus: focus, shown: nav.libraryStack.contains(route) ? nav.library.moved ?? id : nil) { nav.send(.libraryMoved($0)) }
        case .combine(let target): CombineScreen(target: target, onSaved: saved)
        case .importReview(let review, let target):
            ImportReviewScreen(review: review, target: target, onSaved: { _ in nav.send(.reviewClosed) })
                .onAppear { imports.send(.launched(review: review, target: target)) }
        case .songEditor(let id): SongEditorScreen(songID: id, onSaved: saved)
        case .newSong(let target, let pasted): SongEditorScreen(songID: nil, pasted: pasted, target: target, onSaved: saved)
        }
    }
}

/// The iPad: a sidebar beside one stack, or beside a list and the detail opened from it. A large iPhone on its side draws this too.
struct PadShell: View {
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    @Environment(AppNav.self) private var nav
    @Environment(Store.self) private var store
    @Environment(LeaveGate.self) private var gate
    @State private var libraryColumns: NavigationSplitViewVisibility = .all
    @State private var sundayColumns: NavigationSplitViewVisibility = .all
    @State private var portrait = false
    @State private var home = HomeActions()

    /// Full screen chart hides the sidebar and the song list (design: focus).
    private func focus(_ columns: Binding<NavigationSplitViewVisibility>) -> Binding<Bool> {
        Binding(get: { columns.wrappedValue == .detailOnly }, set: { columns.wrappedValue = $0 ? .detailOnly : .all })
    }

    /// The open chart by the song it shows now, for the rows that light it.
    private func shown(_ open: OpenSong?) -> (songID: String, setlist: SongScreen.Setlist)? {
        guard let open, let setlist = open.setlist else { return nil }
        return (store.currentSongID(open.shown), setlist)
    }
    /// The open chart when it plays as This Sunday's setlist, so This Sunday lights its row; one opened from another date lights that date's.
    private func nextDateSong(_ open: OpenSong?) -> String? {
        guard let shown = shown(open) else { return nil }
        switch shown.setlist {
        case .nextDate: return shown.songID
        case .date(let id): return store.currentServiceID(id) == store.nextDate.id ? shown.songID : nil
        }
    }

    /// Asks first when the chart in the detail column holds unsaved work. A tap on the song it shows keeps the page: it only says the person
    /// wants that song, when the iPad had picked it.
    private var openSong: @MainActor @Sendable (String, SongScreen.Setlist?) -> Void {
        { [nav, gate] id, setlist in
            guard !nav.showsSong(id, from: setlist) else {
                nav.openPage(.song(id, from: setlist))
                return
            }
            gate.request { nav.openPage(.song(id, from: setlist)) }
        }
    }

    var body: some View {
        let _ = home.bind(startStage: onStage, openFirstRun: onGroups)
        let section = nav.section(on: .pad)
        if section == .library {
            library
        } else if section == .lineup && nav.lineupHome == .thisSunday {
            thisSunday
        } else {
            NavigationSplitView {
                PadSidebar()
            } detail: {
                detail(section)
            }
            .navigationSplitViewStyle(.balanced)
        }
    }

    private var settingsPages: Binding<[PageRoute]> {
        Binding(get: { (nav.settings ?? []).map(PageRoute.settings) }, set: { nav.send(.settingsPages($0)) })
    }

    @ViewBuilder private func detail(_ section: AppSection) -> some View {
        switch section {
        case .lineup: LineupStack(shell: .pad, actions: home)
        case .team where store.hasSeveralGroups:
            // A group row in the sidebar opens that group's Feed, Schedule and Members (PRD 6.2 L).
            if let id = nav.openGroup {
                NavigationStack { TeamScreen(segment: LaunchRoute.current.teamSegment ?? .feed) }.id(id)
            } else {
                // A group opened from the list is the one the sidebar lights, as when its own row is chosen.
                GroupsTab(onGroups: onGroups, page: Binding(get: { false }, set: { nav.send(.groupPage($0)) }))
            }
        default:
            NavigationStack(path: section == .settings ? settingsPages : .constant([])) {
                Group {
                    switch section {
                    case .settings: SettingsScreen()
                    case .tools: ToolsPage(nav: nav)
                    case .team where store.isJustMe: JustMeGroupsScreen(onGroups: onGroups)
                    case .team: TeamScreen(segment: LaunchRoute.current.teamSegment ?? .feed)
                    default: PlaceholderScreen(section: section)
                    }
                }
                // Inside the stack: outside it, a row's link looks for a column after the detail column, finds none and does nothing (PREB-46).
                .navigationDestination(for: PageRoute.self) { PageView(route: $0) }
            }
            .id(section)
        }
    }

    /// The system's description grey reads under 4.5:1 on white on iOS 27.3, so the hint takes the design's token.
    private func chooseASong(_ hint: LocalizedStringKey) -> some View {
        ContentUnavailableView {
            Label("Choose a song", systemImage: "music.note.list")
        } description: {
            Text(hint).foregroundStyle(PLColor.textSecondary)
        }
        .plScreenBackground(PLColor.surfaceCard)
    }

    private var library: some View {
        let open = nav.libraryStack.last
        return NavigationSplitView(columnVisibility: $libraryColumns) {
            PadSidebar()
        } content: {
            LibraryScreen(selection: open.flatMap { if case .song(let id) = $0 { store.currentSongID(nav.library.moved ?? id) } else { nil } }) { route in
                // A tap that would replace the detail column asks first when it holds typed work, an Edit chart session, a Combine draft or an open review.
                guard !nav.showsInLibrary(route) else { return }
                gate.request { nav.send(.libraryOpened(route, onTop: false)) }
            }
            .equatable()
            .navigationSplitViewColumnWidth(min: 320, ideal: 372)
        } detail: {
            NavigationStack {
                Group {
                    if let open {
                        LibraryPage(route: open, focus: focus($libraryColumns)).id(open).id(nav.library.opens)
                    } else {
                        chooseASong("Pick a song from the list to see its chart.")
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var thisSunday: some View {
        let columns = nav.padColumns
        return NavigationSplitView(columnVisibility: $sundayColumns) {
            PadSidebar()
        } content: {
            NavigationStack(path: Binding(get: { columns.pages }, set: { nav.send(.column($0)) })) {
                NextDateScreen(
                    selection: nextDateSong(columns.song),
                    onOpen: { route in if case .song(let id, let setlist) = route { openSong(id, setlist) } else { nav.openPage(route) } }, onStage: onStage
                )
                .toolbar {
                    // In portrait the sidebar, and the name card in it, tucks away beside This Sunday's two columns, so
                    // the bar carries the avatar that opens Settings, as it does on iPhone.
                    if portrait {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                gate.request { nav.send(.section(.settings)) }
                            } label: {
                                ToolbarAvatar(name: store.me.name)
                            }
                            .accessibilityLabel("Settings, \(store.me.name)")
                        }
                    }
                }
                .navigationDestination(for: PageRoute.self) { PageView(route: $0) }
            }
            .navigationSplitViewColumnWidth(min: 320, ideal: 372)
        } detail: {
            NavigationStack {
                Group {
                    if let open = columns.song {
                        SongScreen(
                            songID: open.opened, focus: focus($sundayColumns), setlist: open.setlist,
                            shown: Binding(get: { nav.openSong?.shown ?? open.shown }, set: { nav.send(.moved($0)) })
                        )
                        .id(open.page)
                    } else {
                        chooseASong("Pick a song from the setlist to see its chart.")
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        // On the split view, not the column's stack: a page the stack pushes does not see what is set on the stack, and every date page
        // here, from a route, the Schedule's Earlier list or All earlier dates, opens its songs in the chart's column.
        .environment(\.openDateSong, DateSongOpener(shown: shown(columns.song)) { [openSong] songID, dateID in openSong(songID, .date(dateID)) })
        .onGeometryChange(for: Bool.self) {
            $0.size.width < $0.size.height
        } action: {
            portrait = $0
        }
        .onAppear {
            // This Sunday opens on the first song still to practise, as the design's iPad view does.
            if nav.openSong == nil, let first = store.lineup.first(where: { !store.isReady($0.id) }) ?? store.lineup.first { nav.send(.picked(first.id)) }
        }
    }
}

/// A row of the iPad sidebar: a section, or one of this person's groups when they are in two or more.
enum SidebarItem: Hashable {
    case section(AppSection)
    case group(UUID)
}

struct PadSidebar: View {
    @Environment(AppNav.self) private var nav
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(LeaveGate.self) private var gate
    /// The row a finger rests on, washed until it lifts or moves.
    @State private var pressed: SidebarItem?

    /// The row that is open: a group's while its page shows, else the section's.
    private var selected: SidebarItem {
        let section = nav.section(on: .pad)
        return section == .team ? nav.openGroup.map(SidebarItem.group) ?? .section(section) : .section(section)
    }

    /// A row that leaves a screen holding unsaved work asks first; a row for where the person already is does not.
    private func choose(_ item: SidebarItem) {
        guard item != selected else { return }
        gate.request {
            switch item {
            case .section(let s):
                nav.send(.section(s))
                nav.send(.groupPage(false))
            case .group(let id):
                store.open(group: id)
                nav.send(.section(.team))
                nav.send(.groupPage(true))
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
        let title = PLWholeWords(s.title).plText(.body, color: open ? PLColor.textOnAccent : PLColor.textPrimary)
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
            gate.request { nav.send(.section(.settings)) }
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
        .navigationTitle(section == .lineup ? store.words.homeTitle : section.title)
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
