import Foundation
import SpotifyiOS
import UIKit

/// What the Spotify app reports about the recording it plays.
struct SpotifyPlayerState: Equatable {
    var uri: String
    var title: String
    var artist: String
    var position: TimeInterval
    var duration: TimeInterval
    var isPaused: Bool
    /// When `position` was read, so the strip can move the bar between Spotify's pushes (it sends state on a change, not every second).
    var readAt: Date

    func position(at now: Date) -> TimeInterval {
        isPaused ? position : min(duration, position + now.timeIntervalSince(readAt))
    }
}

/// The Spotify app's remote control. The real one talks to the Spotify iOS SDK's App Remote; tests use a stand-in.
@MainActor
protocol SpotifyRemote: AnyObject {
    var onState: ((SpotifyPlayerState) -> Void)? { get set }
    var onConnection: ((Bool) -> Void)? { get set }
    /// Plays the track, connecting to the Spotify app first (waking it when it is not running).
    func play(uri: String, token: String)
    func pause()
    func resume()
    func seek(to seconds: TimeInterval)
    func disconnect()
    /// Connects again to the Spotify app when it is running, without playing anything and without waking it.
    func reconnect(token: String)
    /// The address Spotify's app opened this app with after waking it; returns whether it was Spotify's.
    func handle(url: URL) -> Bool
}

/// The recording that plays from the Spotify app while the chart stays on screen (PLS-64 piece two).
@MainActor @Observable
final class SpotifyPlayback {
    private(set) var state: SpotifyPlayerState?
    /// What each song's recording is doing; the strip, the stage control and Listen read it.
    let session: RecordingSession
    private let remote: SpotifyRemote
    private let installed: @MainActor () -> Bool
    private var timeoutTask: Task<Void, Never>?
    /// Whether this app is in front. The wake limit counts only then: a first approval inside the Spotify app must not spend it.
    private(set) var isActive = true
    /// How long Spotify has to answer a start while the app is in front, and how often that is counted (a test shortens both).
    private let startLimit: Duration
    private let startTick: Duration
    /// The track asked for, and the one that played before it, so a late push of the old one is not taken for the new one.
    private var requestedURI: String?
    private var replacedURI: String?

    init(remote: SpotifyRemote? = nil, installed: @escaping @MainActor () -> Bool = SpotifyPlayback.spotifyInstalled, session: RecordingSession = RecordingSession(),
         startLimit: Duration = .seconds(20), startTick: Duration = .seconds(1)) {
        self.session = session
        self.startLimit = startLimit
        self.startTick = startTick
        self.remote = remote ?? AppRemoteSpotify()
        self.installed = installed
        self.remote.onState = { [weak self] in
            guard let self, session.plays(.spotify) else { return }
            // A start that failed must not sound when Spotify answers it late.
            if let id = session.songID, case .problem = session.phase(for: id) { self.remote.pause(); return }
            // The recording that played before this start may still push its state: it is not this song's.
            if let id = session.songID, session.phase(for: id) == .starting, let old = replacedURI, $0.uri == old, old != requestedURI { return }
            // A reconnect after a dropped link takes back only this song's track, not whatever Spotify plays now.
            if let id = session.songID, session.phase(for: id) == .linkLost, $0.uri != requestedURI { return }
            state = $0
            session.handle(.playing(.spotify))
            timeoutTask?.cancel()
        }
        self.remote.onConnection = { [weak self] ok in
            guard let self else { return }
            guard !ok else { return }
            timeoutTask?.cancel()
            // The session tells a start nobody answered from a recording that was playing; a disconnect after stop() is nothing.
            session.handle(.linkLost(.spotify))
            state = nil
        }
        session.register(.spotify, stop: { [weak self] in self?.stop() }, pause: { [weak self] in self?.pause() })
    }

    /// Whether the Spotify app is on this phone (the Info.plist lists the spotify scheme for this check).
    static func spotifyInstalled() -> Bool { UIApplication.shared.canOpenURL(URL(string: "spotify:")!) }

    var isPlaying: Bool { state.map { !$0.isPaused } ?? false }
    var hasRecording: Bool { state != nil }

    func play(uri: String, songID: String, mode: RecordingMode = .recording, account: SpotifyAccount) async {
        timeoutTask?.cancel()
        replacedURI = state?.uri ?? replacedURI; requestedURI = uri
        state = nil
        let start = session.handle(.start(songID: songID, service: .spotify, mode: mode))
        // The start stops the other player's recording with its strip, so nothing sounds without a control; the song then says Spotify is missing.
        guard installed() else { session.handle(.failed(start: start, service: .spotify, .notInstalled)); return }
        do {
            let token = try await account.validAccessToken()
            // Another song's start came while the token was fetched: it plays, this one does not.
            guard session.isCurrent(start) else { return }
            remote.play(uri: uri, token: token)
            // Waking the Spotify app can end with the person never coming back: say so instead of waiting for ever.
            let (limit, tick) = (startLimit, startTick)
            timeoutTask = Task { [weak self] in
                var left = limit
                // Only time in front counts: while the person is in the Spotify app, the limit waits.
                while left > .zero {
                    try? await Task.sleep(for: tick)
                    guard !Task.isCancelled, let self else { return }
                    if isActive { left -= tick }
                }
                guard let self else { return }
                if session.isCurrent(start), let id = session.songID, session.phase(for: id) == .starting {
                    fail(start, String(localized: "Spotify did not answer. Open the Spotify app, then try Play again."))
                }
            }
        } catch let failure as SpotifyFailure {
            if session.isCurrent(start) { fail(start, failure.message) }
        } catch {
            if session.isCurrent(start) { fail(start, String(localized: "Could not reach Spotify.")) }
        }
    }

