import SwiftUI

/// Practice (PRD 7.3 screen 25, design Practice): the Just me home. The free song count, the songs to keep practising,
/// the person's setlist with Start stage mode, and a card to play with others.
struct PracticeScreen: View {
    var onOpen: (String) -> Void
    var onStage: () -> Void
    var onGroups: (FirstRunStep) -> Void

    @Environment(ChurchStore.self) private var store
    @State private var showPlus = false
    @State private var editingSetlist = false

    /// Their own songs first, then the traditional starter songs, then the hymns, up to five.
    private var practising: [Song] {
        let folk: Set = ["wayfaring", "scarborough", "river-pray", "rising-sun", "saints"]
        let rest = store.songs.filter { $0.own != true }
        return Array((store.songs.filter { $0.own == true } + rest.filter { folk.contains($0.id) } + rest.filter { !folk.contains($0.id) }).prefix(5))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                Text("Your songs").peText(.overline, color: PEColor.accent)
                freeSongs
                if store.songs.isEmpty {
                    PECard(variant: .tint) {
                        Text("No songs yet. Tap Add song in the Library, or turn on Starter songs in Settings.").peText(.body)
                    }
                } else {
                    PEListGroup(header: "Keep practising", inset: false) {
                        ForEach(practising) { song in
                            PESongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                                      starter: song.starter, combined: song.combined, ready: store.isReady(song.id)) { onOpen(song.id) }
                        }
                    }
                }
                setlistCard
                playWithOthers
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
        }
        .peScreenBackground()
        .navigationTitle("Practice")
        .peSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .peSheet(isPresented: $editingSetlist, detent: .large, takesTyping: true) { SetlistEditorSheet { editingSetlist = false } }
    }

    // MARK: Free songs

    @ViewBuilder private var freeSongs: some View {
        if store.hasPlus {
            PECard {
                Text("Plus: unlimited songs of your own").peText(.headline).accessibilityIdentifier("free-songs-count")
            }
        } else {
            let used = store.ownSongCount, limit = ChurchStore.freeSongLimit
            PECard {
                VStack(alignment: .leading, spacing: PESpace.s4) {
                    Text("\(min(used, limit)) of \(limit) free songs").peText(.headline).accessibilityIdentifier("free-songs-count")
                    GeometryReader { box in
                        ZStack(alignment: .leading) {
                            Capsule().fill(PEColor.surfaceSunken)
                            Capsule().fill(PEColor.accent).frame(width: box.size.width * CGFloat(min(used, limit)) / CGFloat(limit))
                        }
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
                    if used >= limit { Text("All 30 are used. Plus adds more.").peText(.subhead, color: PEColor.textSecondary) }
                    Button { showPlus = true } label: {
                        Text("More with Plus").font(PEFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PEColor.accent)
                            .frame(minHeight: PELayout.hitMin, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(PEPressStyle())
                }
            }
        }
    }

    // MARK: Setlist

    private var setlistCard: some View {
        let songs = store.setlistSongs
        return PEListGroup(header: "Setlists", inset: false) {
            PECard {
                VStack(alignment: .leading, spacing: PESpace.s4) {
                    if songs.isEmpty {
                        Text("No setlist yet").peText(.headline)
                        Text("Pick the songs you play together, in order, then play them in stage mode.").peText(.subhead, color: PEColor.textSecondary)
                        PEButton(title: "Build setlist", variant: .tinted, icon: "plus", full: true) { editingSetlist = true }
                            .accessibilityIdentifier("build-setlist")
                    } else {
                        Text(store.setlist.name).peText(.headline)
                        Text(ChurchStore.setlistSummary(count: songs.count)).peText(.subhead, color: PEColor.textSecondary)
                        PEButton(title: "Start stage mode", size: .lg, icon: "play", full: true, action: onStage)
                        PEButton(title: "Edit setlist", variant: .plain, full: true) { editingSetlist = true }
                    }
                }
            }
        }
    }

    // MARK: Play with others

    private var playWithOthers: some View {
        PECard(variant: .tint) {
            VStack(alignment: .leading, spacing: PESpace.s4) {
                Text("Play with others").peText(.headline)
                Text("Start a church team, or join one with a code. Joining is always free.").peText(.subhead, color: PEColor.textSecondary)
                PEButton(title: "Start a church team", variant: .tinted, full: true) { onGroups(.create) }
                PEButton(title: "Join with a code", variant: .plain, full: true) { onGroups(.join) }
            }
        }
    }
}

/// Name the setlist and pick its songs in order. Tapping a song adds it at the end or takes it out.
struct SetlistEditorSheet: View {
    var onClose: () -> Void
    @Environment(ChurchStore.self) private var store
    @State private var draft = PersonalSetlist()

    var body: some View {
        PESheetContent(title: "Setlist", onClose: onClose) {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                PETextField(label: "Name", placeholder: "Open mic, Friday", text: $draft.name).autocorrectionDisabled().submitLabel(.done).accessibilityIdentifier("setlist-name")
                PEListGroup(header: "Songs", footer: "Songs play in the order you tap them.", inset: false) {
                    ForEach(store.songs) { song in
                        let place = draft.songIDs.firstIndex(of: song.id)
                        PEListRow(title: song.title, subtitle: place.map { "Song \($0 + 1)" } ?? song.artist, accessory: place == nil ? .none : .check) {
                            if let place { draft.songIDs.remove(at: place) } else { draft.songIDs.append(song.id) }
                        }
                        .accessibilityIdentifier("setlist-pick-\(song.id)")
                    }
                }
            }
        } footer: {
            PEButton(title: "Save setlist", size: .lg, full: true) { store.saveSetlist(draft); onClose() }.accessibilityIdentifier("save-setlist")
        }
        .onAppear { draft = store.setlist; if draft.name == "My setlist" && draft.songIDs.isEmpty { draft.name = "" } }
    }
}

/// Groups for a Just me player (PRD screen 32): only the card for playing with others.
struct JustMeGroupsScreen: View {
    var onGroups: (FirstRunStep) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                PECard {
                    VStack(alignment: .leading, spacing: PESpace.s4) {
                        Text("Play with others").peText(.headline)
                        Text("Start a church team, or join a group with a code. Joining is always free.").peText(.subhead, color: PEColor.textSecondary)
                        PEButton(title: "Create a church team", size: .lg, full: true) { onGroups(.create) }
                        PEButton(title: "Join with a code", variant: .secondary, size: .lg, full: true) { onGroups(.join) }
                    }
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
        }
        .peScreenBackground()
        .navigationTitle("Groups")
    }
}
