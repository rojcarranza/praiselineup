import SwiftUI

/// Import review (PRE-9 piece 5): the songs the picked files hold, one per CCLI number, and the files the app could not read
/// fully, which are named here and never saved. Save adds the new songs to the church's library.
struct ImportReviewScreen: View {
    /// Where the songs go: what the person picked when the import started, not what a later plus tap left in the store.
    var target: AddTarget
    var onSaved: ([Song]) -> Void
    @Environment(ChurchStore.self) private var store
    @Environment(LeaveGate.self) private var gate
    @State private var review: ImportReview
    @State private var showPlus = false
    /// Every song read off a picture opens on the check page before the review.
    @State private var walk: PictureCheckWalk
    /// The picture songs as the walk began: fixed, so a song the editor saves does not shift the pages after it.
    private let checkSongs: [ImportSong]
    /// The picture song being edited in the song editor, which saves it itself.
    @State private var editing: ImportSong?

    init(review: ImportReview, target: AddTarget = .mine, onSaved: @escaping ([Song]) -> Void) {
        self.target = target
        _review = State(initialValue: review)
        checkSongs = review.pictureSongs
        _walk = State(initialValue: PictureCheckWalk(songIDs: review.pictureSongs.map(\.id)))
        self.onSaved = onSaved
    }

    private var newSongs: [Song] { review.newSongs }

    private var summary: String { review.summary }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                Text(summary).plText(.body, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                if !review.songs.isEmpty {
                    PLLazyListGroup(header: String(localized: "Songs (\(review.songs.count))"), inset: false, items: review.songs) { item in
                        PLListRow(title: item.song.title, subtitle: subtitle(item)) {
                            if item.alreadyInLibrary {
                                PLBadge(text: "In library", tone: .neutral, compact: true)
                            } else if item.savedByEditor {
                                PLBadge(text: "Saved", tone: .neutral, compact: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    } empty: {
                        EmptyView()
                    }
                }
                if !review.unreadable.isEmpty {
                    PLListGroup(
                        header: String(localized: "Could not read fully (\(review.unreadable.count))"),
                        footer:
                            "These files are left out so no song is saved with its chords missing. Open them in the app that made them and save the chord sheet again, or type the song.",
                        inset: false, separatorInset: 58
                    ) {
                        ForEach(review.unreadable) { file in
                            PLListRow(
                                icon: "circle-alert", tile: .warning, title: file.fileName,
                                subtitle: file.problems.joined(separator: " · ")
                            )
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s6)
        }
        .navigationTitle("Import songs")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !newSongs.isEmpty {
                PLButton(title: String(localized: "Save \(newSongs.count) songs"), size: .lg, icon: "check", full: true) {
                    // A Just me player saves up to their 30 free songs; the rest wait behind the Plus offer.
                    let saved = newSongs.filter { store.add($0, to: target) }
                    if saved.count < newSongs.count { showPlus = true } else { onSaved(saved) }
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.vertical, PLSpace.s4)
                .background(PLColor.bgApp.opacity(0.94))
            }
        }
        .plScreenBackground()
        .plSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .holdsUnsavedWork(.importReview, !newSongs.isEmpty, in: gate)
        .plFullScreenCover(isPresented: Binding(get: { walk.phase != .reviewing }, set: { if !$0 { walk.skipToReview() } })) {
            NavigationStack {
                PictureCheckScreen(
                    songs: checkSongs, walk: walk,
                    onLooksRight: { walk.looksRight() },
                    onEdit: {
                        walk.edit()
                        editing = $0
                    },
                    onSkip: { walk.skipToReview() }
                )
                .plFullScreenCover(item: $editing) { item in
                    NavigationStack {
                        SongEditorScreen(
                            songID: nil, starting: item.song, target: target,
                            onSaved: { saved in
                                // The editor saved it: it leaves the check, and the walk goes on with the rest.
                                if let i = review.songs.firstIndex(where: { $0.id == item.id }) {
                                    review.songs[i].song = saved
                                    review.songs[i].savedByEditor = true
                                    review.songs[i].picture = nil
                                }
                                walk.editorSaved()
                                editing = nil
                            },
                            cancelsWith: {
                                walk.editorCancelled()
                                editing = nil
                            })
                    }
                }
            }
        }
    }

    /// "Matt Redman · Key C · also in G · 2 files"
    private func subtitle(_ item: ImportSong) -> String {
        var parts: [String] = []
        if !item.song.artist.isEmpty { parts.append(item.song.artist) }
        parts.append(String(localized: "Key \(item.song.key)"))
        if !item.otherKeys.isEmpty { parts.append(String(localized: "also in \(item.otherKeys.joined(separator: ", "))")) }
        if item.files.count > 1 { parts.append(String(localized: "\(item.files.count) files")) }
        return parts.joined(separator: " · ")
    }
}
