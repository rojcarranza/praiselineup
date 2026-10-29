import SwiftUI

/// Library (PRD 7.2): search by title, artist or key; All, Church and Starter; the song count; Add song.
struct LibraryScreen: View {
    /// The song open beside the list on iPad.
    var selection: String?
    var onOpen: (LibraryRoute) -> Void

    @Environment(ChurchStore.self) private var store
    @State private var query = ""
    @State private var filter = "All"
    @State private var showAdd = false

    static func matches(_ song: Song, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if song.title.localizedCaseInsensitiveContains(q) || song.artist.localizedCaseInsensitiveContains(q) { return true }
        return q.count <= 2 && KeyNames.normalized(q) == song.key
    }

    private var songs: [Song] {
        store.songs.filter { song in
            switch filter {
            case "Church": !song.starter
            case "Starter": song.starter
            default: true
            }
        }.filter { Self.matches($0, query: query) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: PESpace.s5) {
                PESearchField(text: $query, placeholder: "Title, artist or key")
                PESegmentedControl(["All", "Church", "Starter"], selection: $filter, compact: true)
                PEListGroup(header: "\(songs.count) song\(songs.count == 1 ? "" : "s")", inset: false) {
                    ForEach(songs) { song in
                        PESongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                                  starter: song.starter, combined: song.combined, ready: store.isReady(song.id) ? true : nil) { onOpen(.song(song.id)) }
                            .background(selection == song.id ? PEColor.surfaceSunken : .clear)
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
        .background(PEColor.bgApp)
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PEIconButton(icon: "plus", variant: .tinted, size: 36, label: "Add song") { showAdd = true }
            }
            .sharedBackgroundVisibility(.hidden) // the design's plain tinted circle, not a circle inside the bar's glass
        }
        .peSheet(isPresented: $showAdd, detent: .auto) {
            AddSongSheet(onCombine: { showAdd = false; onOpen(.combine) }, onClose: { showAdd = false })
        }
    }
}

/// Add song: the three ways in; typing and importing come with later builds (PRE-9 pieces 5 and 6).
struct AddSongSheet: View {
    var onCombine: () -> Void
    var onClose: () -> Void

    var body: some View {
        PESheetContent(title: "Add song", onClose: onClose) {
            PEListGroup(inset: false, separatorInset: 58) {
                PEListRow(icon: "pencil-line", title: "Type or paste", subtitle: "ChordPro with a live preview · comes with a later build", accessory: .chevron)
                    .opacity(0.5).accessibilityHint("Not available yet")
                PEListRow(icon: "file-down", iconBg: PEColor.palette("sky-500"), title: "Import ChordPro files",
                          subtitle: "From Files or any app that shares ChordPro · comes with a later build", accessory: .chevron)
                    .opacity(0.5).accessibilityHint("Not available yet")
                PEListRow(icon: "layers", iconBg: PEColor.palette("dawn-500"), title: "Combine songs",
                          subtitle: "Take sections from two songs, like one's chorus and another's verses", accessory: .chevron, action: onCombine)
            }
        }
    }
}
