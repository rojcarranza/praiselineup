import SwiftUI
import MusicKit

/// Listen for everyone who has not connected Spotify: the song's recording from the person's own Apple Music, played here with the chart on screen.
/// Same pick-once flow as Spotify: search the title, up to 10 results with the performer, the pick is remembered on this device.
struct AppleMusicListen: View {
    let song: Song
    var onClose: () -> Void
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(RecordingSession.self) private var session
    @Environment(\.openURL) private var openURL
    @State private var track: AppleMusicTrack?
    @State private var results: [AppleMusicTrack] = []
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
        .task { await apple.refreshAccess(); begin() }
        .onDisappear { searchTask?.cancel() }
    }

    @ViewBuilder private var ready: some View {
        if choosing || track == nil {
            Text(searching ? "Looking for \(song.title) in Apple Music…" : "Pick the recording to copy. The artist line on the chart lists the writers, so check who performs it.")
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
            if choosing && track != nil { PLButton(title: "Keep the saved recording", variant: .plain, size: .sm) { choosing = false } }
        } else if let track {
            Text("Plays your saved recording of \(song.title) from your Apple Music, with the chart still on screen.").plText(.callout, color: PLColor.textSecondary)
            RecordingRow(title: track.title, artist: track.artist)
            PLButton(title: "Play here", icon: "play", full: true) { play(track) }.accessibilityIdentifier("listen-play")
            if let message = session.phase(for: song.id).message { Text(message).plText(.footnote, color: PLColor.danger) }
            HStack(spacing: 10) {
                PLButton(title: "Change recording", variant: .secondary, size: .sm) { choosing = true; startSearch() }.accessibilityIdentifier("listen-change")
                PLButton(title: "Forget", variant: .plain, size: .sm) { forget() }.accessibilityIdentifier("listen-forget")
            }
        }
    }

    /// Loads the saved pick, or searches when there is none and Apple Music is ready.
    private func begin() {
        track = store.appleTrack(for: song.id)
        if apple.access == .ready && track == nil && results.isEmpty { startSearch() }
    }

    private func startSearch() {
        searchTask?.cancel()
        results = []
        searchTask = Task {
            searching = true; problem = nil
            defer { if !Task.isCancelled { searching = false } }
            do {
                let found = try await apple.search(title: song.title)
                if !Task.isCancelled { results = found }
            } catch {
                if !Task.isCancelled { problem = String(localized: "Could not reach Apple Music. Check your connection and try again.") }
            }
        }
    }

    private func pick(_ result: AppleMusicTrack) {
        store.setAppleTrack(result, for: song.id)
        track = result; choosing = false
        play(result)
    }

    private func play(_ track: AppleMusicTrack) {
        searchTask?.cancel()
        Task { await apple.play(track, songID: song.id) }
        onClose()
    }

    private func forget() {
        store.setAppleTrack(nil, for: song.id)
        track = nil; results = []; choosing = false
        startSearch()
    }
}

/// One recording in a pick list or a saved row: the title and who performs it.
struct RecordingRow: View {
    let title: String
    let artist: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).plText(.body).lineLimit(1)
            Text(artist).plText(.footnote, color: PLColor.textSecondary).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
