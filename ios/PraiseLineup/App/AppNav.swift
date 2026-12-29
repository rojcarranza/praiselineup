import Domain
import Observation
import SwiftUI

/// The one owner of where a person is (`AppPlace`), made once for the app and read by both shells. Each section is a property of its own, so a
/// move in one redraws no screen of another: a hidden tab is not drawn again because the metronome went to its next song.
@MainActor @Observable
final class AppNav {
    private(set) var tab: AppSection
    private(set) var settings: [SettingsRoute]?
    private(set) var lineup: LineupPages
    private(set) var library: LibraryPages
    private(set) var tools: ToolsPlace
    private(set) var groupPage: Bool
    /// Counts the times all of them were sent back, by a sign-out or Start over. The shells take it as their id, so their stacks are made
    /// anew rather than emptied: iOS refuses to take pages off a stack while the question about unsaved work comes up over it, and never
    /// tries again, which leaves a blank page.
    private(set) var signOuts = 0
    @ObservationIgnored private let facts: NavFacts

    init(_ place: AppPlace = AppPlace(), facts: NavFacts) {
        tab = place.tab
        settings = place.settings
        lineup = place.lineup
        library = place.library
        tools = place.tools
        groupPage = place.groupPage
        self.facts = facts
    }

    var place: AppPlace { AppPlace(tab: tab, settings: settings, lineup: lineup, library: library, tools: tools, groupPage: groupPage) }

    /// Every move goes through here. A section the move left as it was is not written, since writing it would redraw what reads it.
    func send(_ event: AppPlace.Event) {
        let last = place
        let next = last.after(event, facts)
        // Before the place is written, so the song is never drawn as another group's.
        if let group = next.groupOfWork(comingFrom: last, facts) { facts.openGroup(group) }
        if tab != next.tab { tab = next.tab }
        if settings != next.settings { settings = next.settings }
        if lineup != next.lineup { lineup = next.lineup }
        if library != next.library { library = next.library }
        if tools != next.tools { tools = next.tools }
        if groupPage != next.groupPage { groupPage = next.groupPage }
        if event == .signedOut { signOuts += 1 }
    }

    // MARK: What Tools binds to

    // Properties, so `ToolsPage` can bind to them from its state.
    var toolSegment: ToolSegment {
        get { tools.segment }
        set { send(.toolSegment(newValue)) }
    }
    var metronomeWalk: MetronomeWalk {
        get { tools.walk }
        set { send(.walk(newValue)) }
    }

    // MARK: What the shells draw

    // Each reads only its own sections' properties, so a view that asks is drawn again only when those move.
    func section(on shell: Shell) -> AppSection { AppPlace(tab: tab, settings: settings).section(on: shell) }
    var phonePath: [PageRoute] { AppPlace(settings: settings, lineup: lineup).phonePath(facts) }
    /// The first tab's stack on an iPad, where Settings is a section of its own.
    var lineupStack: [PageRoute] { lineup.stack(facts) }
    var padColumns: (pages: [PageRoute], song: OpenSong?) { lineup.padColumns(facts) }
    var openSong: OpenSong? { lineup.resolve(facts) }
    /// What the first tab opens on: the person's groups say it, but a page with unsaved changes stays over the one it was opened on.
    var lineupHome: LineupHome { lineup.settled(facts).home }
    var libraryStack: [LibraryRoute] { library.stack(facts) }
    var openGroup: UUID? { AppPlace(groupPage: groupPage).openGroup(facts) }
    /// A page that was open shows no more; the root view answers with `pagesLeft`.
    var hasPagesThatLeft: Bool { lineup.settled(facts) != lineup || libraryStack.count != library.routes.count || (groupPage && openGroup == nil) }

    func showsSong(_ id: String, from setlist: SongScreen.Setlist?) -> Bool { lineup.shows(id, from: setlist, facts) }
    /// Whether leaving the open group would close a song page out of sight with unsaved changes.
    var openGroupHoldsHiddenWork: Bool { facts.keepsSongWork(.home) && openSong?.origin?.group == facts.group() }
    func showsInLibrary(_ route: LibraryRoute) -> Bool { library.shows(route, facts) }

    /// What a page of the first tab calls to open the next one: the same value on every redraw, as `ShellActions` has it.
    @ObservationIgnored private(set) lazy var openPage: @MainActor @Sendable (DateRoute) -> Void = { [unowned self] in send(.opened($0)) }
}

extension AppNav {
    /// The person's pick on "your version or theirs". A song they bring back is a new one, and the page they were editing on goes to it: an
    /// archived song stays on the phone for the dates that played it, so the page would go on showing it without their change.
    func answer(_ conflict: SongConflict, with choice: SongConflict.Choice, in store: Store) {
        guard let new = store.resolve(conflict, choosing: choice) else { return }
        send(.songBroughtBack(removed: conflict.id, as: new))
    }
}

extension NavFacts {
    init(store: Store, gate: LeaveGate) {
        self.init(
            home: { LineupHome(store) },
            group: { store.account?.church?.id },
            nextDate: { store.nextDate.id },
            currentSongID: { store.currentSongID($0) },
            songExists: { store.song($0) != nil },
            setlistHolds: { songID, dateID in
                switch store.lookup(dateID) {
                case .gone: false
                // Its setlist is still on its way from the server, so it says nothing about the song yet.
                case .arriving: true
                case .here, .ended: store.lineup(for: dateID).entries.contains { store.currentSongID($0.songID) == songID }
                }
            },
            holdsSongWork: { gate.holdsChartEdit || gate.holdsSongEditor }, keepsSongWork: { gate.keepsSongWork(in: $0) },
            isInGroup: { id in store.groups.contains { $0.id == id } }, openGroup: { store.open(group: $0) })
    }
}

extension AppPlace {
    /// Where a launch opens the app, on either layout.
    @MainActor init(_ route: LaunchRoute, facts: NavFacts) {
        self.init()
        var moves: [Event] = [.tab(route.section)]
        if route.section == .settings { moves = [.section(.settings), .settingsPages(route.settingsPath.map(PageRoute.settings))] }
        moves += route.sundayPath.map(Event.opened)
        moves += route.libraryPath.map { .libraryOpened($0, onTop: true) }
        if let segment = route.toolSegment { moves.append(.toolSegment(segment)) }
        self = moves.reduce(self) { $0.after($1, facts) }
    }
}
