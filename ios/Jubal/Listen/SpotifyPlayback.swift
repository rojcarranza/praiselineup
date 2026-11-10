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
    /// The address Spotify's app opened this app with after waking it; returns whether it was Spotify's.
    func handle(url: URL) -> Bool
}

/// The recording that plays from the Spotify app while the chart stays on screen (PLS-64 piece two).
@MainActor @Observable
final class SpotifyPlayback {
    enum Status: Equatable { case idle, connecting, ready, notInstalled, failed(String) }

    private(set) var state: SpotifyPlayerState?
    private(set) var status: Status = .idle
    /// The song whose recording was started, so stage mode can tell a song change from the same song.
    private(set) var songID: String?
    private let remote: SpotifyRemote
    private let installed: @MainActor () -> Bool
    private var timeoutTask: Task<Void, Never>?

    init(remote: SpotifyRemote? = nil, installed: @escaping @MainActor () -> Bool = SpotifyPlayback.spotifyInstalled) {
        self.remote = remote ?? AppRemoteSpotify()
        self.installed = installed
        self.remote.onState = { [weak self] in
            self?.state = $0
            self?.status = .ready
            self?.timeoutTask?.cancel()
        }
        self.remote.onConnection = { [weak self] ok in
            guard let self else { return }
            guard !ok else { return }
            timeoutTask?.cancel()
            // Only a connection the person is waiting for fails; a disconnect after stop() or while playing is not an error.
            if status == .connecting { status = .failed("Could not reach the Spotify app.") }
            state = nil
        }
    }

    /// Whether the Spotify app is on this phone (the Info.plist lists the spotify scheme for this check).
    static func spotifyInstalled() -> Bool { UIApplication.shared.canOpenURL(URL(string: "spotify:")!) }

    var isPlaying: Bool { state.map { !$0.isPaused } ?? false }
    var hasRecording: Bool { state != nil }

    func play(uri: String, songID: String, account: SpotifyAccount) async {
        guard installed() else { status = .notInstalled; return }
        timeoutTask?.cancel()
        status = .connecting
        do {
            let token = try await account.validAccessToken()
            self.songID = songID
            remote.play(uri: uri, token: token)
            // Waking the Spotify app can end with the person never coming back: say so instead of waiting for ever.
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(20))
                if let self, status == .connecting { status = .failed("Spotify did not answer. Open the Spotify app, then try Play again.") }
            }
        } catch let failure as SpotifyFailure {
            status = .failed(failure.message)
        } catch {
            status = .failed("Could not reach Spotify.")
        }
    }

    func toggle() { guard let state else { return }; state.isPaused ? remote.resume() : remote.pause() }
    func pause() { if isPlaying { remote.pause() } }
    func seek(to seconds: TimeInterval) { remote.seek(to: seconds) }

    func stop() {
        timeoutTask?.cancel()
        remote.pause(); remote.disconnect(); state = nil; songID = nil; status = .idle
    }

    func handle(url: URL) { _ = remote.handle(url: url) }

    /// Test launches only (`-peSpotify demo`): a recording already playing for the song, so the strip and the stage control can be seen without Spotify.
    func showDemo(songID: String) {
        self.songID = songID
        state = SpotifyPlayerState(uri: "spotify:track:demo", title: "Who You Say I Am", artist: "Hillsong Worship", position: 74, duration: 303, isPaused: false, readAt: Date())
        status = .ready
    }
}

/// A remote that does nothing, for the `-peSpotify demo` test launch.
@MainActor final class DemoRemote: SpotifyRemote {
    var onState: ((SpotifyPlayerState) -> Void)?
    var onConnection: ((Bool) -> Void)?
    func play(uri: String, token: String) {}
    func pause() {}
    func resume() {}
    func seek(to seconds: TimeInterval) {}
    func disconnect() {}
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
