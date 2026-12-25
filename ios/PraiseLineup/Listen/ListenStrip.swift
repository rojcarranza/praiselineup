import AuthenticationServices
import ChordKit
import Domain
import SwiftUI

/// The strip that floats above the dock while a recording plays: cover art, track, play or pause, Stop, position, Change recording, and Open in the app that plays it. Spotify and Apple Music get the same controls.
struct ListenStrip: View {
    let song: Song
    /// The key the chart shows now.
    var chartKey: String
    /// Opens Listen on this version's choice: Change opens the one the strip shows, on its results (`changing`), and the switch opens the other
    /// when it has no pick yet.
    var onOpenListen: (RecordingMode, _ changing: Bool) -> Void
    /// Moves the chart into the song's original key; the strip offers it and never does it by itself.
    var onPlayInOriginal: () -> Void
    /// The parts the recording sings, in the order it sings them (`SongParts`): empty for a recording with no
    /// timed lyrics, and for the sing-along version. Each is a button that moves the recording there, on either service.
    var parts: [SongPart] = []
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(RecordingSession.self) private var session
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var scrubbing: Double?
    /// The version that plays, as the session says it: the recording, or its sing-along version.
    private var mode: RecordingMode { session.version(for: song.id) ?? .recording }
    private let store = RememberedRecordings()

    private struct MovedOn {
        var use: () -> Void
        var back: () -> Void
    }

    /// What plays for this song: the Spotify app's recording or Apple Music's, with the controls that reach it.
    private struct Now {
        var state: SpotifyPlayerState
        var toggle: () -> Void
        var seek: (Double) -> Void
        var stop: () -> Void
        var cover: UIImage?
        var openLink: URL?
        var openLabel: LocalizedStringKey
        /// Spotify's own icon goes beside what Spotify plays (its design rules); Apple Music's bar has none.
        var showsSpotifyMark = false
        /// What the bar says under the row, if anything: the Spotify link was lost, or Play is bringing the recording back.
        var note: LocalizedStringKey?
        /// Play does nothing while the recording is being brought back.
        var waiting = false
        /// Spotify plays another track than the pick: Use for this song keeps it, Back to the pick plays the pick again.
        var moved: MovedOn?
    }

    /// What plays for this song, only while the session says its bar shows (the recording plays, its link was lost, or Play is bringing it
    /// back): another song's recording never shows here.
    private var now: Now? {
        guard session.showsBar(for: song.id) else { return nil }
        let phase = session.phase(for: song.id)
        switch session.service {
        case .spotify?:
            guard let state = playback.state else { return nil }
            let note: LocalizedStringKey?
            if session.movedOn {
                note = "Spotify moved to another song."
            } else if phase == .linkLost {
                note =
                    playback.endedPick
                    ? "The recording ended. Press Play to hear it again." : "Press Play to pick up where you paused. Spotify may open for a moment."
            } else if phase == .starting {
                note = "Opening Spotify for a moment to start it."
            } else {
                note = nil
            }
            var moved: MovedOn?
            if session.movedOn {
                moved = MovedOn(use: { playback.useMovedOn(songID: song.id, mode: mode) }, back: { Task { await playback.backToPick(account: spotify) } })
            }
            return Now(
                state: state,
                toggle: {
                    if phase == .linkLost { Task { await playback.resumeAfterLinkLost(account: spotify) } } else if phase == .playing { playback.toggle() }
                },
                seek: { playback.seek(to: $0) }, stop: playback.stop, cover: playback.cover, openLink: SpotifyListen.parse(state.uri),
                openLabel: "Open in Spotify",
                showsSpotifyMark: true,
                note: note, waiting: phase == .starting, moved: moved)
        case .appleMusic?:
            guard let state = apple.state else { return nil }
            return Now(
                state: state, toggle: apple.toggle, seek: { apple.seek(to: $0) }, stop: apple.stop, cover: apple.cover,
                openLink: apple.openLink, openLabel: "Open in Apple Music")
        case nil: return nil
        }
    }

    /// Plays the other version from its own pick, or opens Listen on its choice when the song has none yet.
    private func switchVersion() {
        let target = mode.other
        guard
            let source = RecordingSession.pick(
                for: song.id, mode: target, spotifyConnected: spotify.isConnected, appleReady: apple.access == .ready, remembered: store)
        else {
            onOpenListen(target, false)
            return
        }
        store.setMode(target, for: song.id)
        startRecording(source, songID: song.id, mode: target, spotify: spotify, playback: playback, apple: apple)
    }

