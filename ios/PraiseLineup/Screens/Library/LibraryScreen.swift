import ChordKit
import Domain
import PhotosUI
import SwiftUI

/// Library (PRD 7.2, PLS-765): one search across the libraries on its home, each library a screen of its own with its songs, and Add song.
struct LibraryScreen: View {
    /// The song open beside the list on iPad.
    var selection: String?
    var onOpen: (LibraryRoute) -> Void

    @Environment(Store.self) private var store
    @Environment(SyncEngine.self) private var sync
    @Environment(LibraryNav.self) private var nav
    @State private var query = ""
    /// On iPad a song opens beside the Library, where the search stays on screen and would keep its keys up over the song's dock, so a
    /// tapped song takes the keys away; the search keeps its words.
    @FocusState private var searchFocused: Bool
    @State private var showAdd = false
    @State private var showPlus = false
    @State private var removing: Song?
    @State private var showName = false
    @State private var changingLook: LookTarget?
    @State private var showSongbook = false
    /// The one import run, held by the shell: its overlay and its review outlive this screen.
    @Environment(ImportRunHost.self) private var imports

    var body: some View {
        list(store.libraryEntries, removable: store.removableSongIDs).removeSongDialog($removing, store: store)
            .plForm(isPresented: $showName, draft: DraftKey(.form("library name")), detent: .auto, takesTyping: true) { LibraryNameSheet(onClose: $0) }
            .plForm(item: $changingLook, draft: \.draftKey, detent: .large, smokeItems: [.library(.mine)]) {
                LookSheet(target: $0, store: store, onClose: $1)
            }
    }

    /// `entries` is the person's libraries and `removable` the songs they may delete, each read once per redraw.
    private func list(_ entries: [LibraryEntry], removable: Set<String>) -> some View {
        librariesFirst(entries, removable: removable)
            // The first letter of a search finds the search index built, not building it (PLS-1192).
            .task(id: ObjectIdentifier(store.library)) { await store.library.warm() }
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
            // Large for every group size: an opened Import panel lists four rows and the half-height detent cut Scan and Paste off.
            .plSheet(isPresented: $showAdd, detent: .large) {
                // At 30 of 30 free songs a Just me player gets the Plus offer instead of a new song (PRD I).
                let canAdd = { store.canAddNewSong }
                let add: (@escaping () -> Void) -> () -> Void = { go in
                    {
                        showAdd = false
                        if canAdd() { go() } else { showPlus = true }
                    }
                }
                AddSongSheet(
                    onWrite: add { onOpen(.newSong(store.addTarget)) },
                    onPastedText: { text in
                        showAdd = false
                        if canAdd() { onOpen(.newSong(store.addTarget, pasted: text)) } else { showPlus = true }
                    },
                    onPasted: { pasted in
                        showAdd = false
                        if canAdd() { importPasted(pasted) } else { showPlus = true }
                    },
                    onImport: { urls in
                        showAdd = false
                        if canAdd() { importFiles(urls) } else { showPlus = true }
                    },
                    onPhotos: { items in
                        showAdd = false
                        if canAdd() { importPhotos(items) } else { showPlus = true }
                    },
                    onScan: { pages in
                        showAdd = false
                        if canAdd() { importScan(pages) } else { showPlus = true }
                    },
                    onCombine: add { onOpen(.combine(store.addTarget)) }, onClose: { showAdd = false },
                    freeSongs: Payments.enabled && (store.newSongIsMine || store.hasSeveralGroups) && !store.hasPlus ? store.ownSongCount : nil)
            }
            .plSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
            .plForm(isPresented: $showSongbook, draft: DraftKey(.form("songbook")), detent: .large, takesTyping: true) { SongbookPickerSheet(onClose: $0) }
    }

    /// The Songbook tab picks from the Songbook while its songs are not all in the person's lists (PLS-923).
    private var picksFromSongbook: Bool { !store.showStarterSongs }