    /// The start failed: say so on that song, and stop what was playing before it.
    private func fail(_ start: Int, _ message: String) {
        remote.pause(); remote.disconnect()
        state = nil
        session.handle(.failed(start: start, service: .spotify, .message(message)))
    }

    /// The app went to the background or came back. On return, a recording whose link dropped while away connects again,
    /// so pause and seek work; it does not play the track again and does not wake Spotify when it is not running.
    func appActive(_ active: Bool, account: SpotifyAccount) async {
        isActive = active
        guard active, session.plays(.spotify), let id = session.songID, session.phase(for: id) == .linkLost else { return }
        guard let token = try? await account.validAccessToken(), session.plays(.spotify), session.phase(for: id) == .linkLost else { return }
        remote.reconnect(token: token)
    }

    func toggle() { guard let state else { return }; state.isPaused ? remote.resume() : remote.pause() }
    func pause() { if isPlaying { remote.pause() } }
    func seek(to seconds: TimeInterval) { remote.seek(to: seconds) }

    func stop() {
        timeoutTask?.cancel()
        remote.pause(); remote.disconnect(); state = nil; session.handle(.stopped(.spotify))
    }

    func handle(url: URL) { _ = remote.handle(url: url) }

    /// Test launches only (`-plSpotify demo`): a recording already playing for the song, so the strip and the stage control can be seen without Spotify.
    func showDemo(songID: String) {
        session.showDemo(songID: songID, service: .spotify)
        state = SpotifyPlayerState(uri: "spotify:track:demo", title: "Who You Say I Am", artist: "Hillsong Worship", position: 74, duration: 303, isPaused: false, readAt: Date())
    }
}

/// A remote that does nothing, for the `-plSpotify demo` test launch.
@MainActor final class DemoRemote: SpotifyRemote {
    var onState: ((SpotifyPlayerState) -> Void)?
    var onConnection: ((Bool) -> Void)?
    func play(uri: String, token: String) {}
    func pause() {}
    func resume() {}
    func seek(to seconds: TimeInterval) {}
    func disconnect() {}
    func reconnect(token: String) {}
    func handle(url: URL) -> Bool { false }
}

/// The real remote: the Spotify iOS SDK's App Remote (the Spotify app does the playing; this app only sends play, pause and seek and reads its state).
@MainActor
final class AppRemoteSpotify: NSObject, SpotifyRemote, SPTAppRemoteDelegate, SPTAppRemotePlayerStateDelegate {
    var onState: ((SpotifyPlayerState) -> Void)?
    var onConnection: ((Bool) -> Void)?
    private var remote: SPTAppRemote?
    private var pendingURI: String?
    private var token = ""

    private func make() -> SPTAppRemote {
        if let remote { return remote }
        let configuration = SPTConfiguration(clientID: SpotifyAccount.buildClientID, redirectURL: URL(string: SpotifyRequests.redirectURI)!)
        let r = SPTAppRemote(configuration: configuration, logLevel: .none)
        r.delegate = self
        remote = r
        return r
    }

    func play(uri: String, token: String) {
        let r = make()
        self.token = token
        r.connectionParameters.accessToken = token
        if r.isConnected {
            r.playerAPI?.play(uri, callback: nil)
        } else {
            pendingURI = uri
            r.connect()
        }
    }

    func pause() { remote?.playerAPI?.pause(nil) }
    func resume() { remote?.playerAPI?.resume(nil) }
    func seek(to seconds: TimeInterval) { remote?.playerAPI?.seek(toPosition: Int(seconds * 1000), callback: nil) }
    func disconnect() { pendingURI = nil; remote?.disconnect() }

    func reconnect(token: String) {
        let r = make()
        self.token = token
        r.connectionParameters.accessToken = token
        // No pending track: a failed attempt reports a lost link and never wakes Spotify.
        pendingURI = nil
        if !r.isConnected { r.connect() }
    }

    func handle(url: URL) -> Bool {
        guard url.scheme == SpotifyRequests.callbackScheme else { return false }
        guard let remote, let params = remote.authorizationParameters(from: url), let access = params[SPTAppRemoteAccessTokenKey] else { return false }
        remote.connectionParameters.accessToken = access
        // The wake round trip is done: a second failure ends in an error instead of waking Spotify again.
        pendingURI = nil
        remote.connect()
        return true
    }

    // MARK: SPTAppRemoteDelegate

    nonisolated func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        // Spotify calls its delegate on the main thread; the connection object is only used there.
        nonisolated(unsafe) let appRemote = appRemote
        MainActor.assumeIsolated {
            appRemote.playerAPI?.delegate = self
            appRemote.playerAPI?.subscribe(toPlayerState: nil)
            if let uri = pendingURI { appRemote.playerAPI?.play(uri, callback: nil); pendingURI = nil }
            onConnection?(true)
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        nonisolated(unsafe) let appRemote = appRemote
        MainActor.assumeIsolated {
            // The Spotify app is not running: this wakes it, plays the track, and Spotify opens this app again with a token.
            guard let uri = pendingURI else { onConnection?(false); return }
            Task { @MainActor in if !(await appRemote.authorizeAndPlayURI(uri)) { self.pendingURI = nil; self.onConnection?(false) } }
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        MainActor.assumeIsolated { onConnection?(false) }
    }

    // MARK: SPTAppRemotePlayerStateDelegate

    nonisolated func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) {
        nonisolated(unsafe) let playerState = playerState
        MainActor.assumeIsolated {
            onState?(SpotifyPlayerState(uri: playerState.track.uri, title: playerState.track.name, artist: playerState.track.artist.name,
                                        position: TimeInterval(playerState.playbackPosition) / 1000, duration: TimeInterval(playerState.track.duration) / 1000,
                                        isPaused: playerState.isPaused, readAt: Date()))
        }
    }
}
