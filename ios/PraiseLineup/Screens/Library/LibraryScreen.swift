import PhotosUI
import SwiftUI

/// Library (PRD 7.2): search by title, artist or key; All, Church and Starter; the songs' tags (PLS-330); the song count; Add song.
struct LibraryScreen: View {
    /// The song open beside the list on iPad.
    var selection: String?
    /// iPad: each library is a row of the sidebar, so this column holds the search and the shelf, and one library when the sidebar picked it.
    var librariesInSidebar = false
    var onOpen: (LibraryRoute) -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(SyncEngine.self) private var sync
    @Environment(AppStatusModel.self) private var appStatus
    @Environment(AccountModel.self) private var account
    @Environment(LibraryNav.self) private var nav
    @State private var query = ""
    /// On iPad a song opens beside the Library, where the search stays on screen and would keep its keys up over the song's dock, so a
    /// tapped song takes the keys away; the search keeps its words.
    @FocusState private var searchFocused: Bool
    /// "All", "Mine", "Catalog", "Starter", or a group's id (names are not unique, so two groups with one name stay two chips).
    @State private var filter = "All"
    /// The picked tag chips, by `SongTags.key`.
    @State private var pickedTags: Set<String> = []
    @State private var showAdd = false
    @State private var showPlus = false
    @State private var removing: Song?
    @State private var showName = false
    @State private var showSongbook = false
    /// The one import run, held by the shell: its overlay and its review outlive this screen.
    @Environment(ImportRunHost.self) private var imports

    static func matches(_ song: Song, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if song.title.localizedCaseInsensitiveContains(q) || song.artist.localizedCaseInsensitiveContains(q) { return true }
        return q.count <= 2 && KeyNames.normalized(q) == song.key
    }

    /// With two or more groups the chips are All, Mine, each group by name and Starter (PRD L).
    private var several: Bool { store.hasSeveralGroups }

    /// In a group, with one group too, each row carries whose song it is: the group's name, or the library's name for a song of this
    /// person's own (PRD screen 10). Playing alone, every song is theirs, so no row needs it.
    private var tagsOwners: Bool { several || store.account?.church != nil }

    /// The tabs, the songs each holds and the search text are built once per edit of the store (`ChurchStore.library`), not on each letter typed.
    /// The Starter tab exists while Starter songs is on, or with a new player's first songs on (PLS-923), where it lists the Songbook to pick from. The Mine tab exists only while the person has a song of their own (PLS-524),
    /// in one group too: songs kept from playing alone, and a member's own new songs, stay apart from its Church or Band chip (PLS-493).
    /// The Catalog tab exists only while a church group lists songs of the licensed catalog (PLS-310), which keeps it away while its
    /// switch is off.
    private var chips: [String] { store.library.chips }

    private func chipLabel(_ chip: String) -> String {
        switch chip {
        case "Mine": store.libraryName
        case "Starter": "Songbook"
        case "Catalog": String(localized: "Catalog")
        default: UUID(uuidString: chip).flatMap { id in store.groups.first { $0.id == id }.map { _ in store.tagName(of: id) } } ?? chip
        }
    }

    /// The libraries-first Library (PLS-765), while its switch is on.
    private var homeOn: Bool { LibraryHome.isOn(status: appStatus, account: account, store: store) }

    var body: some View {
        list(homeOn ? store.libraryEntries : nil).removeSongDialog($removing, store: store)
            // The tab that was picked can go when its last song does.
            .onChange(of: chips) { _, now in if !now.contains(filter) { filter = "All" } }
            .plSheet(isPresented: $showName, detent: .auto, takesTyping: true) { LibraryNameSheet { showName = false } }
    }