    /// The library open now, nil on the home: where Library was left, else where it opens (a person in one group opens on that group, Just me on Mine).
    private func openLibrary(in entries: [LibraryEntry]) -> LibraryEntry? {
        guard case .library(let id) = store.libraryPlace(nav.place, in: entries) else { return nil }
        return entries.first { $0.id == id }
    }

    @ViewBuilder private func librariesFirst(_ entries: [LibraryEntry], removable: Set<String>) -> some View {
        if let entry = openLibrary(in: entries) {
            LibraryListView(entry: entry, searchFocused: $searchFocused) { songRow($0, removable: removable) }
                // On iPad a library takes the home's place in the same column, and its title stays large, as the design draws it: an inline
                // title there left the bar at the home's large-title height, over this library's search, which then took no tap (iOS 27.0,
                // iPad Pro 11-inch). The iPhone keeps the inline title beside its back button.
                .navigationTitle(Text(verbatim: entry.name)).navigationBarTitleDisplayMode(UIDevice.current.userInterfaceIdiom == .pad ? .large : .inline)
                .id(entry.id)
        } else {
            ScrollView {
                LibraryHomeView(
                    entries: entries,
                    onOpenLibrary: { entry, carried in
                        nav.carriedQuery = carried
                        nav.place = .library(entry.id)
                    }, onRename: { showName = true }, onChangeLook: { changingLook = $0 }, searchFocused: $searchFocused
                ) { songRow($0, removable: removable, tileFrom: entries) }
            }
            .navigationTitle("Library")
        }
    }

    @ToolbarContentBuilder private func toolbar(_ entries: [LibraryEntry]) -> some ToolbarContent {
        if let entry = openLibrary(in: entries) {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    nav.place = .home
                } label: {
                    Label("Library", systemImage: "chevron.backward").labelStyle(.titleAndIcon)
                }
                .accessibilityIdentifier("library-back")
            }
            if store.canAdd(to: entry) { addItem { addSong(to: entry) } }
            if entry.kind == .songbook && picksFromSongbook {
                ToolbarItem(placement: .topBarTrailing) {
                    PLButton(title: "Pick songs", variant: .tinted, size: .sm) { showSongbook = true }.accessibilityIdentifier("library-pick-songbook")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        } else {
            addItem {
                store.addPick = nil
                showAdd = true
            }
        }
    }

