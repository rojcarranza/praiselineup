import Domain
import SwiftUI

/// Practice (PRD 7.3 screen 25, design Practice): the Just me home. The free song count, the songs to keep practising,
/// the person's setlist with Start stage mode, and a card to play with others.
struct PracticeScreen: View {
    var onOpen: (String) -> Void
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void
    /// Shows the Library tab, where a Getting started step happens.
    var onLibrary: () -> Void = {}

    @Environment(Store.self) private var store
    @State private var showPlus = false
    @State private var editingSetlist = false
    @State private var showWhere = false
    @State private var pickingSongbook = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                AppStatusBanners()
                Text("Your songs").plText(.overline, color: PLColor.accent)
                if store.showsGuide { GettingStartedCard(onStep: step, onWhere: { showWhere = true }) }
                TodaysPracticeCard { song, _ in onOpen(song.id) }
                freeSongs
                if store.songs.isEmpty {
                    // With the guide showing, its first step already offers both.
                    if !store.showsGuide { NoSongsCard(onPick: { pickingSongbook = true }, onAddOwn: { step(.addSong) }) }
                } else {
                    PLListGroup(header: "Keep practising", inset: false) {
                        ForEach(store.practisingSongs) { song in
                            PLSongRow(
                                title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                                starter: song.starter, starterLook: store.pickedLook(of: .songbook), combined: song.combined,
                                ready: store.isReady(song.id)
                            ) { onOpen(song.id) }.progress(store.shownProgress(song.id))
                        }
                    }
                }
                setlistCard
                playWithOthers
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Practice")
        .plSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .plSheet(isPresented: $editingSetlist, detent: .large, takesTyping: true) {
            SetlistEditorSheet(
                onClose: { editingSetlist = false },
                onLibrary: {
                    editingSetlist = false
                    onLibrary()
                })
        }
        .plForm(isPresented: $pickingSongbook, draft: DraftKey(.form("songbook")), detent: .large, takesTyping: true) {
            SongbookPickerSheet(onClose: $0)
        }
        .plSheet(isPresented: $showWhere, detent: .large) { WhereThingsSheet { showWhere = false } }
    }

    /// A Getting started step goes to where it happens.
    private func step(_ step: GuideStep) {
        switch step {
        case .openSong: onLibrary()
        case .addSong:
            store.pendingAddSong = true
            onLibrary()
        case .chooseSongs: pickingSongbook = true
        case .buildSetlist: openSetlist()
        case .playStage: if store.setlistSongs.isEmpty { openSetlist() } else { onStage() }
        }
    }

    // MARK: Free songs

    @ViewBuilder private var freeSongs: some View {
        if !Payments.enabled {
            EmptyView()
        } else if store.hasPlus {
            PLCard {
                Text("Plus: unlimited songs of your own").plText(.headline).accessibilityIdentifier("free-songs-count")
            }
        } else {
            let used = store.ownSongCount
            let limit = Store.freeSongLimit
            PLCard {
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    Text("\(min(used, limit)) of \(limit) free songs").plText(.headline).accessibilityIdentifier("free-songs-count")
                    GeometryReader { box in
                        ZStack(alignment: .leading) {
                            Capsule().fill(PLColor.surfaceSunken)
                            Capsule().fill(PLColor.accent).frame(width: box.size.width * CGFloat(min(used, limit)) / CGFloat(limit))
                        }
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
                    if used >= limit { Text("All 30 are used. Plus adds more.").plText(.subhead, color: PLColor.textSecondary) }
                    Button {
                        showPlus = true
                    } label: {
                        Text("More with Plus").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
                            .frame(minHeight: PLLayout.hitMin, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(PLPressStyle())
                }
            }
        }
    }

    // MARK: Setlist

    private func openSetlist() {
        SheetTiming.begin("SetlistOpen")
        editingSetlist = true
    }

    private var setlistCard: some View {
        let songs = store.setlistSongs
        return PLListGroup(header: "Setlists", inset: false) {
            PLCard {
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    if songs.isEmpty {
                        Text("No setlist yet").plText(.headline)
                        Text("Pick the songs you play together, in order, then play them in stage mode.").plText(.subhead, color: PLColor.textSecondary)
                        PLButton(title: "Build setlist", variant: .tinted, icon: "plus", full: true) { openSetlist() }
                            .accessibilityIdentifier("build-setlist")
                    } else {
                        Text(store.setlist.name).plText(.headline)
                        Text(Store.setlistSummary(count: songs.count)).plText(.subhead, color: PLColor.textSecondary)
                        PLButton(title: "Start stage mode", size: .lg, icon: "play", full: true, action: onStage)
                        PLButton(title: "Edit setlist", variant: .plain, full: true) { openSetlist() }
                    }
                }
            }
        }
    }

    // MARK: Play with others

    private var playWithOthers: some View { PlayWithOthersCard(onGroups: onGroups) }
}

