import Domain
import Foundation

/// Which of the two layouts draws the app: the iPhone's tabs, or the iPad's sidebar and columns, which a large iPhone on its side gets too.
enum Shell { case phone, pad }

/// A song page that is open: over the first tab's pages on an iPhone, in the chart's column on an iPad.
struct OpenSong: Equatable {
    /// The id the page was opened by. It names the page in a stack, so it stays as it was given while the page is open.
    let opened: String
    /// The song the page shows, which a drummer's Next and Previous move off the one it was opened as.
    fileprivate(set) var shown: String
    /// The setlist it plays as; nil for a song opened from no date, such as one of Practice.
    let setlist: SongScreen.Setlist?
    /// The date whose setlist has to hold the song, and the group it is in. This Sunday's is the date that was next when the song was
    /// opened, so a chart in use past midnight is not closed because another date is next.
    let origin: Origin?
    /// The iPad opened it by itself, to fill the chart's column: nobody asked for it, so an iPhone does not push it.
    fileprivate(set) var picked: Bool
    /// Counts the pages opened, so a song opened again gets a new page and not the one that was there.
    let page: Int

    struct Origin: Equatable {
        var group: UUID?
        var date: String
    }
}

/// What the rules of `AppPlace` ask of the rest of the app, read each time a rule is applied, so an answer is never kept past a change.
@MainActor
struct NavFacts {
    var home: () -> LineupHome
    /// The group that is open, nil for Just me and the sample group.
    var group: () -> UUID?
    var nextDate: () -> String
    /// The id a song goes by now: the server renames one made on this phone.
    var currentSongID: (String) -> String
    var songExists: (String) -> Bool
    /// Whether the date's setlist holds the song.
    var setlistHolds: (_ songID: String, _ dateID: String) -> Bool
    /// Edit chart or the song's text editor, on screen, holds changes that are not saved.
    var holdsSongWork: () -> Bool
    /// The same, on a song page of this iPhone tab that is out of sight.
    var keepsSongWork: (LeaveGate.Tab) -> Bool
    /// Whether the person is in this group.
    var isInGroup: (UUID) -> Bool
    /// Opens one of the person's groups.
    var openGroup: (UUID) -> Void

    /// Whether a song page may stay: its song is on the setlist it was opened from, or work on a song would be lost with it. The work is
    /// asked last: a view that reads this then follows the editor's holds only once a song has left, so typing redraws no shell (PLS-1183).
    fileprivate func keeps(_ song: OpenSong) -> Bool {
        let id = currentSongID(song.shown)
        guard let origin = song.origin else { return songExists(id) || holdsWork(in: .home) }
        guard origin.group == group() else { return holdsSongWork() || (keepsSongWork(.home) && origin.group.map(isInGroup) == true) }
        return setlistHolds(id, origin.date) || holdsWork(in: .home)
    }

    fileprivate func holdsWork(in tab: LeaveGate.Tab) -> Bool { holdsSongWork() || keepsSongWork(tab) }
}

/// Home, the first tab: This Sunday or Next gig, every group's dates with several groups, or Practice for Just me.
struct LineupPages: Equatable {
    /// The first page these were opened over: another one shows none of them, once no work on the open song would be lost with them.
    fileprivate(set) var home: LineupHome = .thisSunday
    /// The pages over it, bottom first. Never a song.
    fileprivate(set) var pages: [DateRoute] = []
    /// As it was last told; `resolve(_:)` says whether it still shows.
    fileprivate(set) var song: OpenSong?
    private var opens = 0

    /// The song page that shows now. Checked on every read, so a song taken out of its setlist is on no screen, whichever change took it
    /// out.
    @MainActor func resolve(_ facts: NavFacts) -> OpenSong? { settled(facts).song }

    /// What of it still shows.
    @MainActor func settled(_ facts: NavFacts) -> LineupPages {
        let kept = song.flatMap { facts.keeps($0) ? $0 : nil }
        let now = facts.home()
        guard home == now || (kept != nil && facts.holdsWork(in: .home)) else { return LineupPages(home: now) }
        var next = self
        next.song = kept
        return next
    }