    @ToolbarContentBuilder private func addItem(_ action: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            PLIconButton(icon: "plus", variant: .tinted, size: 36, label: "Add song", action: action)
                // One import at a time: the plus waits while files are read and while their review is held or open.
                .disabled(!imports.run.isIdle)
        }
        .sharedBackgroundVisibility(.hidden)  // the design's plain tinted circle, not a circle inside the bar's glass
    }

    /// The plus inside a library picks that library first.
    private func addSong(to entry: LibraryEntry) {
        store.addTarget = entry.groupID.map { .group($0) } ?? .mine
        showAdd = true
    }

    /// One song's row, with the tile of its library at its end when `entries` are the libraries of a list that mixes them.
    private func songRow(_ entry: LibrarySong, removable: Set<String>, tileFrom entries: [LibraryEntry]? = nil) -> some View {
        HStack(spacing: 0) {
            songButton(entry, removable: removable)
            if let library = entries?.entry(of: entry) { LibraryTile(entry: library, size: 24).padding(.trailing, PLSpace.s5) }
        }
        // The open song's tint fills the whole row, its tile included, and the list's card clips it. Its shape is named: a plain
        // `background(_:)` here drew in the card's rounded shape, leaving the card's white in each corner of the row (iOS 27).
        // The tint keeps the grey artist line at AA; on the sunken grey it fell to 4.2:1.
        .background(selection == entry.song.id ? PLColor.surfaceTint : .clear, in: Rectangle())
    }

    @ViewBuilder private func songButton(_ entry: LibrarySong, removable: Set<String>) -> some View {
        let song = entry.song
        PLSongRow(
            title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
            combined: song.combined, ownerVerbatim: entry.owner == .mine,
            ready: store.isReady(song.id) ? true : nil
        ) {
            searchFocused = false
            onOpen(.song(song.id))
        }.progress(store.shownProgress(song.id)).notSent(store.refusal(ofSong: song.id) != nil)
            .accessibilityIdentifier("song-\(song.id)")
            .contextMenu {
                if removable.contains(song.id) {
                    Button(store.isUsed(song.id) ? "Archive song" : "Delete song", systemImage: "trash", role: .destructive) { removing = song }
                }
            }
    }

    /// A Getting started step asked for Add song: it opens on the group the step names, or on the person's own songs.
    private func openPendingAddSong() {
        store.pendingAddSong = false
        store.addPick = store.pendingAddGroup.map { .group($0) }
        store.pendingAddGroup = nil
        showAdd = true
    }

    /// Reads the picked files where they are, off the main thread, then the review opens. Nothing is saved until Save.
    private func importFiles(_ urls: [URL]) {
        let pictures = SongImport.mayHoldPictures(urls)
        imports.start(
            ImportProgress(pictures: pictures), target: store.addTarget, existing: store.songs(in:),
            work: { stop, progress in
                SongImport.read(urls, progress: progress, isStopped: { stop.isStopped })
            })
    }

    /// A picture or a PDF from the clipboard, read as an import of one.
    private func importPasted(_ pasted: PastedClipboard) {
        imports.start(pasted: pasted, target: store.addTarget, existing: store.songs(in:))
    }

    /// Photos from Photos, each read as its own song. They are read where the picker holds them, in memory, and never saved.
    private func importPhotos(_ items: [PhotosPickerItem]) {
        imports.start(
            ImportProgress(total: items.count, pictures: true), target: store.addTarget, existing: store.songs(in:),
            work: { stop, progress in
                var candidates: [ImportCandidate] = []
                for (number, item) in items.enumerated() {
                    if stop.isStopped { break }
                    let name = String(localized: "Photo \(number + 1)")
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        candidates.append(SongImport.candidate(photo: data, name: name))
                    } else {
                        candidates.append(
                            ImportCandidate(
                                url: URL(fileURLWithPath: "/photos").appendingPathComponent(name), kind: .picture,
                                problems: [String(localized: "The photo could not be loaded")]))
                    }
                    progress(number + 1, items.count)
                }
                return candidates
            })
    }

    /// Pages scanned together with the camera, read as one song. They are held in memory only and never saved.
    private func importScan(_ pages: [CGImage]) {
        imports.start(
            ImportProgress(total: pages.count, pictures: true, scan: true), target: store.addTarget, existing: store.songs(in:),
            work: { stop, progress in
                [
                    SongImport.candidate(
                        scan: pages, name: String(localized: "Scanned sheet"), progress: { progress($0, pages.count) }, isStopped: { stop.isStopped })
                ]
            })
    }
}

/// Add song (PRD 6.1 J, L): Add to, Pick from the Songbook (PLS-923), Import a chord sheet and Create a song. Each of the last two opens its short
/// list under it; the app reads what was brought, so there is no type to choose. Paste is a row of the import list because the system Paste
/// button is a view, which a menu cannot hold.
struct AddSongSheet: View {
    /// Write it: a new song in the one editor.
    var onWrite: () -> Void
    /// Text from the clipboard: a new song in the editor with the text already read.
    var onPastedText: (String) -> Void
    /// A picture or a PDF from the clipboard: an import.
    var onPasted: (PastedClipboard) -> Void
    var onImport: ([URL]) -> Void
    var onPhotos: ([PhotosPickerItem]) -> Void = { _ in }
    /// The pages of one camera scan, upright and in order.
    var onScan: ([CGImage]) -> Void = { _ in }
    var onCombine: () -> Void
    var onClose: () -> Void
    /// A Just me player's own songs so far, for the "8 of 30 free songs used" line; nil when songs do not count.
    var freeSongs: Int?
    /// The list open under its row; opening one closes the other.
    private enum Panel { case importing, creating }
    @State private var panel: Panel?
    @State private var showImporter = false
    @State private var showPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var showScanner = false
    @State private var showSongbook = false
    @Environment(Store.self) private var store

