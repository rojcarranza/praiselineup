import Domain
import SwiftUI

/// Stage mode's row for a Spotify recording of the song on stage (design: Spotify on stage and in Listen). Stage covers the song page and its
/// player bar, and Spotify's Developer Policy (II.5) asks that whatever it plays shows its cover, track and artist with Spotify's icon and a
/// way to open it in Spotify. The row stands while the bar would (playing, paused or after a lost link) and only for Spotify: Apple Music's
/// rules ask for no such row, and stage stays a focus mode.
struct StageNowPlaying: View {
    let song: Song
    /// The top bar's own margins, so the row lines up under it; applied only while the row shows.
    var inset = EdgeInsets()
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(RecordingSession.self) private var session
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if session.service == .spotify, session.showsBar(for: song.id), let state = playback.state {
            // At accessibility text sizes the cover steps aside and Open in Spotify goes under the names, so neither name is cut to a few letters.
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        names(state)
                        open(state)
                    }
                } else {
                    HStack(spacing: 10) {
                        cover
                        names(state)
                        open(state)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(inset)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("stage-now-playing")
        }
    }

    private func names(_ state: SpotifyPlayerState) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(state.title).plText(.callout).lineLimit(1)
            Text(state.artist).plText(.footnote, color: PLColor.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func open(_ state: SpotifyPlayerState) -> some View {
        if let link = SpotifyListen.parse(state.uri) {
            Button {
                openURL(link)
            } label: {
                HStack(spacing: 6) {
                    Image("SpotifyMark").resizable().frame(width: 21, height: 21).accessibilityHidden(true)
                    Text("Open in Spotify").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.accent).fixedSize()
                }
                .padding(.horizontal, 6).frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
            }
            .buttonStyle(PLPressStyle(scale: 1))
            .accessibilityLabel("Open in Spotify")
            .accessibilityIdentifier("stage-spotify-open")
        }
    }

    /// The cover whole, with 4-point corners as Spotify's design rules ask, or a note on a tile until it arrives, so the row keeps its height.
    private var cover: some View {
        Group {
            if let image = playback.cover {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                PLColor.surfaceSunken.overlay(PLIcon(name: "music-2", size: 16, color: PLColor.textSecondary))
            }
        }
        .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityElement().accessibilityLabel("Cover").accessibilityIdentifier("stage-now-playing-cover")
        .accessibilityAddTraits(.isImage)
    }
}
