import MusicKit
import SwiftUI

/// Under a group's setlist: a button that opens the new releases of the artists in the group's songs, read from Apple Music's catalog.
/// Nothing shows while no song names an artist.
struct NewReleasesButton: View {
    @Environment(ChurchStore.self) private var store
    @State private var showing = false

    var body: some View {
        let artists = ArtistReleases.artists(in: store.songs.filter { !$0.starter && !$0.isCatalog })
        if !artists.isEmpty {
            PLButton(title: "New releases from your artists", variant: .secondary, icon: "music-2", full: true) { showing = true }
                .accessibilityIdentifier("new-releases")
                .plSheet(isPresented: $showing, detent: .large) { NewReleasesSheet(artists: artists, onClose: { showing = false }) }
        }
    }
}

/// Asks Apple Music about each artist as it opens (Apple's permission sheet first if it has never been answered) and lists what came out in
/// the last 90 days, newest first. Each row opens in Apple Music.
struct NewReleasesSheet: View {
    let artists: [String]
    var onClose: () -> Void
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(\.openURL) private var openURL
    @State private var phase: Phase = .working
    @State private var tries = 0

    enum Phase: Equatable {
        case working
        case done(NewReleases)
        case failed
    }

    var body: some View {
        PLSheetContent(title: "New releases", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                switch apple.access {
                case .denied:
                    Text("Apple Music is off for PraiseLineup. Turn it on in Settings to see new releases.").plText(.callout, color: PLColor.textSecondary)
                    PLButton(title: "Open Settings", variant: .secondary, full: true) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                case .unknown, .notAsked, .ready, .noSubscription, .unreadable:
                    content
                }
            }
        } footer: {
            if case .failed = phase, apple.access != .denied {
                PLButton(title: "Try again", full: true) { tries += 1 }.accessibilityIdentifier("new-releases-retry")
            }
        }
        .task(id: tries) { if tries == 0 { await start() } else { await load() } }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .working:
            HStack(spacing: PLSpace.s4) {
                ProgressView()
                Text("Looking at \(artists.count) artists in Apple Music…").plText(.callout, color: PLColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
        case .failed:
            Text("Could not reach Apple Music. Check your connection and try again.").plText(.callout, color: PLColor.danger).accessibilityIdentifier(
                "new-releases-problem")
        case .done(let result):
            Text(
                "Releases from the last \(ArtistReleases.recentDays) days by \(ListFormatter.localizedString(byJoining: artists)). Only these artist names went to Apple Music."
            )
            .plText(.footnote, color: PLColor.textSecondary)
            if result.releases.isEmpty {
                Text("Nothing new from these artists.").plText(.callout).accessibilityIdentifier("new-releases-empty")
            } else {
                PLListGroup(inset: false) {
                    ForEach(result.releases) { release in
                        Button {
                            if let url = release.url { openURL(url) }
                        } label: {
                            ReleaseRow(release: release)
                        }
                        .buttonStyle(PLRowPressStyle())
                        .accessibilityIdentifier("new-release-\(release.id)")
                    }
                }
            }
            if result.failed > 0 {
                Text("Apple Music did not answer for \(result.failed) of \(result.artistsChecked) artists.").plText(.footnote, color: PLColor.warning)
            }
        }
    }

    private func start() async {
        await apple.refreshAccess()
        if apple.access == .notAsked { await apple.requestAccess() }
        // The catalog is open to any signed-in Apple Music app; a subscription is not needed to read it.
        if apple.access == .ready || apple.access == .noSubscription || apple.access == .unreadable { await load() }
    }

    private func load() async {
        phase = .working
        do { phase = .done(try await NewReleasesLoader(source: apple.releases).load(artists: artists)) } catch is CancellationError {} catch { phase = .failed }
    }
}

private struct ReleaseRow: View {
    let release: ArtistRelease

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PLSpace.s4) {
            PLIcon(name: "music-2", size: 16, color: PLColor.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(release.title).plText(.body)
                Text(
                    "\(release.artist) · \(release.kind == .single ? String(localized: "Single") : String(localized: "Album")) · \(release.date.formatted(date: .abbreviated, time: .omitted))"
                )
                .plText(.footnote, color: PLColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