    var body: some View {
        if let now {
            let state = now.state
            // At accessibility text sizes the note takes the artist line's place on one line and the cover steps aside, so a bar with a note is
            // no taller than one without: four note lines would push the bar through the song's title. VoiceOver reads the whole note.
            let compact = dynamicTypeSize.isAccessibilitySize
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    if !compact { StripCover(image: now.cover) }
                    if compact, let note = now.note {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(state.title).plText(.callout).lineLimit(1).accessibilityLabel("\(state.title), \(state.artist)")
                            Text(note).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).accessibilityIdentifier("strip-note")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .contain)
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(state.title).plText(.callout).lineLimit(1)
                            Text(state.artist).plText(.footnote, color: PLColor.textSecondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                    }
                    PLIconButton(icon: "square", variant: .tinted, size: 40, label: "Stop") { now.stop() }
                        .accessibilityIdentifier("strip-stop")
                    PLIconButton(icon: state.isPaused ? "play" : "pause", variant: .tinted, size: 40, label: state.isPaused ? "Play" : "Pause") { now.toggle() }
                        .disabled(now.waiting).accessibilityIdentifier("strip-toggle")
                }
                if !compact, let note = now.note {
                    Text(note).plText(.footnote, color: PLColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("strip-note")
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let position = scrubbing ?? state.position(at: context.date)
                    Slider(value: Binding(get: { position }, set: { scrubbing = $0 }), in: 0...max(state.duration, 1)) { editing in
                        if !editing, let to = scrubbing {
                            now.seek(to)
                            scrubbing = nil
                        }
                    }
                    .accessibilityLabel("Position").accessibilityValue("\(Int(position / 60)) minutes \(Int(position) % 60) seconds")
                }
                if !parts.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Jump to").plText(.overline, color: PLColor.textTertiary).accessibilityHidden(true)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(parts) { part in
                                    Button(part.name) { now.seek(part.second) }
                                        .buttonStyle(StripPartButtonStyle())
                                        .accessibilityLabel("Jump to \(part.name)").accessibilityIdentifier("strip-part-\(part.id)")
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                PLFlowLayout(alignment: .center, spacing: 14, lineSpacing: 0) {
                    // The other version plays from the beginning: the two recordings do not line up.
                    if let moved = now.moved {
                        Button("Use for this song", action: moved.use).accessibilityIdentifier("strip-use")
                        Button("Back to the pick", action: moved.back).accessibilityIdentifier("strip-back")
                    }
                    Button(mode == .singAlong ? "With vocals" : "Sing along") { switchVersion() }.accessibilityIdentifier("strip-switch")
                    Button(mode == .singAlong ? "Change sing-along" : "Change recording") { onOpenListen(mode, true) }.accessibilityIdentifier("strip-change")
                    // By the tonic: a minor song's recording key saved as "G" is the Gm its chart already plays in.
                    if let original = song.originalKey, KeyNames.index(of: original) != KeyNames.index(of: chartKey) {
                        Button(action: onPlayInOriginal) {
                            PLFont.sansText(String(localized: "Play in \(original)"), 600, 13, relativeTo: .footnote, typeSize: dynamicTypeSize)
                        }
                        .accessibilityIdentifier("strip-play-original")
                    }
                    if let link = now.openLink {
                        Button {
                            openURL(link)
                        } label: {
                            HStack(spacing: 6) {
                                if now.showsSpotifyMark { Image("SpotifyMark").resizable().frame(width: 24, height: 24).accessibilityHidden(true) }
                                Text(now.openLabel)
                            }
                        }
                        .accessibilityIdentifier("strip-open")
                    }
                }
                // Big, calm touch targets: each text button is as tall as a touch target.
                .buttonStyle(StripTextButtonStyle())
                .frame(maxWidth: .infinity, alignment: .leading)
                .font(PLFont.sans(600, 13, relativeTo: .footnote))
            }
            .padding(12)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).stroke(PLColor.surfaceSunken, lineWidth: 1))
            .accessibilityElement(children: .contain).accessibilityIdentifier("listen-strip")
        } else {
            switch session.phase(for: song.id) {
            case .starting:
                Text("Starting the recording…").plText(.footnote, color: PLColor.textSecondary).padding(.horizontal, 12)
                    .accessibilityIdentifier("strip-starting")
            case .problem(.notInstalled):
                Button("Spotify is not on this \(plDeviceWord). Get it from the App Store.") {
                    openURL(URL(string: "https://apps.apple.com/app/spotify-music-and-podcasts/id324684580")!)
                }
                .font(PLFont.sans(600, 13, relativeTo: .footnote)).padding(.horizontal, 12)
            case let phase:
                if let message = phase.message { Text(message).plText(.footnote, color: PLColor.danger).padding(.horizontal, 12) }
            }
        }
    }
}

