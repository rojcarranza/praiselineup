import SwiftUI

/// The strip that floats above the dock while a recording plays: track, position, play or pause, Change recording, Open in Spotify.
struct ListenStrip: View {
    let song: Song
    var onChange: () -> Void
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(\.openURL) private var openURL
    @State private var scrubbing: Double?

    var body: some View {
        if let state = playback.state, playback.songID == song.id {
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.title).peText(.callout).lineLimit(1)
                        Text(state.artist).peText(.footnote, color: PEColor.textSecondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                    PEIconButton(icon: state.isPaused ? "play" : "pause", variant: .tinted, size: 40, label: state.isPaused ? "Play" : "Pause") { playback.toggle() }
                        .accessibilityIdentifier("strip-toggle")
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let position = scrubbing ?? state.position(at: context.date)
                    Slider(value: Binding(get: { position }, set: { scrubbing = $0 }), in: 0...max(state.duration, 1)) { editing in
                        if !editing, let to = scrubbing { playback.seek(to: to); scrubbing = nil }
                    }
                    .accessibilityLabel("Position").accessibilityValue("\(Int(position / 60)) minutes \(Int(position) % 60) seconds")
                }
                HStack {
                    Button("Change recording", action: onChange).accessibilityIdentifier("strip-change")
                    Spacer()
                    Button("Open in Spotify") { if let link = SpotifyListen.parse(state.uri) { openURL(link) } }.accessibilityIdentifier("strip-open")
                }
                .font(PEFont.sans(600, 13, relativeTo: .footnote))
            }
            .padding(12)
            .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PERadius.md, style: .continuous).stroke(PEColor.surfaceSunken, lineWidth: 1))
            .accessibilityElement(children: .contain).accessibilityIdentifier("listen-strip")
        } else if case .failed(let message) = playback.status {
            Text(message).peText(.footnote, color: PEColor.danger).padding(.horizontal, 12)
        } else if playback.status == .notInstalled {
            Button("Spotify is not on this phone. Get it from the App Store.") { openURL(URL(string: "https://apps.apple.com/app/spotify-music-and-podcasts/id324684580")!) }
                .font(PEFont.sans(600, 13, relativeTo: .footnote)).padding(.horizontal, 12)
        }
    }
}

/// Stage mode: a play control in the top bar for the current song's remembered recording. It never starts by itself.
struct StagePlayControl: View {
    let song: Song
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    private let store = RememberedRecordings()

    var body: some View {
        if spotify.isConnected, let uri = store.playableURI(for: song.id) {
            let playingThis = playback.songID == song.id && playback.hasRecording
            let isPlaying = playingThis && playback.isPlaying
            Button {
                if playingThis { playback.toggle() } else { Task { await playback.play(uri: uri, songID: song.id, account: spotify) } }
            } label: {
                HStack(spacing: 6) {
                    PEIcon(name: isPlaying ? "pause" : "play", size: 13, color: PEColor.textSecondary)
                    Text(isPlaying ? "Pause recording" : "Play recording").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
                }
                .padding(.horizontal, 14).frame(minHeight: 30)
                .background(PEColor.surfaceRaised, in: Capsule())
                .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
            }
            .accessibilityIdentifier("stage-play")
        }
    }
}

/// Settings: Connect Spotify (device only), who is connected, Disconnect and the month to sign in again.
struct SpotifySettingsGroup: View {
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(\.webAuthenticationSession) private var webAuthentication

    var body: some View {
        if spotify.isAvailable {
            PEListGroup(header: "Spotify", footer: "Plays the recording of the song you practise from your own Spotify Premium, with the chart on screen. Your sign-in stays on this device; nothing about it is sent to Play Skillfully.") {
                if let tokens = spotify.tokens {
                    PEListRow(icon: "music-2", iconBg: PEColor.palette("sky-500"), title: "Connected as \(tokens.displayName)",
                              subtitle: "Sign in again by \(tokens.signInAgainBy.formatted(.dateTime.month(.wide).year()))")
                        .accessibilityIdentifier("spotify-connected")
                    PEListRow(title: "Disconnect Spotify", destructive: true, action: { playback.stop(); spotify.disconnect() })
                        .accessibilityIdentifier("spotify-disconnect")
                } else {
                    PEListRow(icon: "music-2", iconBg: PEColor.palette("sky-500"), title: spotify.isConnecting ? "Connecting…" : "Connect Spotify",
                              subtitle: spotify.problem?.message, accessory: .chevron, action: connect)
                        .accessibilityIdentifier("spotify-connect")
                }
            }
        }
    }

    private func connect() {
        Task {
            await spotify.connect { url in
                try await webAuthentication.authenticate(using: url, callback: .customScheme(SpotifyRequests.callbackScheme), additionalHeaderFields: [:])
            }
        }
    }
}
