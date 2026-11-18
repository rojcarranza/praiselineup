import SwiftUI

/// Listen: hear the song you practise in your own Spotify and copy how it is played or sung.
/// A connected account searches the title, picks a recording once (remembered on this device) and plays it here with the chart on screen;
/// everyone else opens the Spotify app from a search or a link this device remembers for the song.
struct ListenSheet: View {
    let song: Song
    /// The key the chart shows, and the keys the song lists for its singers: versions in them sort first.
    var chartKey = ""
    var singerKeys: [String] = []
    /// Which pick the sheet opens on: the strip's switch opens the sing-along choice when the song has none yet.
    var initialMode: RecordingMode = .recording
    var onClose: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(ChurchStore.self) private var church
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(RecordingSession.self) private var session
    @State private var mode: RecordingMode
    @State private var remembered: URL?
    @State private var track: SpotifyTrack?
    @State private var pasted = ""
    @State private var rejected = false
    /// Search, pick, keep and forget for the connected view: one rule, shared with Apple Music's view (PLS-492 change 30).
    @State private var picker: RecordingPickerModel<SpotifyTrack>
    private let store = RememberedRecordings()
    /// Opens on the results with the saved pick kept aside: the strip's Change recording.
    private let startsChanging: Bool

    init(song: Song, chartKey: String = "", singerKeys: [String] = [], initialMode: RecordingMode = .recording, startsChanging: Bool = false, onClose: @escaping () -> Void) {
        self.song = song; self.chartKey = chartKey; self.singerKeys = singerKeys; self.initialMode = initialMode; self.onClose = onClose
        self.startsChanging = startsChanging
        // The sheet's first render is already on the choice the caller asked for: a first render on the recording would start the wrong search.
        _mode = State(initialValue: initialMode)
        _picker = State(initialValue: RecordingPickerModel(version: initialMode, hasSaved: RememberedRecordings().playableURI(for: song.id, mode: initialMode) != nil,
                                                           canSearch: true, changing: startsChanging))
    }

    private var openTarget: URL {
        // A sing-along version is never found by the recording's pasted link: with no pick yet, Spotify searches for one.
        singAlong ? (track?.link ?? SpotifyListen.url(title: SingAlong.queries(title: song.title)[1], remembered: nil))
                  : SpotifyListen.url(title: song.title, remembered: track?.link ?? remembered)
    }
    private var playable: Bool { store.playableURI(for: song.id, mode: shownMode) != nil }
    /// A sing-along version plays only here, inside the app, so the choice shows once Spotify or Apple Music can play.
    private var canPlayHere: Bool { spotify.isConnected || apple.access == .ready }
    private var shownMode: RecordingMode { canPlayHere ? mode : .recording }
    private var singAlong: Bool { shownMode == .singAlong }

    var body: some View {
        PLSheetContent(title: "Listen", onClose: onClose) {
            VStack(alignment: .leading, spacing: 16) {
                let linked = ReferenceLink.links(church.lineup(for: church.thisSunday.id).entries.first { $0.songID == song.id }?.links)
                if !linked.isEmpty {
                    Text("Reference links for this Sunday").plText(.footnote, color: PLColor.textSecondary)
                    ReferenceLinkRow(links: linked)
                }
                if canPlayHere {
                    PLSegmentedControl(options: [PLOption(value: RecordingMode.recording, label: "Recording"), PLOption(value: RecordingMode.singAlong, label: "Sing-along")],
                                       selection: $mode, compact: true)
                        .accessibilityIdentifier("listen-mode")
                }
                if spotify.isConnected {
                    connected
                } else {
                    // Spotify ended its sign-in during a search: Listen says so, and Apple Music's view takes over.
                    if picker.picker.state == .signedOut {
                        Text("Your Spotify sign-in ended. Connect Spotify again in Settings.").plText(.footnote, color: PLColor.danger)
                            .accessibilityIdentifier("listen-signed-out")
                    }
                    AppleMusicListen(song: song, mode: shownMode, chartKey: chartKey, singerKeys: singerKeys, startsChanging: startsChanging, onClose: onClose)
                    if !singAlong { anyone }
                }
            }
            .padding(.top, 4)
        }
        .onAppear {
            reload()
            configure()
            if spotify.isConnected { picker.send(.opened(version: shownMode, hasSaved: playable, canSearch: true, changing: startsChanging)) }
        }
        .task { await apple.refreshAccess() }
        .onChange(of: shownMode) { _, version in
            reload()
            if spotify.isConnected { picker.send(.versionChanged(version: version, hasSaved: playable)) }
        }
        .onChange(of: picker.picker) { _, _ in reload() }
        .onDisappear { picker.stop() }
    }

    /// Tells the picker how to search Spotify and where a pick is kept.
    private func configure() {
        let songID = song.id, title = song.title, chartKey = chartKey, singerKeys = singerKeys
        let spotify = spotify, playback = playback, store = store, onClose = onClose
        picker.find = { version in
            do {
                return try await RecordingPickerSearch.run(version: version, title: title, chartKey: chartKey, singerKeys: singerKeys) { try await spotify.search(title: $0) }
            } catch SpotifyFailure.signedOut {
                throw RecordingPickerError.signedOut
            } catch let failure as SpotifyFailure {
                throw RecordingPickerError.failed(.service(failure.message))
            }
        }
        picker.perform = { effect in
            switch effect {
            case .save(let track, let version): store.setTrack(track, for: songID, mode: version)
            case .forget(let version): store.forgetSpotify(for: songID, mode: version)
            case .playSaved(let version):
                guard let uri = store.playableURI(for: songID, mode: version) else { return }
                store.setMode(version, for: songID)
                Task { await playback.play(uri: uri, songID: songID, mode: version, account: spotify) }
                onClose()
            case .search: break
            }
        }
    }