    /// The iPad's This Sunday: the pages of its column, and the song of the chart's column.
    @MainActor func padColumns(_ facts: NavFacts) -> (pages: [PageRoute], song: OpenSong?) {
        let shown = settled(facts)
        return (shown.pages.map(PageRoute.lineup), shown.song)
    }

    /// One stack: the pages, with the song a person opened over them.
    @MainActor func stack(_ facts: NavFacts) -> [PageRoute] {
        let (pages, song) = padColumns(facts)
        guard let song, !song.picked else { return pages }
        return pages + [.lineup(.song(song.opened, from: song.setlist))]
    }

    /// Whether the chart that is open shows this song of this setlist already.
    @MainActor func shows(_ id: String, from setlist: SongScreen.Setlist?, _ facts: NavFacts) -> Bool {
        guard let song = resolve(facts) else { return false }
        return song.setlist == setlist && facts.currentSongID(song.shown) == facts.currentSongID(id)
    }

    @MainActor fileprivate mutating func open(_ id: String, from setlist: SongScreen.Setlist?, picked: Bool = false, _ facts: NavFacts) {
        guard !shows(id, from: setlist, facts) else {
            song?.picked = picked
            return
        }
        let origin = setlist.map { setlist in
            switch setlist {
            case .nextDate: OpenSong.Origin(group: facts.group(), date: facts.nextDate())
            case .date(let date): OpenSong.Origin(group: facts.group(), date: date)
            }
        }
        opens += 1
        song = OpenSong(opened: id, shown: id, setlist: setlist, origin: origin, picked: picked, page: opens)
    }

    /// The stack as the system left it, after Back, a swipe or a link in a page.
    @MainActor fileprivate mutating func follow(_ stack: [DateRoute], _ facts: NavFacts) {
        pages = stack.filter { !$0.isSong }
        guard case .song(let id, let setlist)? = stack.last(where: \.isSong) else {
            if song?.picked == false { song = nil }
            return
        }
        if song?.opened != id || song?.setlist != setlist { open(id, from: setlist, facts) }
    }
}

/// The Library's pages: a stack over the list on an iPhone, the last of them in the detail column on an iPad.
struct LibraryPages: Equatable {
    fileprivate(set) var routes: [LibraryRoute] = []
    /// The song its song page shows once Next or Previous moved it; nil while it is the one the page was opened as.
    fileprivate(set) var moved: String?
    /// Counts the pages opened, as `OpenSong.page` does.
    fileprivate(set) var opens = 0

    /// The pages that show now: a song no group on this phone holds has none, unless work on it would be lost.
    @MainActor func stack(_ facts: NavFacts) -> [LibraryRoute] {
        routes.filter {
            guard case .song(let id) = $0 else { return true }
            return facts.songExists(facts.currentSongID(moved ?? id)) || facts.holdsWork(in: .library)
        }
    }

    /// The song the song page shows, by the id it was opened or moved with; nil with no song page.
    fileprivate var shown: String? {
        guard case .song(let opened)? = routes.last(where: \.isSong) else { return nil }
        return moved ?? opened
    }

    /// Whether the last page is this one, showing the song it names.
    @MainActor func shows(_ route: LibraryRoute, _ facts: NavFacts) -> Bool {
        guard let last = stack(facts).last else { return false }
        guard case .song(let opened) = last, case .song(let id) = route else { return last == route }
        return facts.currentSongID(moved ?? opened) == facts.currentSongID(id)
    }
}

/// Tools: which tool, and the metronome's song and side.
struct ToolsPlace: Equatable {
    fileprivate(set) var segment: ToolSegment = .metronome
    fileprivate(set) var walk = MetronomeWalk()
}

