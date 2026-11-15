import SwiftUI

/// Listen: hear the song you practise in your own Spotify and copy how it is played or sung.
/// A connected account searches the title, picks a recording once (remembered on this device) and plays it here with the chart on screen;
/// everyone else opens the Spotify app from a search or a link this device remembers for the song.
struct ListenSheet: View {
    let song: Song
    var onClose: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(ChurchStore.self) private var church
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    @State private var remembered: URL?
    @State private var track: SpotifyTrack?
    @State private var pasted = ""
    @State private var rejected = false
    @State private var results: [SpotifyTrack] = []
    @State private var choosing = false
    @State private var searching = false
    @State private var problem: String?
    /// The running title search: a newer search or leaving the sheet cancels it, so an old answer never replaces newer results.
    @State private var searchTask: Task<Void, Never>?
    private let store = RememberedRecordings()

    private var openTarget: URL { SpotifyListen.url(title: song.title, remembered: track?.link ?? remembered) }
    private var playable: Bool { store.playableURI(for: song.id) != nil }

    var body: some View {
        PLSheetContent(title: "Listen", onClose: onClose) {
            VStack(alignment: .leading, spacing: 16) {
                let linked = ReferenceLink.links(church.lineup(for: church.thisSunday.id).entries.first { $0.songID == song.id }?.links)
                if !linked.isEmpty {
                    Text("Reference links for this Sunday").plText(.footnote, color: PLColor.textSecondary)
                    ReferenceLinkRow(links: linked)
                }
                if spotify.isConnected {
                    connected
                } else {
                    AppleMusicListen(song: song, onClose: onClose)
                    anyone
                }
            }
            .padding(.top, 4)
        }
        .onAppear {
            remembered = store.link(for: song.id); track = store.track(for: song.id)
            if spotify.isConnected && !playable { startSearch() }
        }
        .onDisappear { searchTask?.cancel() }
    }

    // MARK: Connected: play here

    @ViewBuilder private var connected: some View {
        if choosing || !playable {
            picker
        } else {
            Text("Plays your saved recording of \(song.title) from your Spotify, with the chart still on screen.").plText(.callout, color: PLColor.textSecondary)
            if let track {
                RecordingRow(title: track.title, artist: track.artist)
            } else if let remembered {
                Text(remembered.absoluteString).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).truncationMode(.middle)
            }
            PLButton(title: "Play here", icon: "play", full: true) { playSaved() }.accessibilityIdentifier("listen-play")
            if let problem { Text(problem).plText(.footnote, color: PLColor.danger) }
            HStack(spacing: 10) {
                PLButton(title: "Change recording", variant: .secondary, size: .sm) { choosing = true; startSearch() }.accessibilityIdentifier("listen-change")
                PLButton(title: "Open in Spotify", variant: .secondary, size: .sm) { openURL(openTarget) }.accessibilityIdentifier("listen-open")
                PLButton(title: "Forget", variant: .plain, size: .sm) { forget() }.accessibilityIdentifier("listen-forget")
            }
        }
    }

    @ViewBuilder private var picker: some View {
        Text(searching ? "Looking for \(song.title) in Spotify…" : "Pick the recording to copy. The artist line on the chart lists the writers, so check who performs it.")
            .plText(.callout, color: PLColor.textSecondary)
        if let problem { Text(problem).plText(.footnote, color: PLColor.danger) }
        VStack(spacing: 0) {
            ForEach(results) { result in
                Button { pick(result) } label: { RecordingRow(title: result.title, artist: result.artist).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(PLRowPressStyle())
                    .accessibilityIdentifier("listen-result")
            }
        }
        if !searching && results.isEmpty && problem == nil { Text("Nothing found for that title.").plText(.footnote, color: PLColor.textSecondary) }
        if choosing && playable { PLButton(title: "Keep the saved recording", variant: .plain, size: .sm) { choosing = false } }
        PLButton(title: "Open in Spotify", variant: .secondary, full: true) { openURL(openTarget) }.accessibilityIdentifier("listen-open")
    }

    private func startSearch() {
        searchTask?.cancel()
        results = []
        searchTask = Task { await search() }
    }

    private func search() async {
        searching = true; problem = nil
        defer { if !Task.isCancelled { searching = false } }
        do {
            let token = try await spotify.validAccessToken()
            let (data, status) = try await SpotifyAccount.liveTransport(SpotifySearch.request(title: song.title, token: token))
            guard status == 200 else { if Task.isCancelled { return }; problem = String(localized: "Spotify did not answer. Try again."); return }
            if !Task.isCancelled { results = SpotifySearch.tracks(from: data) }
        } catch let failure as SpotifyFailure {
            if !Task.isCancelled { problem = failure.message }
        } catch {
            if !Task.isCancelled { problem = String(localized: "Could not reach Spotify. Check your connection and try again.") }
        }
    }

    private func pick(_ result: SpotifyTrack) {
        store.setTrack(result, for: song.id)
        track = result; choosing = false
        playSaved()
    }

    private func playSaved() {
        guard let uri = store.playableURI(for: song.id) else { return }
        searchTask?.cancel()
        Task { await playback.play(uri: uri, songID: song.id, account: spotify) }
        onClose()
    }

    // MARK: Everyone else: open the Spotify app

    @ViewBuilder private var anyone: some View {
        Text(remembered == nil
             ? "Hear \(song.title) in your own Spotify and copy how it is played or sung."
             : "Opens the recording you saved for this song in Spotify.")
            .plText(.callout, color: PLColor.textSecondary)
        PLButton(title: "Open in Spotify", icon: "play", full: true) { openURL(openTarget) }
            .accessibilityIdentifier("listen-open")
        if spotify.isAvailable {
            Text("Connect Spotify in Settings to play it inside PraiseLineup, with the chart on screen.").plText(.footnote, color: PLColor.textSecondary)
        }
        if let remembered {
            HStack(spacing: 10) {
                Text(remembered.absoluteString).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PLButton(title: "Forget", variant: .secondary, size: .sm) { forget() }.accessibilityIdentifier("listen-forget")
            }
        } else {
            PLTextField(label: "Already know the recording? Paste its Spotify link.", placeholder: "open.spotify.com/track/…", text: $pasted,
                        helper: "Kept on this device only.", error: rejected ? "That is not a Spotify link." : nil)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            PLButton(title: "Save link", variant: .secondary, full: true) { save() }
                .disabled(pasted.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("listen-save")
        }
    }

    private func save() {
        guard let url = SpotifyListen.parse(pasted) else { rejected = true; return }
        store.set(url, for: song.id)
        remembered = url; pasted = ""; rejected = false
    }

    private func forget() {
        store.set(nil, for: song.id); store.setTrack(nil, for: song.id)
        remembered = nil; track = nil; results = []; choosing = false
        if spotify.isConnected { startSearch() }
    }
}