    private func reload() {
        remembered = store.link(for: song.id); track = store.track(for: song.id, mode: shownMode)
    }

    // MARK: Connected: play here

    @ViewBuilder private var connected: some View {
        let state = picker.picker
        if state.version != shownMode {
            EmptyView()
        } else if state.isPicking {
            pickerView(state)
        } else {
            Text(singAlong ? "Plays your saved sing-along version of \(song.title) from your Spotify, with the chart still on screen."
                 : "Plays your saved recording of \(song.title) from your Spotify, with the chart still on screen.").plText(.callout, color: PLColor.textSecondary)
            if let track {
                RecordingRow(title: track.title, artist: track.artist, keyLabel: singAlong ? SingAlongKey.read(track.title)?.label : nil)
            } else if let remembered, !singAlong {
                Text(remembered.absoluteString).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).truncationMode(.middle)
            }
            PLButton(title: "Play here", icon: "play", full: true) { picker.send(.playTapped) }.accessibilityIdentifier("listen-play")
            if let message = session.phase(for: song.id).message { Text(message).plText(.footnote, color: PLColor.danger) }
            HStack(spacing: 10) {
                PLButton(title: singAlong ? "Change version" : "Change recording", variant: .secondary, size: .sm) { picker.send(.changeTapped) }.accessibilityIdentifier("listen-change")
                PLButton(title: "Open in Spotify", variant: .secondary, size: .sm) { openURL(openTarget) }.accessibilityIdentifier("listen-open")
                PLButton(title: "Forget", variant: .plain, size: .sm) { picker.send(.forgot); reload() }.accessibilityIdentifier("listen-forget")
            }
        }
    }

    @ViewBuilder private func pickerView(_ state: RecordingPicker<SpotifyTrack>) -> some View {
        let looking = state.state == .looking || state.state == .cannotSearchYet(changing: state.hasSaved)
        Text(looking ? (singAlong ? "Looking for sing-along versions of \(song.title) in Spotify…" : "Looking for \(song.title) in Spotify…")
             : singAlong ? "Pick a version without the lead singer. Versions in your key come first." : "Pick the recording to copy. The artist line on the chart lists the writers, so check who performs it.")
            .plText(.callout, color: PLColor.textSecondary)
        if case .searchFailed(let failure) = state.state {
            Text(failure.message(unreachable: String(localized: "Could not reach Spotify. Check your connection and try again."))).plText(.footnote, color: PLColor.danger)
        }
        if case .results(let results) = state.state {
            VStack(spacing: 0) {
                ForEach(results) { result in
                    Button { picker.send(.picked(result.track)) } label: {
                        RecordingRow(title: result.track.title, artist: result.track.artist, keyLabel: result.key?.label, match: result.match)
                            .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(PLRowPressStyle())
                    .accessibilityIdentifier("listen-result")
                }
            }
        }
        if state.state == .nothingFound {
            Text(singAlong ? "No sing-along version found. The backing band, which plays from the chart in your key, is the way to practise this song without the singer."
                 : "Nothing found for that title.").plText(.footnote, color: PLColor.textSecondary)
                .accessibilityIdentifier("listen-nothing")
        }
        // A pasted link that cannot play here (an album, a playlist) still opens in Spotify: Listen names it and lets it go.
        if let remembered, track == nil, !singAlong, !state.hasSaved {
            HStack(spacing: 10) {
                Text(remembered.absoluteString).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PLButton(title: "Forget", variant: .secondary, size: .sm) { picker.send(.forgot); reload() }.accessibilityIdentifier("listen-forget")
            }
        }
        if state.canKeep { PLButton(title: singAlong ? "Keep the saved version" : "Keep the saved recording", variant: .plain, size: .sm) { picker.send(.keepTapped) } }
        PLButton(title: "Open in Spotify", variant: .secondary, full: true) { openURL(openTarget) }.accessibilityIdentifier("listen-open")
    }

    // MARK: Everyone else: open the Spotify app

    @ViewBuilder private var anyone: some View {
        Text(remembered == nil && track == nil
             ? "Hear \(song.title) in your own Spotify and copy how it is played or sung."
             : "Opens the recording you saved for this song in Spotify.")
            .plText(.callout, color: PLColor.textSecondary)
        PLButton(title: "Open in Spotify", icon: "play", full: true) { openURL(openTarget) }
            .accessibilityIdentifier("listen-open")
        if spotify.isAvailable {
            Text("Connect Spotify in Settings to play it inside PraiseLineup, with the chart on screen.").plText(.footnote, color: PLColor.textSecondary)
        }
        if let track {
            // Not connected, a pick saved earlier still opens in Spotify: Listen names it and lets it go.
            HStack(spacing: 10) {
                RecordingRow(title: track.title, artist: track.artist).frame(maxWidth: .infinity, alignment: .leading)
                PLButton(title: "Forget", variant: .secondary, size: .sm) { forget() }.accessibilityIdentifier("listen-forget")
            }
        } else if let remembered {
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
        store.forgetSpotify(for: song.id, mode: .recording)
        reload()
    }
}