/// Where a person is in the app: one value for the iPhone and the iPad, so neither holds a place the other does not know. Both read their
/// pages out of it (`phonePath`, `LineupPages.padColumns`), and a change of layout, as when a large iPhone is turned, moves nothing.
///
/// `after(_:_:)` makes every move. What each section keeps when it is left, and what sends it back to its first page:
/// - The first tab keeps its pages and its song. A song goes when it leaves the setlist it was opened from or another group opens, unless Edit
///   chart or the text editor holds unsaved changes on it, also on an iPhone while another tab or Settings is in front. Coming back to such a
///   song opens its own group again. It goes with a group the person is no longer in. Another first page (a second group joined, the last group
///   left) starts with no page open, and waits for unsaved changes on the open song. A setlist editor stays the one of the group it was
///   opened for.
/// - Library keeps its pages. A song page goes when no group on this phone holds the song, unless it holds unsaved changes in the same way.
///   An import review opened over a page closes alone, and opened from another tab it never takes the place of a song with unsaved changes.
/// - A song page of either that shows a removed song the person brings back turns to the new song it is saved as.
/// - Tools keeps Metronome or Tuner and the metronome's song.
/// - A group's page stays open and shows whichever group is open. The iPad goes back to the list when another section is chosen.
/// - Settings opens over the first tab. The iPhone keeps it there under another tab; the iPad closes it when another section is chosen.
/// - Signing out and Start over send all of them back.
struct AppPlace: Equatable {
    /// One of the four tabs, never Settings.
    fileprivate(set) var tab: AppSection = .lineup
    /// Settings' pages over its first; nil while Settings is closed.
    fileprivate(set) var settings: [SettingsRoute]?
    fileprivate(set) var lineup = LineupPages()
    fileprivate(set) var library = LibraryPages()
    fileprivate(set) var tools = ToolsPlace()
    /// Whether a group's page is open over the list of groups.
    fileprivate(set) var groupPage = false

    init(
        tab: AppSection = .lineup, settings: [SettingsRoute]? = nil, lineup: LineupPages = LineupPages(), library: LibraryPages = LibraryPages(),
        tools: ToolsPlace = ToolsPlace(), groupPage: Bool = false
    ) {
        self.tab = tab
        self.settings = settings
        self.lineup = lineup
        self.library = library
        self.tools = tools
        self.groupPage = groupPage
    }

    enum Event: Equatable {
        /// The iPhone shows a tab: one tapped, or one a push or a screen asked for.
        case tab(AppSection)
        /// The iPad shows a section, chosen in the sidebar or asked for; sections take each other's place there.
        case section(AppSection)
        /// The open group's page opened, or the list of groups came back.
        case groupPage(Bool)
        /// Settings' pages on the iPad, as the system left them.
        case settingsPages([PageRoute])
        /// A page or a song a person opened from the first tab.
        case opened(DateRoute)
        /// The page a tapped push names. The iPad's columns keep the song beside it; a stack opens it alone.
        case pushed(DateRoute, keepsSong: Bool)
        /// The song the iPad fills the chart's column with when none is open.
        case picked(String)
        /// Next or Previous moved the open chart to this song.
        case moved(String)
        /// The first tab's one stack, with Settings over it on an iPhone, as the system left it.
        case stack([PageRoute], on: Shell)
        /// The iPad's This Sunday column, as the system left it.
        case column([PageRoute])
        /// A page opened from the Library's list: over what is there, or in its place, unless a song there has unsaved changes out of sight.
        case libraryOpened(LibraryRoute, onTop: Bool)
        /// The Library's pages, as the system or a page that saved left them.
        case libraryStack([LibraryRoute])
        case libraryMoved(String)
        /// The import review was saved or left: it alone closes, and the page it was opened over shows again with the work left on it.
        case reviewClosed
        /// The person brought their version of a removed song back, which saved it as a new song.
        case songBroughtBack(removed: String, as: String)
        case toolSegment(ToolSegment)
        case walk(MetronomeWalk)
        /// Keep editing was the answer about a song out of sight: it comes to the front of the iPhone, from under another tab or Settings.
        case backToSong
        /// A page that was open no longer shows. It is let go for good, so a song that comes back to the setlist opens no page by itself.
        case pagesLeft
        /// Signed out, or started over.
        case signedOut
    }

