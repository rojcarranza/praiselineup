import PhotosUI
import SwiftUI

/// Library (PRD 7.2): search by title, artist or key; All, Church and Starter; the song count; Add song.
struct LibraryScreen: View {
    /// The song open beside the list on iPad.
    var selection: String?
    var onOpen: (LibraryRoute) -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(SyncEngine.self) private var sync
    @State private var query = ""
    @State private var filter = "All"
    @State private var showAdd = false
    @State private var showPlus = false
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

    /// The Starter chip exists only while Starter songs is on.
    private var chips: [String] {
        let starter = store.showStarterSongs ? ["Starter"] : []
        if several { return ["All", "Mine"] + store.groups.map(\.church.name) + starter }
        return (store.isJustMe ? ["All", "Mine"] : ["All", store.words.libraryChip]) + starter
    }

    private var rows: [LibrarySong] {
        if several {
            return store.librarySongs.filter { entry in
                switch filter {
                case "All": true
                case "Mine": entry.owner == .mine
                case "Starter": entry.owner == .starter
                default: entry.owner == .group(filter)
                }
            }.filter { Self.matches($0.song, query: query) }
        }
        return store.songs.filter { song in
            switch filter {
            case "Mine": song.own == true
            case store.words.libraryChip: !song.starter
            case "Starter" where store.showStarterSongs: song.starter
            default: true
            }
        }.filter { Self.matches($0, query: query) }.map { LibrarySong(song: $0, owner: .mine) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: PESpace.s5) {
                PESearchField(text: $query, placeholder: "Title, artist or key")
                PESegmentedControl(chips, selection: $filter, compact: true)
                let songs = rows.map(\.song)
                PEListGroup(header: "\(songs.count) song\(songs.count == 1 ? "" : "s")", inset: false) {
                    ForEach(rows) { entry in
                        let song = entry.song
                        PESongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                                  starter: song.starter, combined: song.combined, owner: several ? entry.owner.tag : nil,
                                  ready: store.isReady(song.id) ? true : nil) { onOpen(.song(song.id)) }
                            // The tint keeps the grey artist line at AA; on the sunken grey it fell to 4.2:1.
                            .background(selection == song.id ? PEColor.surfaceTint : .clear)
                            .accessibilityIdentifier("song-\(song.id)")
                    }
                    if songs.isEmpty {
                        Text(query.isEmpty ? "No songs here yet." : "No songs match “\(query)”.").peText(.body, color: PEColor.textSecondary)
                            .padding(PESpace.s6).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s8)
        }
        .refreshable { await sync.syncNow() }
        .peScreenBackground(takesTyping: true)
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PEIconButton(icon: "plus", variant: .tinted, size: 36, label: "Add song") { store.addTarget = .mine; showAdd = true }
            }
            .sharedBackgroundVisibility(.hidden) // the design's plain tinted circle, not a circle inside the bar's glass
        }
        .peSheet(isPresented: $showAdd, detent: store.isJustMe || store.hasSeveralGroups ? .large : .auto) {
            // At 30 of 30 free songs a Just me player gets the Plus offer instead of a new song (PRD I).
            let canAdd = { store.hasSeveralGroups && store.addTarget == .mine ? store.canAddMine : store.canAddOwnSong }
            let add: (@escaping () -> Void) -> () -> Void = { go in { showAdd = false; if canAdd() { go() } else { showPlus = true } } }
            AddSongSheet(onPaste: add { onOpen(.pasteChords) }, onType: add { onOpen(.songEditor(nil)) },
                         onImport: { urls in showAdd = false; if canAdd() { importFiles(urls) } else { showPlus = true } },
                         onPhotos: { items in showAdd = false; if canAdd() { importPhotos(items) } else { showPlus = true } },
                         onCombine: add { onOpen(.combine) }, onClose: { showAdd = false }, freeSongs: (store.isJustMe || store.hasSeveralGroups) && !store.hasPlus ? store.ownSongCount : nil)
        }
        .peSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .overlay {
            if let reading {
                VStack(spacing: PESpace.s4) {
                    PEProgressRing(value: reading.done, total: reading.total, size: 56)
                    Text(reading.total > 0 ? "Reading \(reading.done) of \(reading.total) \(reading.pictures ? "pictures and files" : "files")" : "Reading files").peText(.body)
                    if reading.pictures {
                        Text("Pictures are read on this phone. The first time takes longer.").peText(.footnote, color: PEColor.textSecondary).multilineTextAlignment(.center)
                    }
                }
                .padding(PESpace.s8)
                .background(PEColor.surfaceRaised, in: RoundedRectangle(cornerRadius: PERadius.lg, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Reads the picked files where they are, off the main thread, then opens the review. Nothing is saved until Save.
    private func importFiles(_ urls: [URL]) {
        reading = ImportProgress(pictures: urls.contains { [.picture, .songSelectPDF].contains(SongImport.kind(of: $0)) || $0.hasDirectoryPath })
        let existing = store.songs
        Task.detached(priority: .userInitiated) {
            let candidates = SongImport.read(urls) { done, total in
                Task { @MainActor in reading = ImportProgress(done: done, total: total, pictures: reading?.pictures ?? false) }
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
                let name = "Photo \(number + 1)"
                if let data = try? await item.loadTransferable(type: Data.self) {
                    candidates.append(SongImport.candidate(photo: data, name: name))
                } else {
                    candidates.append(ImportCandidate(url: URL(fileURLWithPath: "/photos").appendingPathComponent(name), kind: .picture, problems: ["The photo could not be loaded"]))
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
}

struct ImportProgress: Equatable {
    var done = 0
    var total = 0
    /// Pictures take longer to read, most of all the first time, so the overlay says so.
    var pictures = false
}

/// Add song: paste chords and lyrics, type ChordPro, import song files or combine songs.
struct AddSongSheet: View {
    var onPaste: () -> Void
    var onType: () -> Void
    var onImport: ([URL]) -> Void
    var onPhotos: ([PhotosPickerItem]) -> Void = { _ in }
    var onCombine: () -> Void
    var onClose: () -> Void
    /// A Just me player's own songs so far, for the "8 of 30 free songs used" line; nil when songs do not count.
    var freeSongs: Int?
    @State private var showImporter = false
    @State private var showPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @Environment(ChurchStore.self) private var store

    /// Add to: Mine or a group this person leads, asked first when they are in two or more groups (PRD L).
    private var addTo: some View {
        PEListGroup(header: "Add to", inset: false) {
            PEListRow(title: "Mine", accessory: store.addTarget == .mine ? .check : .none) { store.addTarget = .mine }
                .accessibilityIdentifier("add-to-mine")
            ForEach(store.groupsToAddTo) { group in
                PEListRow(title: group.church.name, subtitle: group.church.kind == .band ? "Band" : "Church",
                          accessory: store.addTarget == .group(group.id) ? .check : .none) { store.addTarget = .group(group.id) }
                    .accessibilityIdentifier("add-to-\(group.id)")
            }
        }
    }

    var body: some View {
        PESheetContent(title: "Add song", onClose: onClose) {
            if store.hasSeveralGroups { addTo.padding(.bottom, PESpace.s5) }
            PEListGroup(inset: false, separatorInset: 58) {
                PEListRow(icon: "clipboard-paste", iconBg: PEColor.palette("green-500"), title: "Paste chords and lyrics",
                          subtitle: "Chords above the words, as copied from any chord sheet", accessory: .chevron, action: onPaste)
                PEListRow(icon: "pencil-line", title: "Type ChordPro", subtitle: "Chords in square brackets, with a live preview and the credits", accessory: .chevron, action: onType)
                PEListRow(icon: "file-down", iconBg: PEColor.palette("sky-500"), title: "Import song files",
                          subtitle: "Chord sheets from Files: PDF, Word, RTF, text, ChordPro or OnSong", accessory: .chevron) { showImporter = true }
                PEListRow(icon: "photo-on-rectangle", iconBg: PEColor.palette("shout-500"), title: "Choose from Photos",
                          subtitle: "A picture of a chord sheet, read on this phone", accessory: .chevron) { showPhotos = true }
                    .accessibilityIdentifier("add-song-photos")
                PEListRow(icon: "layers", iconBg: PEColor.palette("dawn-500"), title: "Combine songs",
                          subtitle: "Take sections from two songs, like one's chorus and another's verses", accessory: .chevron, action: onCombine)
            }
            if let freeSongs {
                Text("\(min(freeSongs, ChurchStore.freeSongLimit)) of \(ChurchStore.freeSongLimit) free songs used").peText(.subhead, color: PEColor.textSecondary)
                    .padding(.top, PESpace.s4).accessibilityIdentifier("add-song-free-count")
            }
        }
        .photosPicker(isPresented: $showPhotos, selection: $photos, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            onPhotos(items)
        }
        // The picker opens over this sheet; presenting it after the sheet goes raced the dismissal and was dropped.
        .fileImporter(isPresented: $showImporter, allowedContentTypes: SongImport.contentTypes, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { onImport(urls) }
        }
    }
}
