import SwiftUI

/// Import review (PRE-9 piece 5): the songs the picked files hold, one per CCLI number, and the files the app could not read
/// fully, which are named here and never saved. Save adds the new songs to the church's library.
struct ImportReviewScreen: View {
    var onSaved: ([Song]) -> Void
    @Environment(ChurchStore.self) private var store
    @State private var review: ImportReview
    @State private var showPlus = false
    /// Every song read off a picture opens on the check page before the review.
    @State private var checking: Bool
    /// The picture song being edited in the song editor, which saves it itself.
    @State private var editing: ImportSong?

    init(review: ImportReview, onSaved: @escaping ([Song]) -> Void) {
        _review = State(initialValue: review)
        _checking = State(initialValue: !review.pictureSongs.isEmpty)
        self.onSaved = onSaved
    }

    private var newSongs: [Song] { review.newSongs }

    private var summary: String {
        var parts = ["\(review.fileCount) \(review.fileCount == 1 ? "file" : "files") read."]
        if newSongs.isEmpty {
            parts.append(review.songs.isEmpty ? "No song to save." : "Every song is already in your library.")
        } else {
            parts.append("\(newSongs.count) \(newSongs.count == 1 ? "song" : "songs") to save" + (review.alreadyCount > 0 ? ", \(review.alreadyCount) already in your library." : "."))
        }
        if !review.unreadable.isEmpty {
            parts.append("\(review.unreadable.count) \(review.unreadable.count == 1 ? "file" : "files") could not be read fully and \(review.unreadable.count == 1 ? "is" : "are") not saved.")
        }
        return parts.joined(separator: " ")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                Text(summary).peText(.body, color: PEColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                if !review.songs.isEmpty {
                    PEListGroup(header: "Songs (\(review.songs.count))", inset: false) {
                        ForEach(review.songs) { item in
                            PEListRow(title: item.song.title, subtitle: subtitle(item)) {
                                if item.alreadyInLibrary { PEBadge(text: "In library", tone: .neutral, compact: true) }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if !review.unreadable.isEmpty {
                    PEListGroup(header: "Could not read fully (\(review.unreadable.count))",
                                footer: "These files are left out so no song is saved with its chords missing. Open them in the app that made them and save the chord sheet again, or type the song.",
                                inset: false, separatorInset: 58) {
                        ForEach(review.unreadable) { file in
                            PEListRow(icon: "circle-alert", iconBg: PEColor.warning, title: file.fileName,
                                      subtitle: file.problems.joined(separator: " · "))
                                .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s6)
        }
        .navigationTitle("Import songs")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !newSongs.isEmpty {
                PEButton(title: "Save \(newSongs.count) \(newSongs.count == 1 ? "song" : "songs")", size: .lg, icon: "check", full: true) {
                    // A Just me player saves up to their 30 free songs; the rest wait behind the Plus offer.
                    let saved = newSongs.filter { store.add($0) }
                    if saved.count < newSongs.count { showPlus = true } else { onSaved(saved) }
                }
                .padding(.horizontal, PELayout.screenMargin).padding(.vertical, PESpace.s4)
                .background(PEColor.bgApp.opacity(0.94))
            }
        }
        .peScreenBackground()
        .peSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .fullScreenCover(isPresented: $checking) {
            NavigationStack {
                PictureCheckScreen(songs: review.pictureSongs, onEdit: { editing = $0 }, onDone: { checking = false })
                    .fullScreenCover(item: $editing) { item in
                        NavigationStack {
                            SongEditorScreen(songID: nil, starting: item.song, onSaved: { saved in
                                // The editor saved it: it leaves the import, and the check goes on with the rest.
                                if let i = review.songs.firstIndex(where: { $0.id == item.id }) { review.songs[i].song = saved; review.songs[i].alreadyInLibrary = true; review.songs[i].picture = nil }
                                editing = nil
                                if review.pictureSongs.isEmpty { checking = false }
                            })
                            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Cancel") { editing = nil } } }
                        }
                    }
            }
            .environment(store)
        }
    }

    /// "Matt Redman · Key C · also in G · 2 files"
    private func subtitle(_ item: ImportSong) -> String {
        var parts: [String] = []
        if !item.song.artist.isEmpty { parts.append(item.song.artist) }
        parts.append("Key \(item.song.key)")
        if !item.otherKeys.isEmpty { parts.append("also in \(item.otherKeys.joined(separator: ", "))") }
        if item.files.count > 1 { parts.append("\(item.files.count) files") }
        return parts.joined(separator: " · ")
    }
}
