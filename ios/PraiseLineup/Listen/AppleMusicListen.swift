import Domain
import MusicKit
import SwiftUI

/// Listen for everyone who has not connected Spotify: the song's recording from the person's own Apple Music, played here with the chart on screen.
/// Same pick-once flow as Spotify: search the title, up to 10 results with the performer, the pick is remembered on this device.
struct AppleMusicListen: View {
    let song: Domain.Song
    /// Which of the song's two picks this shows: the recording, or its sing-along version.
    var mode: RecordingMode = .recording
    var chartKey = ""
    var singerKeys: [String] = []
    /// Opens on the results with the saved pick kept aside: the strip's Change recording.
    var startsChanging = false
    var onClose: () -> Void
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(RecordingSession.self) private var session
    @Environment(\.openURL) private var openURL
    /// Search, pick, keep and forget: one rule, shared with the Spotify view (PLS-492 change 30).
    @State private var picker: RecordingPickerModel<AppleMusicTrack>
    @State private var offering = false
    private let store = RememberedRecordings()

    init(
        song: Domain.Song, mode: RecordingMode = .recording, chartKey: String = "", singerKeys: [String] = [], startsChanging: Bool = false,
        onClose: @escaping () -> Void
    ) {
        self.song = song
        self.mode = mode
        self.chartKey = chartKey
        self.singerKeys = singerKeys
        self.startsChanging = startsChanging
        self.onClose = onClose
        // A saved pick is shown from the first render; whether Apple Music can search is read once the view is up.
        _picker = State(
            initialValue: RecordingPickerModel(
                version: mode, hasSaved: RememberedRecordings().appleTrack(for: song.id, mode: mode) != nil,
                canSearch: false, changing: startsChanging))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch apple.access {
            case .unknown:
                EmptyView()
            case .notAsked:
                Text("Hear \(song.title) from your own Apple Music, right here with the chart on screen.").plText(.callout, color: PLColor.textSecondary)
                PLButton(title: "Allow Apple Music", icon: "play", full: true) { Task { await apple.requestAccess() } }
                    .accessibilityIdentifier("listen-apple-allow")
            case .denied:
                Text("Apple Music is off for PraiseLineup. Turn it on in Settings to play \(song.title) here.").plText(.callout, color: PLColor.textSecondary)
                PLButton(title: "Open Settings", variant: .secondary, full: true) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .accessibilityIdentifier("listen-apple-settings")
            case .noSubscription:
                Text("Playing a full song here needs an Apple Music subscription.").plText(.callout, color: PLColor.textSecondary)
                PLButton(title: "See Apple Music plans", icon: "play", full: true) { offering = true }.accessibilityIdentifier("listen-apple-offer")
            case .unreadable:
                Text(
                    "Apple Music did not say whether you have a subscription. Check your connection, open the Music app to accept any terms it shows, then try again."
                ).plText(.callout, color: PLColor.textSecondary)
                PLButton(title: "Try again", variant: .secondary, full: true) { Task { await apple.refreshAccess() } }
                    .accessibilityIdentifier("listen-apple-retry")
            case .ready:
                ready
            }
        }
        .musicSubscriptionOffer(isPresented: $offering, options: .default, onLoadCompletion: { _ in })
        .onChange(of: offering) { _, showing in if !showing { Task { await apple.refreshAccess() } } }
        // Whether Apple Music can search follows its access, so a pick made once access is allowed starts the search at once.
        .onChange(of: apple.access) { _, access in picker.send(.accessChanged(canSearch: access == .ready)) }
        // Restarts when the choice changes, so a slow access check never loads the other choice's pick over this one.
        .task(id: mode) {
            configure()
            let hasSaved = store.appleTrack(for: song.id, mode: mode) != nil
            if picker.picker.version == mode {
                picker.send(.opened(version: mode, hasSaved: hasSaved, canSearch: apple.access == .ready, changing: startsChanging))
            } else {
                picker.send(.versionChanged(version: mode, hasSaved: hasSaved))
            }
            await apple.refreshAccess()
            picker.send(.accessChanged(canSearch: apple.access == .ready))
        }
        .onDisappear { picker.stop() }
    }

    private var singAlong: Bool { mode == .singAlong }
    private var track: AppleMusicTrack? { store.appleTrack(for: song.id, mode: mode) }

    /// Tells the picker how to search Apple Music and where a pick is kept.
    private func configure() {
        let songID = song.id
        let title = song.title
        let chartKey = chartKey
        let singerKeys = singerKeys
        let apple = apple
        let store = store
        let onClose = onClose
        picker.find = { version in
            try await RecordingPickerSearch.run(version: version, title: title, chartKey: chartKey, singerKeys: singerKeys) {
                try await apple.search(title: $0)
            }
        }
        picker.perform = { effect in
            switch effect {
            case .save(let track, let version):
                store.setAppleTrack(track, for: songID, mode: version)
                store.setMode(version, for: songID)
            case .forget(let version): store.forgetApple(for: songID, mode: version)
            case .playSaved(let version):
                guard let track = store.appleTrack(for: songID, mode: version) else { return }
                store.setMode(version, for: songID)
                Task { await apple.play(track, songID: songID, mode: version) }
                onClose()
            case .search: break
            }
        }
    }

    @ViewBuilder private var ready: some View {
        let state = picker.picker
        if state.version != mode {
            EmptyView()
        } else if state.isPicking {
            let looking = state.isLooking
            Text(
                looking
                    ? (singAlong ? "Looking for sing-along versions of \(song.title) in Apple Music…" : "Looking for \(song.title) in Apple Music…")
                    : singAlong
                        ? "Pick a version without the lead singer. Versions in your key come first."
                        : "Pick the recording to copy. The artist line on the chart lists the writers, so check who performs it."
            )
            .plText(.callout, color: PLColor.textSecondary)
            if case .searchFailed(let failure) = state.state {
                Text(failure.message(unreachable: String(localized: "Could not reach Apple Music. Check your connection and try again."))).plText(
                    .footnote, color: PLColor.danger)
            }
            if case .results(let results) = state.state {
                VStack(spacing: 0) {
                    ForEach(results) { result in
                        Button {
                            picker.send(.picked(result.track))
                        } label: {
                            RecordingRow(title: result.track.title, artist: result.track.artist, keyLabel: result.key?.label, match: result.match)
                                .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(PLRowPressStyle())
                        .accessibilityIdentifier("listen-result")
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
        } else if let track {
            Text(
                singAlong
                    ? "Plays your saved sing-along version of \(song.title) from your Apple Music, with the chart still on screen."
                    : "Plays your saved recording of \(song.title) from your Apple Music, with the chart still on screen."
            ).plText(.callout, color: PLColor.textSecondary)
            RecordingRow(title: track.title, artist: track.artist, keyLabel: SingAlongKey.read(track.title)?.label)
            PLButton(title: "Play here", icon: "play", full: true) { picker.send(.playTapped) }.accessibilityIdentifier("listen-play")
            if let message = session.phase(for: song.id).message { Text(message).plText(.footnote, color: PLColor.danger) }
            PLFlowLayout(alignment: .center, spacing: 10, lineSpacing: 10) {
                PLButton(title: singAlong ? "Change version" : "Change recording", variant: .secondary, size: .sm) { picker.send(.changeTapped) }
                    .accessibilityIdentifier("listen-change")
                if let link = track.openURL {
                    PLButton(title: "Open in Apple Music", variant: .secondary, size: .sm) { openURL(link) }.accessibilityIdentifier("listen-open-apple")
                }
                PLButton(title: "Forget", variant: .plain, size: .sm) { picker.send(.forgot) }.accessibilityIdentifier("listen-forget")
            }
        }
    }
}

/// One recording in a pick list or a saved row: the title and who performs it. A sing-along version adds the key its title names, and "Your key"
/// when that is the key the chart shows.
struct RecordingRow: View {
    let title: String
    let artist: String
    var keyLabel: String?
    var match: SingAlongMatch = .other
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).plText(.body).lineLimit(1)
            Text(artist).plText(.footnote, color: PLColor.textSecondary).lineLimit(1)
            if keyLabel != nil || match != .other {
                HStack(spacing: 8) {
                    if let keyLabel { PLFont.sansText(keyLabel, .footnote, typeSize: typeSize).plText(.footnote, color: PLColor.textSecondary) }
                    if match == .chartKey { Text("Your key").font(PLFont.sans(600, 12, relativeTo: .footnote)).foregroundStyle(PLColor.accent) }
                    if match == .singerKey { Text("A singer's key").font(PLFont.sans(600, 12, relativeTo: .footnote)).foregroundStyle(PLColor.accent) }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