/// Name the setlist and pick its songs in order. Tapping a song adds it at the end or takes it out.
struct SetlistEditorSheet: View {
    var onClose: () -> Void
    /// Shows the Library, for a person with no songs to pick.
    var onLibrary: () -> Void = {}
    @Environment(Store.self) private var store
    @State private var draft = PersonalSetlist()
    @State private var source: String?
    @State private var pickingSongbook = false

    var body: some View {
        PLSheetContent(title: "Setlist", onClose: onClose) {
            if store.songs.isEmpty { noSongs } else { picker }
        } footer: {
            if !store.songs.isEmpty {
                PLButton(title: "Save setlist", size: .lg, full: true) {
                    store.saveSetlist(draft)
                    onClose()
                }.accessibilityIdentifier("save-setlist")
            }
        }
        .onAppear {
            draft = store.setlist
            if draft.name == "My setlist" && draft.songIDs.isEmpty { draft.name = "" }
            SheetTiming.drawn("SetlistOpen")
        }
        .plForm(isPresented: $pickingSongbook, draft: DraftKey(.form("songbook")), detent: .large, takesTyping: true) {
            SongbookPickerSheet(onClose: $0)
        }
    }

    /// A setlist is made of songs: with none to pick, the sheet says so instead of showing an empty list (PLS-435). The Songbook picker opens
    /// over the sheet, and the picked songs are then listed to pick from (PLS-923).
    private var noSongs: some View {
        PLCard(variant: .tint) {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text("Add a song first").plText(.headline)
                Text("A setlist is made of songs. Pick some from the Songbook, or add your own in the Library.")
                    .plText(.subhead, color: PLColor.textSecondary)
                PLButton(title: "Pick from the Songbook", variant: .tinted, full: true) {
                    pickingSongbook = true
                }
                .accessibilityIdentifier("setlist-pick-songbook")
                PLButton(title: "Go to Library", variant: .secondary, full: true, action: onLibrary).accessibilityIdentifier("setlist-go-library")
            }
        }
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            PLTextField(label: "Name", placeholder: "Open mic, Friday", text: $draft.name).autocorrectionDisabled().submitLabel(.done).accessibilityIdentifier(
                "setlist-name")
            SongPickerList(scope: .listed(), source: $source, header: "Songs", footer: "Songs play in the order you tap them.") { song, library in
                let place = draft.songIDs.firstIndex(of: song.id)
                PLListRow(title: song.title, subtitle: place.map { String(localized: "Song \($0 + 1)") } ?? song.artist) {
                    if let place { draft.songIDs.remove(at: place) } else { draft.songIDs.append(song.id) }
                } trailing: {
                    // The check stands before the tile, so the tiles stay in line whichever songs are picked.
                    if place != nil { PLIcon(name: "check", size: 20, color: PLColor.accent) }
                    if let library { PLScaledLibraryTile(mark: library, size: 22) }
                }
                .accessibilityIdentifier("setlist-pick-\(song.id)")
            }
        }
    }
}

/// Groups for a Just me player (PRD screen 32): only the card for playing with others.
struct JustMeGroupsScreen: View {
    var onGroups: (FirstRunStep) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                PlayWithOthersCard(look: .plain, onGroups: onGroups)
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Groups")
    }
}
