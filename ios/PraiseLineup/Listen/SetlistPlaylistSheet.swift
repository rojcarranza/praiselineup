import MusicKit
import SwiftUI

/// Under a date's setlist (PLS-333): one tap makes the setlist's playlist in the person's own Apple Music, or updates the one this device
/// made for the date before. Nothing shows while the setlist is empty.
struct SetlistPlaylistButton: View {
    let serviceID: String
    @Environment(ChurchStore.self) private var store
    @State private var showing = false
    /// Bumped when the sheet closes, so the word below is read again from what is saved for this date.
    @State private var closes = 0
    private let playlists = RememberedPlaylists()

    var body: some View {
        if let service = store.service(serviceID), !store.lineup(for: serviceID).entries.isEmpty {
            // Read from what is saved each time the button draws, so a change of date never keeps the last date's word.
            let made = closes >= 0 && playlists.id(for: serviceID) != nil
            PLButton(title: made ? "Update Apple Music playlist" : "Make Apple Music playlist", variant: .secondary, icon: "list-music", full: true) {
                showing = true
            }
            .accessibilityIdentifier("setlist-playlist")
            .onChange(of: showing) { _, open in if !open { closes += 1 } }
            .plSheet(isPresented: $showing, detent: .large) {
                SetlistPlaylistSheet(
                    setlist: SetlistPlaylist.of(service, lineup: store.lineup(for: serviceID), group: store.churchName) { store.song($0)?.title },
                    onClose: { showing = false })
            }
        }
    }
}

/// Makes the playlist as it opens: Apple's permission sheet first if it has never been answered, then each song's recording, then the playlist.
/// It ends by listing every song with where its recording came from, and the songs Apple Music did not have.
struct SetlistPlaylistSheet: View {
    let setlist: SetlistPlaylist
    var onClose: () -> Void
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(\.openURL) private var openURL
    @State private var phase: Phase = .checking
    @State private var offering = false
    /// Each run is the sheet's own task, so closing the sheet stops it; Try again and Apple's offer start the next one.
    @State private var attempt = 0

    enum Phase: Equatable {
        case checking, blocked, working
        case done(SetlistPlaylist.Result)
        case failed(String)
    }

    var body: some View {
        PLSheetContent(title: "Apple Music playlist", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                switch apple.access {
                case _ where phase == .checking:
                    progress
                case .denied:
                    Text("Apple Music is off for PraiseLineup. Turn it on in Settings to make this playlist.").plText(.callout, color: PLColor.textSecondary)
                case .noSubscription:
                    Text("Saving songs to a playlist needs an Apple Music subscription.").plText(.callout, color: PLColor.textSecondary)
                case .unreadable:
                    Text(
                        "Apple Music did not say whether you have a subscription. Check your connection, open the Music app to accept any terms it shows, then try again."
                    ).plText(.callout, color: PLColor.textSecondary)
                case .unknown, .notAsked, .ready:
                    progress
                }
            }
        } footer: {
            footer
        }
        .musicSubscriptionOffer(isPresented: $offering, options: .default, onLoadCompletion: { _ in })
        .onChange(of: offering) { _, showing in if !showing { attempt += 1 } }
        .task(id: attempt) { await start() }
    }

    @ViewBuilder private var progress: some View {
        switch phase {
        case .checking:
            HStack(spacing: PLSpace.s4) {
                ProgressView()
                Text("Checking Apple Music…").plText(.callout, color: PLColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
        case .blocked:
            EmptyView()
        case .working:
            HStack(spacing: PLSpace.s4) {
                ProgressView()
                Text("Making your playlist…").plText(.callout, color: PLColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
        case .failed(let message):
            Text(message).plText(.callout, color: PLColor.danger).accessibilityIdentifier("playlist-problem")
        case .done(let result):
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: PLSpace.s3) {
                    PLIcon(name: "check", size: 16, color: PLColor.accent)
                    Text(result.updated ? "Updated in your Apple Music" : "Saved in your Apple Music").plText(.subhead, color: PLColor.accentSoftText)
                }
                Text(setlist.name).plText(.headline)
                Text("Songs in the playlist: \(result.found) of \(result.rows.count)").plText(.subhead, color: PLColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            PLListGroup(inset: false) {
                ForEach(result.rows) { row in PlaylistSongRow(row: row) }
            }
            if result.rows.contains(where: { $0.source == .title }) {
                Text("A song found by its title can be another recording. Pick the one to copy in Listen on its song page, then update the playlist.")
                    .plText(.footnote, color: PLColor.textSecondary)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        switch (apple.access, phase) {
        case (_, .checking):
            EmptyView()
        case (.denied, _):
            PLButton(title: "Open Settings", variant: .secondary, full: true) { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                .accessibilityIdentifier("playlist-settings")
        case (.noSubscription, _):
            PLButton(title: "See Apple Music plans", icon: "play", full: true) { offering = true }.accessibilityIdentifier("playlist-offer")
        case (.unreadable, _), (.ready, .failed):
            PLButton(title: "Try again", full: true) { attempt += 1 }.accessibilityIdentifier("playlist-retry")
        case (.ready, .done(let result)):
            VStack(spacing: PLSpace.s3) {
                PLButton(title: "Open in Apple Music", icon: "list-music", full: true) { open(result.playlist) }.accessibilityIdentifier("playlist-open")
                PLButton(title: "Done", variant: .plain, full: true, action: onClose).accessibilityIdentifier("playlist-done")
            }
        default:
            EmptyView()
        }
    }

    /// Asks Apple only when nobody has answered yet; the tap that opened this sheet is the person asking for the playlist.
    private func start() async {
        phase = .checking
        await apple.refreshAccess()
        if apple.access == .notAsked { await apple.requestAccess() }
        guard !Task.isCancelled else { return }
        guard apple.access == .ready else {
            phase = .blocked
            return
        }
        await make()
    }

    private func make() async {
        phase = .working
        do {
            phase = .done(try await SetlistPlaylistMaker(library: apple.library).make(setlist))
        } catch SetlistPlaylist.Failure.nothingFound {
            phase = .failed(String(localized: "Apple Music has none of these songs, so no playlist was made."))
        } catch {
            phase = .failed(
                String(
                    localized:
                        "Apple Music could not save the playlist. Check your connection, and that Sync Library is on in Settings › Apps › Music, then try again."
                ))
        }
    }

    /// The playlist's own page when Apple gives one; otherwise the Music app, where it sits under Playlists.
    private func open(_ playlist: AppleMusicPlaylist) {
        if let url = playlist.url ?? URL(string: "music://") { openURL(url) }
    }
}

/// One song in the made playlist: its title, and where its recording came from with who performs it, or that Apple Music did not have it.
private struct PlaylistSongRow: View {
    let row: SetlistPlaylist.Row

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PLSpace.s4) {
            PLIcon(name: row.track == nil ? "circle-alert" : "music-2", size: 16, color: row.track == nil ? PLColor.warning : PLColor.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).plText(.body)
                Text(line).plText(.footnote, color: PLColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("playlist-song-\(row.songID)")
    }

    private var line: String {
        guard let track = row.track else { return String(localized: "Not found in Apple Music") }
        switch row.source {
        case .leaderLink: return String(localized: "From the leader's link · \(track.artist)")
        case .yourPick: return String(localized: "Your pick in Listen · \(track.artist)")
        case .title, nil: return String(localized: "Found by title · \(track.artist)")
        }
    }
}