    /// The iPad's split view empties the stack of a section that is being left, after its row was chosen: what it says of a stack whose
    /// section no longer shows is not a person going back, so the pages are kept for the way back.
    @MainActor func after(_ event: Event, _ facts: NavFacts) -> AppPlace {
        var next = self
        next.lineup = lineup.settled(facts)
        next.library.routes = library.stack(facts)
        next.groupPage = openGroup(facts) != nil
        switch event {
        case .tab(.settings):
            next.tab = .lineup
            next.settings = settings ?? []
        case .tab(let tab): next.tab = tab
        case .section(let section):
            guard section != self.section(on: .pad) else { break }
            next.tab = section == .settings ? .lineup : section
            next.settings = section == .settings ? [] : nil
            next.groupPage = false
        case .groupPage(let open): next.groupPage = open
        case .settingsPages(let routes):
            guard section(on: .pad) == .settings else { break }
            next.settings = routes.compactMap(\.settings)
        case .opened(.song(let id, let setlist)): next.lineup.open(id, from: setlist, facts)
        case .opened(let page): next.lineup.pages.append(page)
        case .pushed(let page, let keepsSong):
            next.tab = .lineup
            next.settings = nil
            next.lineup.home = facts.home()
            next.lineup.pages = [page]
            if !keepsSong { next.lineup.song = nil }
        case .picked(let id):
            guard next.lineup.song == nil else { break }
            next.lineup.open(id, from: .nextDate, picked: true, facts)
        case .moved(let id):
            next.lineup.song?.shown = id
            next.lineup.song?.picked = false
        case .stack(let routes, let shell):
            guard shell == .phone || section(on: .pad) == .lineup else { break }
            next.lineup.follow(routes.compactMap(\.lineup), facts)
            let settings = routes.compactMap(\.settings)
            next.settings = settings.isEmpty ? nil : settings.filter { $0 != .root }
        case .column(let routes):
            guard section(on: .pad) == .lineup else { break }
            next.lineup.pages = routes.compactMap(\.lineup)
        case .libraryOpened(let route, let onTop):
            guard !library.shows(route, facts) else { break }
            // The question that lets a page take the others' place is about work on screen, so a song with unsaved work out of sight stays.
            let isOver = onTop || facts.keepsSongWork(.library)
            // The song page under a new page keeps the song Next or Previous moved it to, as its unsaved work is on that song.
            next.library = LibraryPages(
                routes: isOver ? next.library.routes + [route] : [route], moved: isOver && !route.isSong ? library.moved : nil, opens: library.opens + 1)
        case .libraryStack(let routes):
            if routes.first(where: \.isSong) != library.routes.first(where: \.isSong) { next.library.moved = nil }
            next.library.routes = routes
        case .libraryMoved(let id): next.library.moved = id
        case .reviewClosed: next.library.routes.removeAll(where: \.isImportReview)
        case .songBroughtBack(let removed, let new):
            if let song = next.lineup.song, facts.currentSongID(song.shown) == removed { next.lineup.song?.shown = new }
            if let shown = next.library.shown, facts.currentSongID(shown) == removed { next.library.moved = new }
        case .toolSegment(let segment): next.tools.segment = segment
        case .walk(let walk): next.tools.walk = walk
        case .backToSong:
            next.tab = .lineup
            next.settings = nil
        case .pagesLeft: break
        case .signedOut: next = AppPlace()
        }
        return next
    }

    /// The group to open as this place takes over from `last`: the one of a song whose unsaved changes come back to the front, since a save
    /// goes to the group that is open.
    @MainActor func groupOfWork(comingFrom last: AppPlace, _ facts: NavFacts) -> UUID? {
        guard firstTabIsUp, !last.firstTabIsUp, facts.keepsSongWork(.home), let group = lineup.song?.origin?.group else { return nil }
        return group == facts.group() ? nil : group
    }

    /// The iPhone shows the first tab with no Settings over it.
    private var firstTabIsUp: Bool { tab == .lineup && settings == nil }

    /// The section on screen: on an iPad Settings is one of its own, while on an iPhone it is a page of the first tab.
    func section(on shell: Shell) -> AppSection { shell == .pad && tab == .lineup && settings != nil ? .settings : tab }

    /// The iPhone's first tab: its pages, the song over them and Settings over that.
    @MainActor func phonePath(_ facts: NavFacts) -> [PageRoute] { lineup.stack(facts) + (settings.map { [.root] + $0 } ?? []).map(PageRoute.settings) }

    /// The group whose page shows: whichever group is open, since the page reads that one, so a report push for another group lands on its
    /// page. None once no group is open.
    @MainActor func openGroup(_ facts: NavFacts) -> UUID? { groupPage && facts.home() == .severalGroups ? facts.group() : nil }
}
