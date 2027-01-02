import AuthenticationServices
import Domain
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
    @Environment(\.webAuthenticationSession) private var webAuthentication
    @Environment(Store.self) private var church
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var apple
    @State private var mode: RecordingMode
    @State private var remembered: URL?
    @State private var track: SpotifyTrack?
    @Drafted("link") private var pasted = ""
    @Environment(\.plSheetLock) private var lock
    @State private var rejected = false
    /// Search, pick, keep and forget for the connected view: one rule, shared with Apple Music's view (PLS-492 change 30).
    @State private var picker: RecordingPickerModel<SpotifyTrack>
    private let store = RememberedRecordings()
    /// Opens on the results with the saved pick kept aside: the strip's Change recording.
    private let startsChanging: Bool

    init(
        song: Song, chartKey: String = "", singerKeys: [String] = [], initialMode: RecordingMode = .recording, startsChanging: Bool = false,
        onClose: @escaping () -> Void
    ) {
        self.song = song
        self.chartKey = chartKey
        self.singerKeys = singerKeys
        self.initialMode = initialMode
        self.onClose = onClose
        self.startsChanging = startsChanging
        // The sheet's first render is already on the choice the caller asked for: a first render on the recording would start the wrong search.
        _mode = State(initialValue: initialMode)
        _picker = State(
            initialValue: RecordingPickerModel(
                version: initialMode, hasSaved: RememberedRecordings().playableURI(for: song.id, mode: initialMode) != nil,
                canSearch: true, changing: startsChanging))
    }

    private var openTarget: URL { SpotifyListen.url(title: song.title, remembered: track?.link ?? remembered) }
    private var playable: Bool { store.playableURI(for: song.id, mode: shownMode) != nil }
    /// A sing-along version plays only here, inside the app, so the choice shows once Spotify or Apple Music can play.
    private var canPlayHere: Bool { spotify.isConnected || apple.access == .ready }
    private var shownMode: RecordingMode { canPlayHere ? mode : .recording }
    private var singAlong: Bool { shownMode == .singAlong }

    var body: some View {
        PLSheetContent(title: "Listen", onClose: onClose) {
            VStack(alignment: .leading, spacing: 16) {
                let linked = ReferenceLink.links(church.lineup(for: church.nextDate.id).entries.first { $0.songID == song.id }?.links)
                if !linked.isEmpty {
                    Text(church.words.isBand ? "Reference links for this gig" : "Reference links for this Sunday").plText(
                        .footnote, color: PLColor.textSecondary)
                    ReferenceLinkRow(links: linked)
                }
                if canPlayHere {
                    PLSegmentedControl(
                        options: [PLOption(value: RecordingMode.recording, label: "Recording"), PLOption(value: RecordingMode.singAlong, label: "Sing-along")],
                        selection: $mode, compact: true
                    )
                    .accessibilityIdentifier("listen-mode")
                }
                if spotify.isConnected {
                    connected
                } else {
                    // Spotify ended its sign-in during a search: Listen says so, and Apple Music's view takes over.
                    if picker.picker.state == .signedOut {
                        Text("Your Spotify sign-in ended. Connect Spotify again.").plText(.footnote, color: PLColor.danger)
                            .accessibilityIdentifier("listen-signed-out")
                    }
                    AppleMusicListen(song: song, mode: shownMode, chartKey: chartKey, singerKeys: singerKeys, startsChanging: startsChanging, onClose: onClose)
                    if !singAlong { anyone } else if picker.picker.state == .signedOut, spotify.isAvailable { connectSpotify }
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
        // Connecting here turns the sheet into the connected view, so its search starts as when the sheet opens connected.
        .onChange(of: spotify.isConnected) { _, connected in
            if connected { picker.send(.opened(version: shownMode, hasSaved: playable, canSearch: true, changing: startsChanging)) }
        }
        .onDisappear { picker.stop() }
    }

    /// Tells the picker how to search Spotify and where a pick is kept.
    private func configure() {
        let songID = song.id
        let title = song.title
        let chartKey = chartKey
        let singerKeys = singerKeys
        let spotify = spotify
        let playback = playback
        let store = store
        let onClose = onClose
        picker.find = { version in
            do {
                let token = try await spotify.validAccessToken()
                return try await RecordingPickerSearch.run(version: version, title: title, chartKey: chartKey, singerKeys: singerKeys) {
                    try await spotify.search(title: $0, token: token)
                }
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
        remembered = store.link(for: song.id)
        track = store.track(for: song.id, mode: shownMode)
    }

    // MARK: Connected: play here

    @ViewBuilder private var connected: some View {
        let state = picker.picker
        if state.version != shownMode {
            EmptyView()
        } else if state.isPicking {
            pickerView(state)
        } else {
            Text(
                singAlong
                    ? "Plays your saved sing-along version of \(song.title) from your Spotify, with the chart still on screen."
                    : "Plays your saved recording of \(song.title) from your Spotify, with the chart still on screen."
            ).plText(.callout, color: PLColor.textSecondary)
            if let track {
                HStack(spacing: 8) {
                    RecordingRow(title: track.title, artist: track.artist, keyLabel: singAlong ? SingAlongKey.read(track.title)?.label : nil)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SpotifyTrackLink(track: track).accessibilityIdentifier("listen-pick-open")
                }
            } else if let remembered, !singAlong {
                Text(remembered.absoluteString).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).truncationMode(.middle)
            }
            PLButton(title: "Play here", icon: "play", full: true) { picker.send(.playTapped) }.accessibilityIdentifier("listen-play")
            HStack(spacing: 10) {
                PLButton(title: singAlong ? "Change version" : "Change recording", variant: .secondary, size: .sm) { picker.send(.changeTapped) }
                    .accessibilityIdentifier("listen-change")
                PLButton(title: "Open in Spotify", variant: .secondary, size: .sm) { openURL(openTarget) }.accessibilityIdentifier("listen-open")
                PLButton(title: "Forget", variant: .plain, size: .sm) {
                    picker.send(.forgot)
                    reload()
                }.accessibilityIdentifier("listen-forget")
            }
        }
    }

    @ViewBuilder private func pickerView(_ state: RecordingPicker<SpotifyTrack>) -> some View {
        let looking = state.isLooking
        Text(
            looking
                ? (singAlong ? "Looking for sing-along versions of \(song.title) in Spotify…" : "Looking for \(song.title) in Spotify…")
                : singAlong
                    ? "Pick a version without the lead singer. Versions in your key come first."
                    : "Pick the recording to copy. The artist line on the chart lists the writers, so check who performs it."
        )
        .plText(.callout, color: PLColor.textSecondary)
        if case .searchFailed(let failure) = state.state {
            Text(failure.message(unreachable: String(localized: "Could not reach Spotify. Check your connection and try again."))).plText(
                .footnote, color: PLColor.danger)
        }
        if case .results(let results) = state.state {
            VStack(spacing: 0) {
                ForEach(results) { result in
                    HStack(spacing: 8) {
                        Button {
                            picker.send(.picked(result.track))
                        } label: {
                            RecordingRow(title: result.track.title, artist: result.track.artist, keyLabel: result.key?.label, match: result.match)
                                .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(PLRowPressStyle())
                        .accessibilityIdentifier("listen-result")
                        SpotifyTrackLink(track: result.track).accessibilityIdentifier("listen-result-open")
                    }
                }
            }
        }
        if state.state == .nothingFound {
            Text(
                singAlong
                    ? "No sing-along version found. The backing band, which plays from the chart in your key, is the way to practise this song without the singer."
                    : "Nothing found for that title."
            ).plText(.footnote, color: PLColor.textSecondary)
                .accessibilityIdentifier("listen-nothing")
        }
        if state.canKeep {
            PLButton(title: singAlong ? "Keep the saved version" : "Keep the saved recording", variant: .plain, size: .sm) { picker.send(.keepTapped) }
        }
        PLButton(title: "Open in Spotify", variant: .secondary, full: true) { openURL(openTarget) }.accessibilityIdentifier("listen-open")
    }

    // MARK: Everyone else: open the Spotify app

    @ViewBuilder private var connectSpotify: some View {
        PLButton(title: spotify.isConnecting ? "Connecting…" : "Connect Spotify", variant: .secondary, full: true) {
            Task { await spotify.connect(using: webAuthentication) }
        }
        .disabled(spotify.isConnecting).accessibilityIdentifier("listen-connect")
        if let problem = spotify.problem { Text(problem.message).plText(.footnote, color: PLColor.danger).accessibilityIdentifier("listen-connect-problem") }
        Button {
            openURL(PLContact.termsOfUse)
        } label: {
            Text("Connecting Spotify means agreeing to the terms of use.").plText(.footnote, color: PLColor.accent)
                .frame(maxWidth: .infinity, minHeight: PLLayout.hitMin, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(scale: 1))
        .accessibilityHint("Opens the terms of use")
        .accessibilityIdentifier("listen-terms")
    }

    @ViewBuilder private var anyone: some View {
        Text(
            remembered == nil
                ? "Hear \(song.title) in your own Spotify and copy how it is played or sung."
                : "Opens the recording you saved for this song in Spotify."
        )
        .plText(.callout, color: PLColor.textSecondary)
        PLButton(title: "Open in Spotify", icon: "play", full: true) { openURL(openTarget) }
            .accessibilityIdentifier("listen-open")
        if spotify.isAvailable {
            Text("Connect Spotify to play it inside PraiseLineup, with the chart on screen.").plText(.footnote, color: PLColor.textSecondary)
            connectSpotify
        }
        if let remembered {
            HStack(spacing: 10) {
                Text(remembered.absoluteString).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PLButton(title: "Forget", variant: .secondary, size: .sm) { forget() }.accessibilityIdentifier("listen-forget")
            }
        } else {
            PLTextField(
                label: "Already know the recording? Paste its Spotify link.", placeholder: "open.spotify.com/track/…", text: $pasted,
                helper: "Kept on this device only.", error: rejected ? "That is not a Spotify link." : nil
            )
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            PLButton(title: "Save link", variant: .secondary, full: true) { save() }
                .disabled(pasted.trimmingCharacters(in: .whitespaces).isEmpty || lock != nil).accessibilityIdentifier("listen-save")
        }
    }

    private func save() {
        guard let url = SpotifyListen.parse(pasted) else {
            rejected = true
            return
        }
        store.set(url, for: song.id)
        remembered = url
        pasted = ""
        rejected = false
    }

    private func forget() {
        store.forgetSpotify(for: song.id, mode: .recording)
        reload()
    }
}

/// Spotify's icon at the end of a row that shows one of its tracks, as a button that opens that track in Spotify: Spotify's Developer Policy
/// (II.4) asks that its metadata carry its mark and link back to it. A tap on the rest of the row still picks the track.
struct SpotifyTrackLink: View {
    let track: SpotifyTrack
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let link = track.link {
            Button {
                openURL(link)
            } label: {
                Image("SpotifyMark").resizable().frame(width: 24, height: 24)
                    .frame(width: PLLayout.hitMin, height: PLLayout.hitMin).contentShape(Rectangle())
            }
            .buttonStyle(PLPressStyle())
            .accessibilityLabel("Open \(track.title) in Spotify")
        }
    }
}