    /// Said once, when the tab first shows.
    private var nameHint: some View {
        HStack(spacing: PLSpace.s4) {
            Text("Hold the tab and choose Rename to give it your own name.").plText(.footnote, color: PLColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            PLButton(title: "Got it", variant: .secondary, size: .sm) { store.markLibraryNameHintSeen() }
                .accessibilityIdentifier("library-name-hint-dismiss")
        }
        .accessibilityIdentifier("library-name-hint")
    }

    /// `entries` is the person's libraries while the libraries-first Library is on, nil for the classic one; read once per redraw.
    private func list(_ entries: [LibraryEntry]?) -> some View {
        Group {
            if let entries { librariesFirst(entries) } else { classic }
        }
        .plRefreshable { await sync.syncNow() }
        .plScreenBackground(takesTyping: true)
        // A Getting started step asked for Add song.
        .onChange(of: store.pendingAddSong, initial: true) { _, asked in
            // While an import reads or its review is held or open, the step waits: Add song would take a pick the run refuses.
            guard asked, imports.run.isIdle else { return }
            openPendingAddSong()
        }
        .onChange(of: imports.run.isIdle) { _, idle in
            guard idle, store.pendingAddSong else { return }
            openPendingAddSong()
        }
        .toolbar { toolbar(entries) }
        .plSheet(isPresented: $showAdd, detent: store.isJustMe || store.hasSeveralGroups ? .large : .auto) {
            // At 30 of 30 free songs a Just me player gets the Plus offer instead of a new song (PRD I).
            let canAdd = { store.canAddNewSong }
            let add: (@escaping () -> Void) -> () -> Void = { go in { showAdd = false; if canAdd() { go() } else { showPlus = true } } }
            AddSongSheet(onPaste: add { onOpen(.pasteChords) }, onType: add { onOpen(.songEditor(nil)) },
                         onImport: { urls in showAdd = false; if canAdd() { importFiles(urls) } else { showPlus = true } },
                         onPhotos: { items in showAdd = false; if canAdd() { importPhotos(items) } else { showPlus = true } },
                         onScan: { pages in showAdd = false; if canAdd() { importScan(pages) } else { showPlus = true } },
                         onCombine: add { onOpen(.combine) }, onClose: { showAdd = false }, freeSongs: Payments.enabled && (store.newSongIsMine || store.hasSeveralGroups) && !store.hasPlus ? store.ownSongCount : nil)
        }
        .plSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .plSheet(isPresented: $showSongbook, detent: .large, takesTyping: true) { SongbookPickerSheet { showSongbook = false } }
    }

    /// The Songbook tab picks from the Songbook while its songs are not all in the person's lists (PLS-923).
    private var picksFromSongbook: Bool { store.firstSongsOn && !store.showStarterSongs }

    /// The library open now, nil on the home: where Library was left, else where it opens (a person in one group opens on that group, Just me on Mine).
    private func openLibrary(in entries: [LibraryEntry]) -> LibraryEntry? {
        guard case .library(let id) = store.libraryPlace(nav.place, in: entries) else { return nil }
        return entries.first { $0.id == id }
    }

    @ViewBuilder private func librariesFirst(_ entries: [LibraryEntry]) -> some View {
        if let entry = openLibrary(in: entries) {
            LibraryListView(entry: entry, searchFocused: $searchFocused) { songRow($0, ownerTag: false) }
                // On iPad a library takes the home's place in the same column, and its title stays large, as the design draws it: an inline
                // title there left the bar at the home's large-title height, over this library's search, which then took no tap (iOS 27.0,
                // iPad Pro 11-inch). The iPhone keeps the inline title beside its back button.
                .navigationTitle(Text(verbatim: entry.name)).navigationBarTitleDisplayMode(librariesInSidebar ? .large : .inline)
                .id(entry.id)
        } else {
            ScrollView {
                LibraryHomeView(entries: entries, librariesInSidebar: librariesInSidebar, onOpenLibrary: { entry, carried in
                    nav.carriedQuery = carried
                    nav.place = .library(entry.id)
                }, onRename: { showName = true }, searchFocused: $searchFocused) { songRow($0, ownerTag: false, tileFrom: entries) }
            }
            .navigationTitle("Library")
        }
    }

    @ToolbarContentBuilder private func toolbar(_ entries: [LibraryEntry]?) -> some ToolbarContent {
        if let entries, let entry = openLibrary(in: entries) {
            if !librariesInSidebar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { nav.place = .home } label: { Label("Library", systemImage: "chevron.backward").labelStyle(.titleAndIcon) }
                        .accessibilityIdentifier("library-back")
                }
            }
            if store.canAdd(to: entry) { addItem { addSong(to: entry) } }
            if entry.kind == .songbook && picksFromSongbook {
                ToolbarItem(placement: .topBarTrailing) {
                    PLButton(title: "Pick songs", variant: .tinted, size: .sm) { showSongbook = true }.accessibilityIdentifier("library-pick-songbook")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        } else {
            addItem { store.addTarget = .mine; showAdd = true }
        }
    }

    @ToolbarContentBuilder private func addItem(_ action: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            PLIconButton(icon: "plus", variant: .tinted, size: 36, label: "Add song", action: action)
                // One import at a time: the plus waits while files are read and while their review is held or open.
                .disabled(!imports.run.isIdle)
        }
        .sharedBackgroundVisibility(.hidden) // the design's plain tinted circle, not a circle inside the bar's glass
    }

