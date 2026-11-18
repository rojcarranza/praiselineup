import SwiftUI
import MusicKit

/// Listen for everyone who has not connected Spotify: the song's recording from the person's own Apple Music, played here with the chart on screen.
/// Same pick-once flow as Spotify: search the title, up to 10 results with the performer, the pick is remembered on this device.
struct AppleMusicListen: View {
    let song: Song
    /// Which of the song's two picks this shows: the recording, or its sing-along version.
    var mode: RecordingMode = .recording
    var chartKey = ""
    var singerKeys: [String] = []
    var onClose: () -> Void
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(RecordingSession.self) private var session
    @Environment(\.openURL) private var openURL
    @State private var track: AppleMusicTrack?
    @State private var results: [SingAlongResult<AppleMusicTrack>] = []
    @State private var choosing = false
    @State private var searching = false
    @State private var problem: String?
    @State private var offering = false
    @State private var searchTask: Task<Void, Never>?
    private let store = RememberedRecordings()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch apple.access {
            case .unknown:
                EmptyView()
            case .notAsked:
                Text("Hear \(song.title) from your own Apple Music, right here with the chart on screen.").plText(.callout, color: PLColor.textSecondary)
                PLButton(title: "Allow Apple Music", icon: "play", full: true) { Task { await apple.requestAccess(); if apple.access == .ready { begin() } } }
                    .accessibilityIdentifier("listen-apple-allow")
            case .denied:
                Text("Apple Music is off for PraiseLineup. Turn it on in Settings to play \(song.title) here.").plText(.callout, color: PLColor.textSecondary)
                PLButton(title: "Open Settings", variant: .secondary, full: true) { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    .accessibilityIdentifier("listen-apple-settings")
            case .noSubscription:
                Text("Playing a full song here needs an Apple Music subscription.").plText(.callout, color: PLColor.textSecondary)
                PLButton(title: "See Apple Music plans", icon: "play", full: true) { offering = true }.accessibilityIdentifier("listen-apple-offer")
            case .ready:
                ready
            }
        }
        .musicSubscriptionOffer(isPresented: $offering, options: .default, onLoadCompletion: { _ in })
        .onChange(of: offering) { _, showing in if !showing { Task { await apple.refreshAccess(); if apple.access == .ready { begin() } } } }
        // Restarts when the choice changes, so a slow access check never loads the other choice's pick over this one.
        .task(id: mode) { searchTask?.cancel(); choosing = false; results = []; problem = nil; track = store.appleTrack(for: song.id, mode: mode); await apple.refreshAccess(); begin() }
        .onDisappear { searchTask?.cancel() }
    }

    private var singAlong: Bool { mode == .singAlong }

    @ViewBuilder private var ready: some View {
        if choosing || track == nil {
            Text(searching ? (singAlong ? "Looking for sing-along versions of \(song.title) in Apple Music…" : "Looking for \(song.title) in Apple Music…")
                 : singAlong ? "Pick a version without the lead singer. Versions in your key come first." : "Pick the recording to copy. The artist line on the chart lists the writers, so check who performs it.")
                .plText(.callout, color: PLColor.textSecondary)
            if let problem { Text(problem).plText(.footnote, color: PLColor.danger) }
            VStack(spacing: 0) {
                ForEach(results) { result in
                    Button { pick(result.track) } label: {
                        RecordingRow(title: result.track.title, artist: result.track.artist, keyLabel: result.key?.label, match: result.match)
                            .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(PLRowPressStyle())
                    .accessibilityIdentifier("listen-result")
                }
            }
            if !searching && results.isEmpty && problem == nil {
                Text(singAlong ? "No sing-along version found. The backing band, which plays from the chart in your key, is the way to practise this song without the singer."
                     : "Nothing found for that title.").plText(.footnote, color: PLColor.textSecondary)
                    .accessibilityIdentifier("listen-nothing")
            }
            if choosing && track != nil { PLButton(title: singAlong ? "Keep the saved version" : "Keep the saved recording", variant: .plain, size: .sm) { choosing = false } }
        } else if let track {
            Text(singAlong ? "Plays your saved sing-along version of \(song.title) from your Apple Music, with the chart still on screen."
                 : "Plays your saved recording of \(song.title) from your Apple Music, with the chart still on screen.").plText(.callout, color: PLColor.textSecondary)
            RecordingRow(title: track.title, artist: track.artist, keyLabel: SingAlongKey.read(track.title)?.label)
            PLButton(title: "Play here", icon: "play", full: true) { play(track) }.accessibilityIdentifier("listen-play")
            if let message = session.phase(for: song.id).message { Text(message).plText(.footnote, color: PLColor.danger) }
            HStack(spacing: 10) {
                PLButton(title: singAlong ? "Change version" : "Change recording", variant: .secondary, size: .sm) { choosing = true; startSearch() }.accessibilityIdentifier("listen-change")
                PLButton(title: "Forget", variant: .plain, size: .sm) { forget() }.accessibilityIdentifier("listen-forget")
            }
        }
    }

    /// Loads the saved pick, or searches when there is none and Apple Music is ready.
    private func begin() {
        track = store.appleTrack(for: song.id, mode: mode)
        if apple.access == .ready && track == nil && results.isEmpty { startSearch() }
    }

    private func startSearch() {
        searchTask?.cancel()
        results = []
        let mode = mode
        searchTask = Task {
            searching = true; problem = nil
            defer { if !Task.isCancelled { searching = false } }
            do {
                let found: [SingAlongResult<AppleMusicTrack>]
                if mode == .singAlong {
                    let lists = try await SingAlong.gather(SingAlong.queries(title: song.title)) { try await apple.search(title: $0) }
                    found = SingAlong.merge(lists, songTitle: song.title, chartKey: chartKey, singerKeys: singerKeys)
                } else {
                    found = try await apple.search(title: song.title).map { SingAlongResult(track: $0, key: nil, match: .other) }
                }
                if !Task.isCancelled && self.mode == mode { results = found }
            } catch {
                if !Task.isCancelled { problem = String(localized: "Could not reach Apple Music. Check your connection and try again.") }
            }
        }
    }

    private func pick(_ result: AppleMusicTrack) {
        store.setAppleTrack(result, for: song.id, mode: mode)
        store.setMode(mode, for: song.id)
        track = result; choosing = false
        play(result)
    }

    private func play(_ track: AppleMusicTrack) {
        searchTask?.cancel()
        store.setMode(mode, for: song.id)
        Task { await apple.play(track, songID: song.id, mode: mode) }
        onClose()
    }

    private func forget() {
        store.setAppleTrack(nil, for: song.id, mode: mode)
        if store.mode(for: song.id) == mode { store.setMode(.recording, for: song.id) }
        track = nil; results = []; choosing = false
        startSearch()
    }
}

/// One recording in a pick list or a saved row: the title and who performs it. A sing-along version adds the key its title names, and "Your key"
/// when that is the key the chart shows.
struct RecordingRow: View {
    let title: String
    let artist: String
    var keyLabel: String?
    var match: SingAlongMatch = .other

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).plText(.body).lineLimit(1)
            Text(artist).plText(.footnote, color: PLColor.textSecondary).lineLimit(1)
            if keyLabel != nil || match != .other {
                HStack(spacing: 8) {
                    if let keyLabel { Text(keyLabel).plText(.footnote, color: PLColor.textSecondary) }
                    if match == .chartKey { Text("Your key").font(PLFont.sans(600, 12, relativeTo: .footnote)).foregroundStyle(PLColor.accent) }
                    if match == .singerKey { Text("A singer's key").font(PLFont.sans(600, 12, relativeTo: .footnote)).foregroundStyle(PLColor.accent) }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