/// The cover art of the recording, whole and with 4-point corners as Spotify's design rules ask, or a note on a tile while there is none, so
/// the bar looks the same before the art arrives.
private struct StripCover: View {
    let image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                PLColor.surfaceSunken.overlay(PLIcon(name: "music-2", size: 18, color: PLColor.textSecondary))
            }
        }
        .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityHidden(true).accessibilityIdentifier("strip-cover")
    }
}

/// A text button in the strip's row, at least a touch target tall and wide enough to hit.
private struct StripTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(PLColor.accent).opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.horizontal, 6).frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
    }
}

/// A part's button: a pill in the tinted accent of Stop and Play, one line, at least a touch target tall.
private struct StripPartButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(PLFont.sans(600, 13, relativeTo: .footnote)).lineLimit(1).fixedSize()
            .foregroundStyle(PLColor.accentSoftText).padding(.horizontal, 14).frame(minHeight: PLLayout.hitMin)
            .background(PLColor.accentSoft, in: Capsule()).opacity(configuration.isPressed ? 0.6 : 1).contentShape(Capsule())
    }
}

/// Starts a pick from the beginning on the player that plays it.
@MainActor func startRecording(
    _ source: RecordingSession.Source, songID: String, mode: RecordingMode, spotify: SpotifyAccount, playback: SpotifyPlayback, apple: AppleMusicPlayback
) {
    switch source {
    case .spotify(let uri): Task { await playback.play(uri: uri, songID: songID, mode: mode, account: spotify) }
    case .appleMusic(let track): Task { await apple.play(track, songID: songID, mode: mode) }
    }
}

/// Stage mode: a play control in the top bar for the version of the current song chosen last (Spotify when connected, otherwise Apple Music).
/// It never starts by itself.
struct StagePlayControl: View {
    let song: Song
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(RecordingSession.self) private var session

    var body: some View {
        Group {
            if let control = session.control(for: song.id, choice: choice, paused: !currentlyPlaying) {
                button(control)
            }
        }
        .background(Color.clear)
        .task { if !spotify.isConnected { await apple.refreshAccess() } }
    }

    /// What the settings would play for this song now.
    private var choice: RecordingSession.Choice? {
        RecordingSession.choice(for: song.id, spotifyConnected: spotify.isConnected, appleReady: apple.access == .ready)
    }

    /// Whether the player that plays the recording is sounding now.
    private var currentlyPlaying: Bool {
        switch session.service {
        case .spotify?: playback.isPlaying
        case .appleMusic?: apple.isPlaying
        case nil: false
        }
    }

    private func button(_ control: RecordingSession.StageControl) -> some View {
        let failed = control.label == .failed
        let name: String =
            switch (control.label, control.mode) {
            case (.starting, _): String(localized: "Starting…")
            case (.failed, _): String(localized: "Recording did not start")
            case (.playAgain, _): String(localized: "Play again")
            case (.pause, .recording): String(localized: "Pause recording")
            case (.pause, .singAlong): String(localized: "Pause sing-along")
            case (.play, .recording): String(localized: "Play recording")
            case (.play, .singAlong): String(localized: "Play sing-along")
            }
        return Button {
            switch control.action {
            // A tap while it starts does nothing: a second one would start it again.
            case .wait: break
            case .toggle(.spotify): playback.toggle()
            case .toggle(.appleMusic): apple.toggle()
            case .start(let choice): startRecording(choice.source, songID: song.id, mode: choice.mode, spotify: spotify, playback: playback, apple: apple)
            }
        } label: {
            HStack(spacing: 6) {
                PLIcon(
                    name: control.label == .pause ? "pause" : failed ? "circle-alert" : "play", size: 13, color: failed ? PLColor.danger : PLColor.textSecondary
                )
                Text(name)
                    .font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(failed ? PLColor.danger : PLColor.textSecondary)
            }
            .padding(.horizontal, 14).frame(minHeight: 30)
            .background(PLColor.surfaceRaised, in: Capsule())
            .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .accessibilityIdentifier("stage-play")
    }
}

/// Settings: Apple Music, for everyone with a subscription. Apple's own sheet asks once; Settings is where to change the answer.
struct AppleMusicSettingsGroup: View {
    @Environment(AppleMusicPlayback.self) private var apple
    @Environment(\.openURL) private var openURL