    private var targetGroup: UUID? { store.newSongGroup }

    /// Pick from the Songbook (PLS-923): for the person's own songs while the Songbook switch leaves Songbook songs out of their lists, and
    /// for a group, whose picks become its own songs.
    private var offersSongbook: Bool { (targetGroup != nil || !store.showStarterSongs) }

    /// Add to: Mine or a group this person leads, asked first when they are in two or more groups (PRD L).
    private var addTo: some View {
        PLListGroup(header: "Add to", inset: false) {
            let mine = store.mark(of: .mine)
            PLListRow(
                icon: mine.icon, tile: mine.tile, look: mine.look, title: store.libraryName, accessory: store.addTarget == .mine ? .check : .none,
                verbatim: true
            ) { store.addTarget = .mine }
            .accessibilityIdentifier("add-to-mine")
            ForEach(store.groupsToAddTo) { group in
                PLListRow(
                    look: store.look(of: group.id), title: group.church.name, subtitle: group.church.kind == .band ? "Band" : "Church",
                    accessory: store.addTarget == .group(group.id) ? .check : .none
                ) { store.addTarget = .group(group.id) }
                .accessibilityIdentifier("add-to-\(group.id)")
            }
        }
    }

    /// A row that opens or closes its list, with the mark of which it will do.
    private func opener(_ which: Panel, icon: String, tile: PLRowTile, title: String, subtitle: String, id: String) -> some View {
        PLListRow(icon: icon, tile: tile, title: title, subtitle: subtitle, wholeWords: true, action: { panel = panel == which ? nil : which }) {
            PLIcon(name: panel == which ? "chevron-up" : "chevron-down", size: 18, color: PLColor.textTertiary)
        }
        .accessibilityValue(panel == which ? "Expanded" : "Collapsed")
        .accessibilityIdentifier(id)
    }

    /// The list under its row: sunken, so it reads as a part of the row above.
    private func listRows<Content: View>(@ViewBuilder _ rows: () -> Content) -> some View {
        VStack(spacing: 0) { rows() }
            .padding(.leading, 28).background(PLColor.surfaceSunken)
    }

    var body: some View {
        PLSheetContent(title: "Add song", onClose: onClose) {
            if store.hasSeveralGroups { addTo.padding(.bottom, PLSpace.s5) }
            PLListGroup(inset: false, separatorInset: 58) {
                if offersSongbook {
                    let subtitle = "Free songs, ready to play: hymns and more"
                    let songbook = store.mark(of: .songbook)
                    PLListRow(
                        icon: songbook.icon, tile: songbook.tile, look: songbook.look, title: "Pick from the Songbook", subtitle: subtitle,
                        accessory: .chevron
                    ) { showSongbook = true }
                    .accessibilityIdentifier("add-song-songbook")
                }
                opener(
                    .importing, icon: "file-down", tile: .accent, title: "Import a chord sheet", subtitle: "One you already have", id: "add-song-import")
                if panel == .importing { importRows }
                opener(
                    .creating, icon: "pencil-line", tile: .green, title: "Create a song", subtitle: "Write one, or combine two", id: "add-song-create")
                if panel == .creating { createRows }
            }
            if let freeSongs {
                Text("\(min(freeSongs, Store.freeSongLimit)) of \(Store.freeSongLimit) free songs used").plText(
                    .subhead, color: PLColor.textSecondary
                )
                .padding(.top, PLSpace.s4).accessibilityIdentifier("add-song-free-count")
            }
        }
        .plForm(isPresented: $showSongbook, draft: DraftKey(.form("songbook"), in: targetGroup), detent: .large, takesTyping: true) { close in
            SongbookPickerSheet(
                group: targetGroup, onClose: close,
                onSaved: {
                    close()
                    onClose()
                })
        }
        .photosPicker(isPresented: $showPhotos, selection: $photos, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            onPhotos(items)
        }
        // The camera opens over this sheet, as the pickers do.
        .plFullScreenCover(isPresented: $showScanner, smokeSkips: !DocumentScanner.isAvailable) {
            DocumentScanner(
                onScanned: { pages in
                    showScanner = false
                    if !pages.isEmpty { onScan(pages) }
                }, onCancel: { showScanner = false }
            )
            .ignoresSafeArea()
        }
        // The picker opens over this sheet; presenting it after the sheet goes raced the dismissal and was dropped.
        // Every file is offered: the app reads each by what is inside it, never by its name (PLS-1207).
        .fileImporter(isPresented: $showImporter, allowedContentTypes: SongImport.contentTypes, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { onImport(urls) }
        }
    }

