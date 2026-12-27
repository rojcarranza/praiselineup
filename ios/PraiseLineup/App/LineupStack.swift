import Domain
import SwiftUI

/// What Home, the first tab, opens on, which follows the groups this person is in.
enum LineupHome {
    case thisSunday, severalGroups, practice

    @MainActor init(_ store: Store) { self = store.hasSeveralGroups ? .severalGroups : store.isJustMe ? .practice : .thisSunday }
}

/// What Home asks of the views above it. The shell makes one and points it at its closures each time it is drawn, so Home is handed the same
/// object on every draw. Handed the closures themselves, a hidden Home was drawn again with each tab switch and looked up every song of its
/// dates (issue #1492), and `.equatable()` did not stop that on the first switch after a launch.
@MainActor final class HomeActions {
    private(set) var startStage: () -> Void = {}
    private(set) var openFirstRun: (FirstRunStep) -> Void = { _ in }

    func bind(startStage: @escaping () -> Void, openFirstRun: @escaping (FirstRunStep) -> Void) {
        self.startStage = startStage
        self.openFirstRun = openFirstRun
    }
}

/// Home as one stack: This Sunday, every group's dates or Practice with its pages and an open song over it, and on an iPhone Settings over
/// those. The iPad draws the last two with it; its This Sunday has columns (`PadShell`).
struct LineupStack: View {
    let shell: Shell
    let actions: HomeActions

    @Environment(AppNav.self) private var nav
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account

    var body: some View {
        let home = LineupHome(store)
        NavigationStack(path: Binding(get: { shell == .phone ? nav.phonePath : nav.lineupStack }, set: { nav.send(.stack($0, on: shell)) })) {
            first(home)
                .toolbar {
                    if shell == .phone {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink(value: PageRoute.settings(.root)) { ToolbarAvatar(name: store.me.name) }
                                .accessibilityLabel("Settings, \(store.me.name)")
                        }
                    }
                }
                .navigationDestination(for: PageRoute.self) { PageView(route: $0) }
        }
        .id(home)
        // Set here and in the Library's stack, as `PhoneShell` is drawn again on every tab switch and hands a hidden tab nothing new (issue #1492).
        .environment(\.keptTab, shell == .phone ? .home : nil)
    }

    @ViewBuilder private func first(_ home: LineupHome) -> some View {
        switch home {
        case .thisSunday: NextDateScreen(onOpen: nav.openPage, onStage: { actions.startStage() })
        case .severalGroups:
            LineupScreen(
                onOpen: { nav.open($0, in: store, account: account) },
                onOpenEvent: { item in
                    store.open(group: item.group.id)
                    nav.openPage(.event(item.event.id))
                    Task { await account.refresh() }
                }, onAll: { nav.openPage(.earlier) }, onRoute: nav.openPage)
        case .practice:
            PracticeScreen(
                onOpen: { nav.openPage(.song($0, from: nil)) }, onStage: { actions.startStage() }, onGroups: { actions.openFirstRun($0) },
                onLibrary: { nav.send(shell == .phone ? .tab(.library) : .section(.library)) })
        }
    }
}

extension AppNav {
    /// A date in a list of several groups' dates: its group opens first, since a date's page reads the open group.
    func open(_ date: LineupDate, in store: Store, account: AccountModel) {
        if store.hasSeveralGroups {
            store.open(group: date.group.id)
            Task { await account.refresh() }
        }
        openPage(.date(date.date.id))
    }
}

/// One page over the first: in the iPhone's stack, in the iPad's, and in the column of the iPad's This Sunday.
struct PageView: View {
    let route: PageRoute
    @Environment(AppNav.self) private var nav
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account

    var body: some View {
        Group {
            switch route {
            case .settings(let route): SettingsRoute.destination(route)
            case .lineup(.song(let id, let setlist)):
                let page = nav.openSong.flatMap { $0.opened == id && $0.setlist == setlist ? $0 : nil }
                StackSongPage(opened: id, setlist: setlist, shown: page?.shown, move: { nav.send(.moved($0)) })
            case .lineup(.schedule): ScheduleScreen()
            case .lineup(.lineupEditor(let group)): LineupEditorScreen(subject: .nextDate(group))
            case .lineup(.date(let id)): DatePageScreen(serviceID: id)
            case .lineup(.event(let id)): GroupEventScreen(eventID: id)
            case .lineup(.earlier): EarlierDatesScreen(onOpen: { nav.open($0, in: store, account: account) })
            }
        }
        // On the page, not on its stack: a page the stack pushes does not see what is set on the stack.
        .environment(\.openLineupPage, nav.openPage)
    }
}

/// A song page in a stack. The place knows which song it shows; a page that has left the place still slides off the screen, and goes on
/// showing its last song meanwhile.
struct StackSongPage: View {
    let opened: String
    var focus: Binding<Bool>?
    var setlist: SongScreen.Setlist?
    /// The song the place says the page shows; nil once the page has left it.
    let shown: String?
    let move: (String) -> Void
    @State private var last: String?

    var body: some View {
        SongScreen(songID: opened, focus: focus, setlist: setlist, shown: Binding(get: { shown ?? last ?? opened }, set: { move($0) }))
            .onChange(of: shown, initial: true) { _, now in if let now { last = now } }
    }
}
