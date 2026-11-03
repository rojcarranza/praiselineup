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

    /// The Starter filter exists only while Starter songs is on.
    private var filters: [String] {
        (store.isJustMe ? ["All", "Mine"] : ["All", store.words.libraryChip]) + (store.showStarterSongs ? ["Starter"] : [])
    }

    private var songs: [Song] {
        store.songs.filter { song in
            switch filter {
            case "Mine": song.own == true
            case store.words.libraryChip: !song.starter
            case "Starter" where store.showStarterSongs: song.starter
            default: true
            }
        }.filter { Self.matches($0, query: query) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: PESpace.s5) {
                PESearchField(text: $query, placeholder: "Title, artist or key")
                PESegmentedControl(filters, selection: $filter, compact: true)
                PEListGroup(header: "\(songs.count) song\(songs.count == 1 ? "" : "s")", inset: false) {
                    ForEach(songs) { song in
                        PESongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                                  starter: song.starter, combined: song.combined, ready: store.isReady(song.id) ? true : nil) { onOpen(.song(song.id)) }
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
                PEIconButton(icon: "plus", variant: .tinted, size: 36, label: "Add song") { showAdd = true }
            }
            .sharedBackgroundVisibility(.hidden) // the design's plain tinted circle, not a circle inside the bar's glass
        }
        .peSheet(isPresented: $showAdd, detent: store.isJustMe ? .large : .auto) {
            // At 30 of 30 free songs a Just me player gets the Plus offer instead of a new song (PRD I).
            let add: (@escaping () -> Void) -> () -> Void = { go in { showAdd = false; if store.canAddOwnSong { go() } else { showPlus = true } } }
            AddSongSheet(onPaste: add { onOpen(.pasteChords) }, onType: add { onOpen(.songEditor(nil)) },
                         onImport: { urls in showAdd = false; if store.canAddOwnSong { importFiles(urls) } else { showPlus = true } },
                         onCombine: add { onOpen(.combine) }, onClose: { showAdd = false }, freeSongs: store.isJustMe && !store.hasPlus ? store.ownSongCount : nil)
        }
        .peSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .overlay {
            if let reading {
                VStack(spacing: PESpace.s4) {
                    PEProgressRing(value: reading.done, total: reading.total, size: 56)
                    Text(reading.total > 0 ? "Reading \(reading.done) of \(reading.total) files" : "Reading files").peText(.body)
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
        reading = ImportProgress()
        let existing = store.songs
        Task.detached(priority: .userInitiated) {
            let candidates = SongImport.read(urls) { done, total in
                Task { @MainActor in reading = ImportProgress(done: done, total: total) }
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
}

/// Add song: paste chords and lyrics, type ChordPro, import song files or combine songs.
struct AddSongSheet: View {
    var onPaste: () -> Void
    var onType: () -> Void
    var onImport: ([URL]) -> Void
    var onCombine: () -> Void
    var onClose: () -> Void
    /// A Just me player's own songs so far, for the "8 of 30 free songs used" line; nil when songs do not count.
    var freeSongs: Int?
    @State private var showImporter = false

    var body: some View {
        PESheetContent(title: "Add song", onClose: onClose) {
            PEListGroup(inset: false, separatorInset: 58) {
                PEListRow(icon: "clipboard-paste", iconBg: PEColor.palette("green-500"), title: "Paste chords and lyrics",
                          subtitle: "Chords above the words, as copied from any chord sheet", accessory: .chevron, action: onPaste)
                PEListRow(icon: "pencil-line", title: "Type ChordPro", subtitle: "Chords in square brackets, with a live preview and the credits", accessory: .chevron, action: onType)
                PEListRow(icon: "file-down", iconBg: PEColor.palette("sky-500"), title: "Import song files",
                          subtitle: "Chord sheets from Files: PDF, Word, RTF, text, ChordPro or OnSong", accessory: .chevron) { showImporter = true }
                PEListRow(icon: "layers", iconBg: PEColor.palette("dawn-500"), title: "Combine songs",
                          subtitle: "Take sections from two songs, like one's chorus and another's verses", accessory: .chevron, action: onCombine)
            }
            if let freeSongs {
                Text("\(min(freeSongs, ChurchStore.freeSongLimit)) of \(ChurchStore.freeSongLimit) free songs used").peText(.subhead, color: PEColor.textSecondary)
                    .padding(.top, PESpace.s4).accessibilityIdentifier("add-song-free-count")
            }
        }
        // The picker opens over this sheet; presenting it after the sheet goes raced the dismissal and was dropped.
        .fileImporter(isPresented: $showImporter, allowedContentTypes: SongImport.contentTypes, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { onImport(urls) }
        }
    }
}