    var body: some View {
        PLListGroup(
            header: "Apple Music",
            footer:
                "Plays the recording of the song you practise from your own Apple Music subscription, with the chart on screen. Apple keeps your account; nothing about it is sent to PraiseLineup."
        ) {
            switch apple.access {
            case .unknown:
                PLListRow(icon: "music-2", tile: .red, title: "Apple Music")
            case .notAsked:
                PLListRow(icon: "music-2", tile: .red, title: "Allow Apple Music", accessory: .chevron, action: { Task { await apple.requestAccess() } })
                    .accessibilityIdentifier("apple-allow")
            case .denied:
                PLListRow(
                    icon: "music-2", tile: .red, title: "Apple Music is off", subtitle: "Turn it on in the Settings app.", accessory: .chevron,
                    action: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                )
                .accessibilityIdentifier("apple-denied")
            case .noSubscription:
                PLListRow(icon: "music-2", tile: .red, title: "Apple Music is allowed", subtitle: "Playing full songs needs an Apple Music subscription.")
                    .accessibilityIdentifier("apple-no-subscription")
            case .unreadable:
                PLListRow(
                    icon: "music-2", tile: .red, title: "Apple Music is allowed",
                    subtitle: "Could not check your subscription. Open the Music app, then tap to try again.", accessory: .chevron,
                    action: { Task { await apple.refreshAccess() } }
                )
                .accessibilityIdentifier("apple-unreadable")
            case .ready:
                PLListRow(icon: "music-2", tile: .red, title: "Apple Music is ready", subtitle: "Listen plays from your subscription.")
                    .accessibilityIdentifier("apple-ready")
            }
        }
        .task { await apple.refreshAccess() }
    }
}

extension SpotifyAccount {
    /// The same sign-in from Settings and from Listen: Spotify's sheet over the app.
    func connect(using session: WebAuthenticationSession) async {
        await connect { url in
            try await session.authenticate(using: url, callback: .customScheme(SpotifyRequests.callbackScheme), additionalHeaderFields: [:])
        }
    }
}

/// Settings: Connect Spotify (device only), who is connected, Disconnect and the month to sign in again.
struct SpotifySettingsGroup: View {
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(\.openURL) private var openURL
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(\.webAuthenticationSession) private var webAuthentication

    var body: some View {
        if spotify.isAvailable {
            PLListGroup(
                header: "Spotify",
                footer:
                    "Plays the recording of the song you practise from your own Spotify Premium, with the chart on screen. Your sign-in stays on this device; nothing about it is sent to PraiseLineup. Connecting Spotify means agreeing to the terms of use."
            ) {
                if let tokens = spotify.tokens {
                    PLListRow(
                        icon: "music-2", tile: .sky, title: String(localized: "Connected as \(tokens.displayName)"),
                        subtitle: String(localized: "Sign in again by \(tokens.signInAgainBy.formatted(.dateTime.month(.wide).year()))")
                    )
                    .accessibilityIdentifier("spotify-connected")
                    PLListRow(
                        title: "Disconnect Spotify", destructive: true,
                        action: {
                            playback.stop()
                            spotify.disconnect()
                        }
                    )
                    .accessibilityIdentifier("spotify-disconnect")
                } else {
                    PLListRow(
                        icon: "music-2", tile: .sky, title: spotify.isConnecting ? "Connecting…" : "Connect Spotify",
                        subtitle: spotify.problem?.message, accessory: .chevron, action: connect
                    )
                    .accessibilityIdentifier("spotify-connect")
                }
                PLListRow(icon: "scroll-text", tile: .dawn, title: "Terms of use", accessory: .chevron, action: { openURL(PLContact.termsOfUse) })
                    .accessibilityIdentifier("spotify-terms")
            }
        }
    }

    private func connect() {
        Task { await spotify.connect(using: webAuthentication) }
    }
}