    /// The plus inside a library picks that library first.
    private func addSong(to entry: LibraryEntry) {
        store.addTarget = entry.groupID.map { .group($0) } ?? .mine
        showAdd = true
    }

    private var classic: some View {
        ScrollView {
            VStack(spacing: PLSpace.s5) {
                PLSearchField(text: $query.timedSearch(), placeholder: "Title, artist or key", focus: $searchFocused)
                // With only All left there is nothing to pick between, so the tabs go.
                if chips.count > 1 {
                    PLSegmentedControl(options: chips.map { PLOption(value: $0, label: chipLabel($0), look: several ? UUID(uuidString: $0).map(store.look(of:)) : nil, icon: $0 == "Starter" ? "file-music" : nil, spoken: UUID(uuidString: $0).flatMap { id in store.groups.first { $0.id == id }?.church.name }, verbatim: $0 == "Mine", rename: $0 == "Mine" ? { showName = true } : nil) }, selection: $filter, compact: true, scrolls: true)
                    if chips.contains("Mine") && store.state.libraryNameHintSeen != true { nameHint }
                }
                let library = store.library
                let chip = library.chips.contains(filter) ? filter : "All"
                let tags = library.tags(in: chip)
                if !tags.isEmpty { SongTagFilter(tags: tags, picked: $pickedTags) }
                let picked = SongTagFilter.active(pickedTags, among: tags)
                let rows = library.rows(in: chip, query: query, picked: picked)
                if chip == "Starter" && picksFromSongbook {
                    PLButton(title: "Pick from the Songbook", variant: .tinted, icon: "plus", full: true) { showSongbook = true }
                        .accessibilityIdentifier("library-pick-songbook")
                }
                PLLazyListGroup(header: String(localized: "\(rows.count) songs"), inset: false, items: rows) { entry in
                    songRow(entry)
                } empty: {
                    Text(!query.isEmpty ? "No songs match “\(query)”." : picked.isEmpty ? "No songs here yet." : "No songs have every tag you picked.")
                        .plText(.body, color: PLColor.textSecondary)
                        .padding(PLSpace.s6).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s8)
        }
        .navigationTitle("Library")
    }

    /// One song's row, with the tile of its library at its end when `entries` are the libraries of a list that mixes them.
    private func songRow(_ entry: LibrarySong, ownerTag: Bool = true, tileFrom entries: [LibraryEntry]? = nil) -> some View {
        HStack(spacing: 0) {
            songButton(entry, ownerTag: ownerTag)
            if let library = entries?.entry(of: entry) { LibraryTile(entry: library, size: 24).padding(.trailing, PLSpace.s5) }
        }
        // The open song's tint fills the whole row, its tile included, and the list's card clips it. Its shape is named: a plain
        // `background(_:)` here drew in the card's rounded shape, leaving the card's white in each corner of the row (iOS 27).
        // The tint keeps the grey artist line at AA; on the sunken grey it fell to 4.2:1.
        .background(selection == entry.song.id ? PLColor.surfaceTint : .clear, in: Rectangle())
    }

    @ViewBuilder private func songButton(_ entry: LibrarySong, ownerTag: Bool) -> some View {
        let song = entry.song
        let ownerName = entry.groupID.map {
            let tagName = store.tagName(of: $0)
            return tagName.isEmpty ? entry.owner.tag : tagName
        } ?? (entry.owner == .mine ? store.libraryName : entry.owner.tag)
        PLSongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                  starter: ownerTag && song.starter, combined: song.combined, owner: ownerTag && tagsOwners ? ownerName : nil, ownerLook: ownerTag && tagsOwners ? entry.groupID.map(store.look(of:)) : nil,
                  ownerSpoken: ownerTag && tagsOwners ? entry.groupID.flatMap { id in store.groups.first { $0.id == id }?.church.name } : nil, ownerVerbatim: entry.owner == .mine,
                  ready: store.isReady(song.id) ? true : nil) { searchFocused = false; onOpen(.song(song.id)) }.progress(store.shownProgress(song.id))
            .accessibilityIdentifier("song-\(song.id)")
            .contextMenu {
                if store.canRemove(song.id) {
                    Button(store.isUsed(song.id) ? "Archive song" : "Delete song", systemImage: "trash", role: .destructive) { removing = song }
                }
            }
    }

