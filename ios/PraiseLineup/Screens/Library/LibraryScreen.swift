import PhotosUI
import SwiftUI

/// Library (PRD 7.2): search by title, artist or key; All, Church and Starter; the songs' tags (PLS-330); the song count; Add song.
struct LibraryScreen: View {
    /// The song open beside the list on iPad.
    var selection: String?
    var onOpen: (LibraryRoute) -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(SyncEngine.self) private var sync
    @State private var query = ""
    /// "All", "Mine", "Starter", or a group's id (names are not unique, so two groups with one name stay two chips).
    @State private var filter = "All"
    /// The picked tag chips, by `SongTags.key`.
    @State private var pickedTags: Set<String> = []
    @State private var showAdd = false
    @State private var showPlus = false
    @State private var removing: Song?
    @State private var showName = false
    /// Files read so far while an import is being prepared; nil when none is.
    @State private var reading: ImportProgress?

    static func matches(_ song: Song, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if song.title.localizedCaseInsensitiveContains(q) || song.artist.localizedCaseInsensitiveContains(q) { return true }
        return q.count <= 2 && KeyNames.normalized(q) == song.key
    }

    /// With two or more groups the chips are All, Mine, each group by name and Starter; the rows carry whose song each is (PRD L).
    private var several: Bool { store.hasSeveralGroups }

    /// The Starter chip exists only while Starter songs is on. The Mine chip exists only while the person has a song of their own (PLS-524).
    private var chips: [String] {
        let starter = store.showStarterSongs ? ["Starter"] : []
        let mine = store.hasOwnSongs ? ["Mine"] : []
        if several { return ["All"] + mine + store.groups.map { $0.id.uuidString } + starter }
        return (store.isJustMe ? ["All"] + mine : ["All", store.words.libraryChip]) + starter
    }

    private func chipLabel(_ chip: String) -> String { chip == "Mine" ? store.libraryName : UUID(uuidString: chip).flatMap { id in store.groups.first { $0.id == id }.map { _ in store.tagName(of: id) } } ?? chip }

    /// The songs the chip above them picks, before the search and the tags.
    private var chipRows: [LibrarySong] {
        if several {
            return store.librarySongs.filter { entry in
                switch filter {
                case "All": true
                case "Mine": entry.owner == .mine
                case "Starter": entry.owner == .starter
                default: entry.groupID?.uuidString == filter
                }
            }
        }
        return store.songs.filter { song in
            switch filter {
            case "Mine": song.own == true
            case store.words.libraryChip: !song.starter
            case "Starter" where store.showStarterSongs: song.starter
            default: true
            }
        }.map { LibrarySong(song: $0, owner: .mine) }
    }