    @ViewBuilder private var importRows: some View {
        listRows {
            PLListRow(
                icon: "folder-open", tile: .sky, title: "Files", subtitle: "PDF, Word, text, ChordPro or OnSong", wholeWords: true
            ) { showImporter = true }
            .accessibilityIdentifier("add-song-files")
            PLListRow(
                icon: "photo-on-rectangle", tile: .shout, title: "Photos",
                subtitle: String(localized: "A picture of a chord sheet, read on this \(plDeviceWord)"),
                wholeWords: true
            ) { showPhotos = true }
            .accessibilityIdentifier("add-song-photos")
            if DocumentScanner.isAvailable {
                PLListRow(
                    icon: "scan-line", tile: .night, title: "Scan with the camera", subtitle: "Paper; pages scanned together are one song", wholeWords: true
                ) {
                    if let standIn = DocumentScanner.standInPages { onScan(DocumentScanner.standInScan(standIn)) } else { showScanner = true }
                }
                .accessibilityIdentifier("add-song-scan")
            }
            PLListRow(
                icon: "clipboard-paste", tile: .green, title: "Paste", subtitle: "Text, a picture or a PDF you copied", wholeWords: true
            ) {
                // The system's own button, which reads the clipboard with no Allow Paste question.
                PasteButton(supportedContentTypes: PastedClipboard.types) { providers in
                    let held = PastedClipboard.Providers(providers)
                    Task { @MainActor in
                        switch await PastedClipboard.read(held) {
                        case .text(let text)?: onPastedText(text)
                        case let pasted?: onPasted(pasted)
                        case nil: break
                        }
                    }
                }
                .buttonBorderShape(.capsule).tint(PLColor.accent).labelStyle(.titleOnly)
                .accessibilityIdentifier("add-song-paste")
            }
        }
    }

    @ViewBuilder private var createRows: some View {
        listRows {
            PLListRow(
                icon: "pencil-line", tile: .green, title: "Write it", subtitle: "Chords above the words, or ChordPro", wholeWords: true, action: onWrite
            )
            .accessibilityIdentifier("add-song-write")
            PLListRow(
                icon: "layers", tile: .dawn, title: "Combine songs", subtitle: "Sections from two songs, in one key", wholeWords: true, action: onCombine
            )
            .accessibilityIdentifier("add-song-combine")
        }
    }
}

/// A redraw of the shell hands Library a new `onOpen` closure each time, and a closure cannot be compared, so Library redrew on every tab switch
/// even while hidden (PLS-567). Both callers' closures only push on a path they hold a binding to, so two Libraries that agree on the open song
/// are the same screen; what Library reads from the store still redraws it.
extension LibraryScreen: Equatable {
    nonisolated static func == (a: LibraryScreen, b: LibraryScreen) -> Bool {
        a.selection == b.selection
    }
}