    /// A Getting started step asked for Add song: it opens on the group the step names, or on the person's own songs.
    private func openPendingAddSong() {
        store.pendingAddSong = false
        store.addTarget = store.pendingAddGroup.map { .group($0) } ?? .mine
        store.pendingAddGroup = nil
        showAdd = true
    }

    /// Reads the picked files where they are, off the main thread, then the review opens. Nothing is saved until Save.
    private func importFiles(_ urls: [URL]) {
        let pictures = urls.contains { [.picture, .songSelectPDF].contains(SongImport.kind(of: $0)) || $0.hasDirectoryPath }
        imports.start(ImportProgress(pictures: pictures), target: store.addTarget, existing: { store.songs }) { stop, progress in
            SongImport.read(urls, progress: progress, isStopped: { stop.isStopped })
        }
    }

    /// Photos from Photos, each read as its own song. They are read where the picker holds them, in memory, and never saved.
    private func importPhotos(_ items: [PhotosPickerItem]) {
        imports.start(ImportProgress(total: items.count, pictures: true), target: store.addTarget, existing: { store.songs }) { stop, progress in
            var candidates: [ImportCandidate] = []
            for (number, item) in items.enumerated() {
                if stop.isStopped { break }
                let name = String(localized: "Photo \(number + 1)")
                if let data = try? await item.loadTransferable(type: Data.self) {
                    candidates.append(SongImport.candidate(photo: data, name: name))
                } else {
                    candidates.append(ImportCandidate(url: URL(fileURLWithPath: "/photos").appendingPathComponent(name), kind: .picture, problems: [String(localized: "The photo could not be loaded")]))
                }
                progress(number + 1, items.count)
            }
            return candidates
        }
    }

    /// Pages scanned together with the camera, read as one song. They are held in memory only and never saved.
    private func importScan(_ pages: [CGImage]) {
        imports.start(ImportProgress(total: pages.count, pictures: true, scan: true), target: store.addTarget, existing: { store.songs }) { stop, progress in
            [SongImport.candidate(scan: pages, name: String(localized: "Scanned sheet"), progress: { progress($0, pages.count) }, isStopped: { stop.isStopped })]
        }
    }
}

/// Add song: pick from the Songbook (PLS-923), paste chords and lyrics, type ChordPro, import song files, choose from Photos, scan a chord sheet or combine songs.
struct AddSongSheet: View {
    var onPaste: () -> Void
    var onType: () -> Void
    var onImport: ([URL]) -> Void
    var onPhotos: ([PhotosPickerItem]) -> Void = { _ in }
    /// The pages of one camera scan, upright and in order.
    var onScan: ([CGImage]) -> Void = { _ in }
    var onCombine: () -> Void
    var onClose: () -> Void
    /// A Just me player's own songs so far, for the "8 of 30 free songs used" line; nil when songs do not count.
    var freeSongs: Int?
    @State private var showImporter = false
    @State private var showPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var showScanner = false
    @State private var showSongbook = false
    @Environment(ChurchStore.self) private var store

    private var targetGroup: UUID? { store.newSongGroup }

    /// Pick from the Songbook (PLS-923): for the person's own songs while the Songbook switch leaves Songbook songs out of their lists, and
    /// for a group, whose picks become its own songs.
    private var offersSongbook: Bool { store.firstSongsOn && (targetGroup != nil || !store.showStarterSongs) }