    var body: some View {
        list.removeSongDialog($removing, store: store)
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

    private var list: some View {
        ScrollView {
            VStack(spacing: PLSpace.s5) {
                PLSearchField(text: $query, placeholder: "Title, artist or key")
                // With only All left there is nothing to pick between, so the tabs go.
                if chips.count > 1 {
                    PLSegmentedControl(options: chips.map { PLOption(value: $0, label: chipLabel($0), look: several ? UUID(uuidString: $0).map(store.look(of:)) : nil, spoken: UUID(uuidString: $0).flatMap { id in store.groups.first { $0.id == id }?.church.name }, verbatim: $0 == "Mine", rename: $0 == "Mine" ? { showName = true } : nil) }, selection: $filter, compact: true, scrolls: true)
                    if chips.contains("Mine") && store.state.libraryNameHintSeen != true { nameHint }
                }
                let chipRows = self.chipRows
                let tags = SongTags.all(in: chipRows.map(\.song))
                if !tags.isEmpty { SongTagFilter(tags: tags, picked: $pickedTags) }
                let picked = SongTagFilter.active(pickedTags, among: tags)
                let rows = chipRows.filter { Self.matches($0.song, query: query) && SongTags.matches($0.song, picked: picked) }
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
        .refreshable { await sync.syncNow() }
        .plScreenBackground(takesTyping: true)
        .navigationTitle("Library")
        // A Getting started step asked for Add song.
        .onChange(of: store.pendingAddSong, initial: true) { _, asked in
            guard asked else { return }
            store.pendingAddSong = false
            store.addTarget = store.pendingAddGroup.map { .group($0) } ?? .mine
            store.pendingAddGroup = nil
            showAdd = true
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PLIconButton(icon: "plus", variant: .tinted, size: 36, label: "Add song") { store.addTarget = .mine; showAdd = true }
            }
            .sharedBackgroundVisibility(.hidden) // the design's plain tinted circle, not a circle inside the bar's glass
        }
        .plSheet(isPresented: $showAdd, detent: store.isJustMe || store.hasSeveralGroups ? .large : .auto) {
            // At 30 of 30 free songs a Just me player gets the Plus offer instead of a new song (PRD I).
            let canAdd = { store.hasSeveralGroups && store.addTarget == .mine ? store.canAddMine : store.canAddOwnSong }
            let add: (@escaping () -> Void) -> () -> Void = { go in { showAdd = false; if canAdd() { go() } else { showPlus = true } } }
            AddSongSheet(onPaste: add { onOpen(.pasteChords) }, onType: add { onOpen(.songEditor(nil)) },
                         onImport: { urls in showAdd = false; if canAdd() { importFiles(urls) } else { showPlus = true } },
                         onPhotos: { items in showAdd = false; if canAdd() { importPhotos(items) } else { showPlus = true } },
                         onScan: { pages in showAdd = false; if canAdd() { importScan(pages) } else { showPlus = true } },
                         onCombine: add { onOpen(.combine) }, onClose: { showAdd = false }, freeSongs: Payments.enabled && (store.isJustMe || store.hasSeveralGroups) && !store.hasPlus ? store.ownSongCount : nil)
        }
        .plSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .overlay {
            if let reading {
                VStack(spacing: PLSpace.s4) {
                    PLProgressRing(value: reading.done, total: reading.total, size: 56)
                    Text(reading.label).plText(.body)
                    if reading.pictures {
                        Text("Pictures are read on this phone. The first time takes longer.").plText(.footnote, color: PLColor.textSecondary).multilineTextAlignment(.center)
                    }
                }
                .padding(PLSpace.s8)
                .background(PLColor.surfaceRaised, in: RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// One song's row. The tint keeps the grey artist line at AA; on the sunken grey it fell to 4.2:1.
    @ViewBuilder private func songRow(_ entry: LibrarySong) -> some View {
        let song = entry.song
        let ownerName = entry.groupID.map {
            let tagName = store.tagName(of: $0)
            return tagName.isEmpty ? entry.owner.tag : tagName
        } ?? (entry.owner == .mine ? store.libraryName : entry.owner.tag)
        PLSongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                  starter: song.starter, combined: song.combined, owner: several ? ownerName : nil, ownerLook: several ? entry.groupID.map(store.look(of:)) : nil,
                  ownerSpoken: several ? entry.groupID.flatMap { id in store.groups.first { $0.id == id }?.church.name } : nil, ownerVerbatim: entry.owner == .mine,
                  ready: store.isReady(song.id) ? true : nil) { onOpen(.song(song.id)) }
            .background(selection == song.id ? PLColor.surfaceTint : .clear)
            .accessibilityIdentifier("song-\(song.id)")
            .contextMenu {
                if store.canRemove(song.id) {
                    Button(store.isUsed(song.id) ? "Archive song" : "Delete song", systemImage: "trash", role: .destructive) { removing = song }
                }
            }
    }

    /// Reads the picked files where they are, off the main thread, then opens the review. Nothing is saved until Save.
    private func importFiles(_ urls: [URL]) {
        reading = ImportProgress(pictures: urls.contains { [.picture, .songSelectPDF].contains(SongImport.kind(of: $0)) || $0.hasDirectoryPath })
        let existing = store.songs
        Task.detached(priority: .userInitiated) {
            let candidates = SongImport.read(urls) { done, total in
                // The count only goes up, and stays gone once the review opens, whatever order the updates reach the screen in.
                Task { @MainActor in
                    guard let shown = reading, done > shown.done else { return }
                    reading = ImportProgress(done: done, total: total, pictures: shown.pictures)
                }
            }
            let review = SongImport.review(candidates, existing: existing)
            await MainActor.run {
                reading = nil
                onOpen(.importReview(review))
            }
        }
    }

    /// Photos from Photos, each read as its own song. They are read where the picker holds them, in memory, and never saved.
    private func importPhotos(_ items: [PhotosPickerItem]) {
        reading = ImportProgress(total: items.count, pictures: true)
        let existing = store.songs
        Task.detached(priority: .userInitiated) {
            var candidates: [ImportCandidate] = []
            for (number, item) in items.enumerated() {
                let name = String(localized: "Photo \(number + 1)")
                if let data = try? await item.loadTransferable(type: Data.self) {
                    candidates.append(SongImport.candidate(photo: data, name: name))
                } else {
                    candidates.append(ImportCandidate(url: URL(fileURLWithPath: "/photos").appendingPathComponent(name), kind: .picture, problems: [String(localized: "The photo could not be loaded")]))
                }
                await MainActor.run { reading = ImportProgress(done: number + 1, total: items.count, pictures: true) }
            }
            let review = SongImport.review(candidates, existing: existing)
            await MainActor.run {
                reading = nil
                onOpen(.importReview(review))
            }
        }
    }

    /// Pages scanned together with the camera, read as one song. They are held in memory only and never saved.
    private func importScan(_ pages: [CGImage]) {
        reading = ImportProgress(total: pages.count, pictures: true, scan: true)
        let existing = store.songs
        Task.detached(priority: .userInitiated) {
            let candidate = SongImport.candidate(scan: pages, name: String(localized: "Scanned sheet")) { done in
                Task { @MainActor in reading = ImportProgress(done: done, total: pages.count, pictures: true, scan: true) }
            }
            let review = SongImport.review([candidate], existing: existing)
            await MainActor.run {
                reading = nil
                onOpen(.importReview(review))
            }
        }
    }
}

struct ImportProgress: Equatable {
    var done = 0
    var total = 0
    /// Pictures take longer to read, most of all the first time, so the overlay says so.
    var pictures = false
    /// The pages of one camera scan, which are one song.
    var scan = false

    var label: String {
        guard total > 0 else { return String(localized: "Reading files") }
        if scan { return String(localized: "Reading page \(done) of \(total)") }
        return pictures ? String(localized: "Reading \(done) of \(total) pictures and files") : String(localized: "Reading \(done) of \(total) files")
    }
}

/// Add song: paste chords and lyrics, type ChordPro, import song files, choose from Photos, scan a chord sheet or combine songs.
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
    @Environment(ChurchStore.self) private var store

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
                PLListRow(icon: "clipboard-paste", tile: .green, title: "Paste chords and lyrics",
                          subtitle: "Chords above the words, as copied from any chord sheet", accessory: .chevron, action: onPaste)
                PLListRow(icon: "pencil-line", title: "Type ChordPro", subtitle: "Chords in square brackets, with a live preview and the credits", accessory: .chevron, action: onType)
                PLListRow(icon: "file-down", tile: .sky, title: "Import song files",
                          subtitle: "Chord sheets from Files: PDF, Word, RTF, text, ChordPro or OnSong", accessory: .chevron) { showImporter = true }
                PLListRow(icon: "photo-on-rectangle", tile: .shout, title: "Choose from Photos",
                          subtitle: "A picture of a chord sheet, read on this phone", accessory: .chevron) { showPhotos = true }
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
        .photosPicker(isPresented: $showPhotos, selection: $photos, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            onPhotos(items)
        }
        // The camera opens over this sheet, as the pickers do.
        .fullScreenCover(isPresented: $showScanner) {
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
    nonisolated static func == (a: LibraryScreen, b: LibraryScreen) -> Bool { a.selection == b.selection }
}
