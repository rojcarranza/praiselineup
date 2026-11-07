import SwiftUI

/// The strip that floats above the dock while a recording plays: track, position, play or pause, Change recording, Open in Spotify.
struct ListenStrip: View {
    let song: Song
    var onChange: () -> Void
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(\.openURL) private var openURL
    @State private var scrubbing: Double?
    private let store = RememberedRecordings()

    /// What plays for this song: the Spotify app's recording or Apple Music's, with the controls that reach it.
    private struct Now {
        var state: SpotifyPlayerState
        var toggle: () -> Void
        var seek: (Double) -> Void
        var openLink: URL?
    }

    private var now: Now? {
        if let state = playback.state, playback.songID == song.id {
            return Now(state: state, toggle: playback.toggle, seek: { playback.seek(to: $0) }, openLink: SpotifyListen.parse(state.uri))
        }
        if let state = apple.state, apple.songID == song.id {
            return Now(state: state, toggle: apple.toggle, seek: { apple.seek(to: $0) }, openLink: SpotifyListen.url(title: song.title, remembered: store.track(for: song.id)?.link ?? store.link(for: song.id)))
        }
        return nil
    }

    var body: some View {
        if let now {
            let state = now.state
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.title).peText(.callout).lineLimit(1)
                        Text(state.artist).peText(.footnote, color: PEColor.textSecondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                    PEIconButton(icon: state.isPaused ? "play" : "pause", variant: .tinted, size: 40, label: state.isPaused ? "Play" : "Pause") { now.toggle() }
                        .accessibilityIdentifier("strip-toggle")
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let position = scrubbing ?? state.position(at: context.date)
                    Slider(value: Binding(get: { position }, set: { scrubbing = $0 }), in: 0...max(state.duration, 1)) { editing in
                        if !editing, let to = scrubbing { now.seek(to); scrubbing = nil }
                    }
                    .accessibilityLabel("Position").accessibilityValue("\(Int(position / 60)) minutes \(Int(position) % 60) seconds")
                }
                HStack {
                    Button("Change recording", action: onChange).accessibilityIdentifier("strip-change")
                    Spacer()
                    Button("Open in Spotify") { if let link = now.openLink { openURL(link) } }.accessibilityIdentifier("strip-open")
                }
                .font(PEFont.sans(600, 13, relativeTo: .footnote))
            }
            .padding(12)
            .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PERadius.md, style: .continuous).stroke(PEColor.surfaceSunken, lineWidth: 1))
            .accessibilityElement(children: .contain).accessibilityIdentifier("listen-strip")
        } else if case .failed(let message) = playback.status {
            Text(message).peText(.footnote, color: PEColor.danger).padding(.horizontal, 12)
        } else if case .failed(let message) = apple.status {
            Text(message).peText(.footnote, color: PEColor.danger).padding(.horizontal, 12)
        } else if playback.status == .notInstalled {
            Button("Spotify is not on this phone. Get it from the App Store.") { openURL(URL(string: "https://apps.apple.com/app/spotify-music-and-podcasts/id324684580")!) }
                .font(PEFont.sans(600, 13, relativeTo: .footnote)).padding(.horizontal, 12)
        }
    }
}

/// Stage mode: a play control in the top bar for the current song's remembered recording (Spotify when connected, otherwise Apple Music).
/// It never starts by itself.
struct StagePlayControl: View {
    let song: Song
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var apple
    private let store = RememberedRecordings()

    var body: some View {
        Group {
            if spotify.isConnected, let uri = store.playableURI(for: song.id) {
                control(playingThis: playback.songID == song.id && playback.hasRecording, isPlaying: playback.isPlaying,
                        toggle: playback.toggle, start: { Task { await playback.play(uri: uri, songID: song.id, account: spotify) } })
            } else if !spotify.isConnected, apple.access == .ready, let track = store.appleTrack(for: song.id) {
                control(playingThis: apple.songID == song.id && apple.hasRecording, isPlaying: apple.isPlaying,
                        toggle: apple.toggle, start: { Task { await apple.play(track, songID: song.id) } })
            }
        }
        .background(Color.clear)
        .task { if !spotify.isConnected { await apple.refreshAccess() } }
    }

    private func control(playingThis: Bool, isPlaying: Bool, toggle: @escaping () -> Void, start: @escaping () -> Void) -> some View {
        let playing = playingThis && isPlaying
        return Button {
            if playingThis { toggle() } else { start() }
        } label: {
            HStack(spacing: 6) {
                PEIcon(name: playing ? "pause" : "play", size: 13, color: PEColor.textSecondary)
                Text(playing ? "Pause recording" : "Play recording").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
            }
            .padding(.horizontal, 14).frame(minHeight: 30)
            .background(PEColor.surfaceRaised, in: Capsule())
            .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
        }
        .accessibilityIdentifier("stage-play")
    }
}

/// Settings: Apple Music, for everyone with a subscription. Apple's own sheet asks once; Settings is where to change the answer.
struct AppleMusicSettingsGroup: View {
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(\.openURL) private var openURL

    var body: some View {
        PEListGroup(header: "Apple Music", footer: "Plays the recording of the song you practise from your own Apple Music subscription, with the chart on screen. Apple keeps your account; nothing about it is sent to Play Skillfully.") {
            switch apple.access {
            case .unknown:
                PEListRow(icon: "music-2", iconBg: PEColor.palette("red-500"), title: "Apple Music")
            case .notAsked:
                PEListRow(icon: "music-2", iconBg: PEColor.palette("red-500"), title: "Allow Apple Music", accessory: .chevron, action: { Task { await apple.requestAccess() } })
                    .accessibilityIdentifier("apple-allow")
            case .denied:
                PEListRow(icon: "music-2", iconBg: PEColor.palette("red-500"), title: "Apple Music is off", subtitle: "Turn it on in the Settings app.", accessory: .chevron,
                          action: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } })
                    .accessibilityIdentifier("apple-denied")
            case .noSubscription:
                PEListRow(icon: "music-2", iconBg: PEColor.palette("red-500"), title: "Apple Music is allowed", subtitle: "Playing full songs needs an Apple Music subscription.")
                    .accessibilityIdentifier("apple-no-subscription")
            case .ready:
                PEListRow(icon: "music-2", iconBg: PEColor.palette("red-500"), title: "Apple Music is ready", subtitle: "Listen plays from your subscription.")
                    .accessibilityIdentifier("apple-ready")
            }
        }
        .task { await apple.refreshAccess() }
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