    /// Add to: Mine or a group this person leads, asked first when they are in two or more groups (PRD L).
    private var addTo: some View {
        PLListGroup(header: "Add to", inset: false) {
            PLListRow(title: store.libraryName, accessory: store.addTarget == .mine ? .check : .none, verbatim: true) { store.addTarget = .mine }
                .accessibilityIdentifier("add-to-mine")
            ForEach(store.groupsToAddTo) { group in
                PLListRow(look: store.look(of: group.id), title: group.church.name, subtitle: group.church.kind == .band ? "Band" : "Church",
                          accessory: store.addTarget == .group(group.id) ? .check : .none) { store.addTarget = .group(group.id) }
                    .accessibilityIdentifier("add-to-\(group.id)")
            }
        }
    }

    var body: some View {
        PLSheetContent(title: "Add song", onClose: onClose) {
            if store.hasSeveralGroups { addTo.padding(.bottom, PLSpace.s5) }
            PLListGroup(inset: false, separatorInset: 58) {
                if offersSongbook {
                    let subtitle = "Free songs, ready to play: hymns and more"
                    PLListRow(icon: "file-music", tile: .sky, title: "Pick from the Songbook", subtitle: subtitle, accessory: .chevron) {
                        showSongbook = true
                    }
                    .accessibilityIdentifier("add-song-songbook")
                }
                PLListRow(icon: "clipboard-paste", tile: .green, title: "Paste chords and lyrics",
                          subtitle: "Chords above the words, as copied from any chord sheet", accessory: .chevron, action: onPaste)
                PLListRow(icon: "pencil-line", title: "Type ChordPro", subtitle: "Chords in square brackets, with a live preview and the credits", accessory: .chevron, action: onType)
                PLListRow(icon: "file-down", tile: .sky, title: "Import song files",
                          subtitle: "Chord sheets from Files: PDF, Word, RTF, text, ChordPro or OnSong", accessory: .chevron) { showImporter = true }
                PLListRow(icon: "photo-on-rectangle", tile: .shout, title: "Choose from Photos",
                          subtitle: String(localized: "A picture of a chord sheet, read on this \(plDeviceWord)"), accessory: .chevron) { showPhotos = true }
                    .accessibilityIdentifier("add-song-photos")
                if DocumentScanner.isAvailable {
                    PLListRow(icon: "scan-line", tile: .night, title: "Scan a chord sheet",
                              subtitle: "Paper, with the camera; pages scanned together are one song", accessory: .chevron) {
                        if let standIn = DocumentScanner.standInPages { onScan(DocumentScanner.standInScan(standIn)) } else { showScanner = true }
                    }
                    .accessibilityIdentifier("add-song-scan")
                }
                PLListRow(icon: "layers", tile: .dawn, title: "Combine songs",
                          subtitle: "Take sections from two songs, like one's chorus and another's verses", accessory: .chevron, action: onCombine)
            }
            if let freeSongs {
                Text("\(min(freeSongs, ChurchStore.freeSongLimit)) of \(ChurchStore.freeSongLimit) free songs used").plText(.subhead, color: PLColor.textSecondary)
                    .padding(.top, PLSpace.s4).accessibilityIdentifier("add-song-free-count")
            }
        }
        .plSheet(isPresented: $showSongbook, detent: .large, takesTyping: true) {
            SongbookPickerSheet(group: targetGroup, onClose: { showSongbook = false }, onSaved: onClose)
        }
        .photosPicker(isPresented: $showPhotos, selection: $photos, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            onPhotos(items)
        }
        // The camera opens over this sheet, as the pickers do.
        .plFullScreenCover(isPresented: $showScanner) {
            DocumentScanner(onScanned: { pages in
                showScanner = false
                if !pages.isEmpty { onScan(pages) }
            }, onCancel: { showScanner = false })
            .ignoresSafeArea()
        }
        // The picker opens over this sheet; presenting it after the sheet goes raced the dismissal and was dropped.
        .fileImporter(isPresented: $showImporter, allowedContentTypes: SongImport.contentTypes, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { onImport(urls) }
        }
    }
}

/// A redraw of the shell hands Library a new `onOpen` closure each time, and a closure cannot be compared, so Library redrew on every tab switch
/// even while hidden (PLS-567). Both callers' closures only push on a path they hold a binding to, so two Libraries that agree on the open song
/// are the same screen; what Library reads from the store still redraws it.
extension LibraryScreen: Equatable {
    nonisolated static func == (a: LibraryScreen, b: LibraryScreen) -> Bool {
        a.selection == b.selection && a.librariesInSidebar == b.librariesInSidebar
    }
}
