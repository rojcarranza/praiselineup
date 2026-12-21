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

extension SpotifyRemote {
    func fetchCover() async -> UIImage? { nil }
    func canPlayOnDemand() async -> Bool? { nil }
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
    /// The cover art of the track the Spotify app plays now; nil when it has none or cannot give it.
    func fetchCover() async -> UIImage?
    /// Whether the account in the Spotify app can choose a track (Premium); nil when the Spotify app does not say.
    func canPlayOnDemand() async -> Bool?
    /// The address Spotify's app opened this app with after waking it; returns whether it was Spotify's.
    func handle(url: URL) -> Bool
}

/// The recording that plays from the Spotify app while the chart stays on screen (PLS-64 piece two).
@MainActor @Observable
final class SpotifyPlayback {
    private(set) var state: SpotifyPlayerState?
    /// The cover art of the track in `state`, once Spotify has given it.
    private(set) var cover: UIImage?
    private var coverURI: String?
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
    /// Whether the bar waits at the start of a recording that ended: Spotify was paused before its next song showed under this chart.
    private(set) var endedPick = false

    init(
        remote: SpotifyRemote? = nil, installed: @escaping @MainActor () -> Bool = SpotifyPlayback.spotifyInstalled,
        session: RecordingSession = RecordingSession(),
        startLimit: Duration = .seconds(20), startTick: Duration = .seconds(1)
    ) {
        self.session = session
        self.startLimit = startLimit
        self.startTick = startTick
        self.remote = remote ?? AppRemoteSpotify()
        self.installed = installed
        self.remote.onState = { [weak self] in
            guard let self, session.plays(.spotify) else { return }
            // A start that failed must not sound when Spotify answers it late.
            if let id = session.songID, case .problem = session.phase(for: id) {
                self.remote.pause()
                return
            }
            // The recording that played before this start may still push its state: it is not this song's.
            if let id = session.songID, session.phase(for: id) == .starting, let old = replacedURI, $0.uri == old, old != requestedURI { return }
            // A reconnect after a dropped link takes back only this song's track, not whatever Spotify plays now.
            if let id = session.songID, session.phase(for: id) == .linkLost, $0.uri != requestedURI { return }
            // The pick's own end: Spotify autoplays its next song, so it is paused before that song shows under this chart. The bar keeps the
            // pick at its start and Play, as after a lost link, plays it again.
            if let id = session.songID, session.phase(for: id) == .playing, let pick = requestedURI, $0.uri != pick {
                if !session.movedOn, let prior = state, prior.uri == pick, prior.duration - prior.position(at: Date()) <= Self.endWindow {
                    self.remote.pause()
                    var frozen = prior
                    frozen.position = 0
                    frozen.isPaused = true
                    frozen.readAt = Date()
                    state = frozen
                    endedPick = true
                    session.handle(.linkLost(.spotify, at: 0))
                    return
                }
                // The person changed the track in Spotify mid-song: the bar names it and offers Use for this song or Back to the pick.
                session.handle(.movedOn(.spotify))
            } else if session.movedOn, $0.uri == requestedURI {
                session.handle(.movedOnSettled(.spotify))
            }
            // Play on a lost link started the track again: a paused snapshot of it is not the track sounding yet, so the move waits for it.
            let resuming = session.songID.map { session.phase(for: $0) == .starting } == true && session.keptSecond != nil
            if resuming, $0.isPaused || $0.uri != requestedURI { return }
            state = $0
            endedPick = false
            session.handle(.playing(.spotify))
            timeoutTask?.cancel()
            // The kept second is where Play goes (the track starts at 0 after a resume), or where a reconnect goes when the person dragged the
            // bar while the link was lost. Any other reconnect keeps Spotify's own second: the song played or was paused elsewhere meanwhile.
            if let to = session.keptSecond, resuming || session.keptSecondMoved, abs(to - $0.position) > 1 {
                self.remote.seek(to: to)
                state?.position = to
                state?.readAt = Date()
            }
            // The move, or a reconnect that took the track back, uses the kept second up.
            session.handle(.resumeDone)
            loadCover(for: $0.uri)
        }
        self.remote.onConnection = { [weak self] ok in
            guard let self else { return }
            if ok {
                // The Spotify app says whether this account can choose a track: Free cannot, and Spotify no longer tells the Web API.
                Task { [weak self] in
                    guard let self, await self.remote.canPlayOnDemand() == false, session.plays(.spotify), session.songID != nil else { return }
                    fail(session.generation, SpotifyFailure.notPremium.message)
                }
                return
            }
            timeoutTask?.cancel()
            // The bar names the track Spotify plays now, so Play after the lost link resumes that one, not the pick the person left.
            if session.movedOn, let current = state { requestedURI = current.uri }
            // The session tells a start nobody answered from a recording that was playing; a disconnect after stop() is nothing.
            session.handle(.linkLost(.spotify, at: state?.position(at: Date())))
            // A recording that was playing keeps its bar at the second it reached, so Play can pick it up there; a start nobody answered has none.
            if let id = session.songID, session.phase(for: id) == .linkLost, var frozen = state {
                frozen.position = frozen.position(at: Date())
                frozen.isPaused = true
                frozen.readAt = Date()
                state = frozen
            } else {
                state = nil
            }
        }
        session.register(.spotify, stop: { [weak self] in self?.stop() }, pause: { [weak self] in self?.pause() })
    }

    /// How close to the end of the pick a track change counts as the pick ending rather than the person changing the track: Spotify's
    /// Crossfade setting (up to 12 seconds) starts the next song that early.
    private static let endWindow: TimeInterval = 15

    /// Whether the Spotify app is on this phone (the Info.plist lists the spotify scheme for this check).
    static func spotifyInstalled() -> Bool { UIApplication.shared.canOpenURL(URL(string: "spotify:")!) }

    var isPlaying: Bool { state.map { !$0.isPaused } ?? false }
    var hasRecording: Bool { state != nil }

    func play(uri: String, songID: String, mode: RecordingMode = .recording, account: SpotifyAccount) async {
        timeoutTask?.cancel()
        replacedURI = state?.uri ?? replacedURI
        requestedURI = uri
        cover = nil
        coverURI = nil
        endedPick = false
        state = nil
        let start = session.handle(.start(songID: songID, service: .spotify, mode: mode))
        await begin(uri, start: start, account: account)
    }

    /// Plays the track on the Spotify app for the start numbered `start`.
    private func begin(_ uri: String, start: Int, account: SpotifyAccount) async {
        // The start stops the other player's recording with its strip, so nothing sounds without a control; the song then says Spotify is missing.
        guard installed() else {
            session.handle(.failed(start: start, service: .spotify, .notInstalled))
            return
        }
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
        remote.pause()
        remote.disconnect()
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

    /// Play on a bar whose link dropped: the same track starts again and moves to the second the bar shows. It may open the Spotify app for a moment.
    func resumeAfterLinkLost(account: SpotifyAccount) async {
        guard session.plays(.spotify), let id = session.songID, session.phase(for: id) == .linkLost,
            let uri = requestedURI ?? state?.uri
        else { return }
        timeoutTask?.cancel()
        endedPick = false
        let start = session.handle(.resume(.spotify))
        await begin(uri, start: start, account: account)
    }

    private func loadCover(for uri: String) {
        guard coverURI != uri else { return }
        coverURI = uri
        Task { [weak self] in
            guard let image = await self?.remote.fetchCover() else { return }
            guard let self, coverURI == uri else { return }
            cover = image
        }
    }

    func toggle() {
        guard let state else { return }
        state.isPaused ? remote.resume() : remote.pause()
    }
    func pause() { if isPlaying { remote.pause() } }
    /// With the link lost, or Play bringing the recording back, nothing can be sent to Spotify: the bar moves the second Play will pick up at instead.
    func seek(to seconds: TimeInterval) {
        if session.keptSecond != nil {
            session.handle(.keptSecond(seconds))
            state?.position = seconds
            state?.readAt = Date()
        } else {
            remote.seek(to: seconds)
        }
    }

    /// Use for this song: the track Spotify plays now becomes the song's pick, kept on this device, and the bar goes back to showing a pick.
    func useMovedOn(songID: String, mode: RecordingMode, store: RememberedRecordings = RememberedRecordings()) {
        guard session.movedOn, session.songID == songID, let now = state else { return }
        store.setTrack(SpotifyTrack(uri: now.uri, title: now.title, artist: now.artist, duration: now.duration), for: songID, mode: mode)
        requestedURI = now.uri
        session.handle(.movedOnSettled(.spotify))
    }

    /// Back to the pick: the song's pick starts again from the beginning.
    func backToPick(account: SpotifyAccount) async {
        guard session.movedOn, let id = session.songID, let uri = requestedURI else { return }
        await play(uri: uri, songID: id, mode: session.version(for: id) ?? .recording, account: account)
    }

    func stop() {
        timeoutTask?.cancel()
        endedPick = false
        remote.pause()
        remote.disconnect()
        state = nil
        cover = nil
        coverURI = nil
        session.handle(.stopped(.spotify))
    }

    func handle(url: URL) { _ = remote.handle(url: url) }

    #if DEBUG
        /// Test launches only (`-plState spotify=demo`): a recording already playing for the song, so the strip and the stage control can be seen without Spotify.
        /// `-plState spotify=lost` shows the bar after the link to the Spotify app dropped.
        /// `-plState spotify=moved` shows the bar after Spotify moved to another track than the pick.
        func showDemo(songID: String, linkLost: Bool = false, movedOn: Bool = false) {
            session.showDemo(songID: songID, service: .spotify)
            state = SpotifyPlayerState(
                uri: "spotify:track:demo", title: "Who You Say I Am", artist: "Hillsong Worship", position: 74, duration: 303, isPaused: false, readAt: Date())
            cover = DemoCover.image
            if linkLost {
                session.handle(.linkLost(.spotify, at: 74))
                state?.isPaused = true
            }
            if movedOn {
                requestedURI = "spotify:track:demo"
                state = SpotifyPlayerState(
                    uri: "spotify:track:other", title: "Oceans (Where Feet May Fail)", artist: "Hillsong UNITED", position: 12, duration: 520, isPaused: false,
                    readAt: Date())
                session.handle(.movedOn(.spotify))
            }
        }
    #endif
}

#if DEBUG
    /// A drawn cover for the demo launches (`-plState spotify=demo`, `-plState appleMusic=demo`), so the bar shows art without reaching a service.
    enum DemoCover {
        static let image: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200)).image { context in
            let colors = [UIColor(red: 0.18, green: 0.35, blue: 0.55, alpha: 1).cgColor, UIColor(red: 0.85, green: 0.55, blue: 0.30, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 200, y: 200), options: [])
            }
        }
    }
#endif

#if DEBUG
    /// Spotify's Web API for the `-plState spotify=demo` test launch: a search answers with three fixed recordings, so Listen's results and the saved
    /// pick can be seen and tested without Spotify; every other request is refused.
    enum DemoSpotifyWeb {
        static let search = #"""
            {"tracks":{"items":[
            {"uri":"spotify:track:demo","name":"Who You Say I Am","artists":[{"name":"Hillsong Worship"}],"duration_ms":303000},
            {"uri":"spotify:track:demolive","name":"Who You Say I Am (Live)","artists":[{"name":"Hillsong Worship"}],"duration_ms":338000},
            {"uri":"spotify:track:demosing","name":"Who You Say I Am (Instrumental)","artists":[{"name":"Worship Backing Band"}],"duration_ms":301000}
            ]}}
            """#

        static func answer(_ request: URLRequest) async throws -> (Data, Int) {
            request.url?.path == "/v1/search" ? (Data(search.utf8), 200) : (Data(), 404)
        }
    }
#endif

#if DEBUG
    /// A remote that does nothing, for the `-plState spotify=demo` test launch.
    @MainActor final class DemoRemote: SpotifyRemote {
        var onState: ((SpotifyPlayerState) -> Void)?
        var onConnection: ((Bool) -> Void)?
        func play(uri: String, token: String) {}
        /// The demo track's state as the player would push it, paused or playing, so the bar's Play and Pause show in demo launches.
        private func push(paused: Bool) {
            onState?(
                SpotifyPlayerState(
                    uri: "spotify:track:demo", title: "Who You Say I Am", artist: "Hillsong Worship", position: 74, duration: 303, isPaused: paused,
                    readAt: Date())
            )
        }
        func pause() { push(paused: true) }
        func resume() { push(paused: false) }
        /// The demo recording plays on from the second it is moved to, so a test sees where a button took the bar.
        func seek(to seconds: TimeInterval) {
            onState?(
                SpotifyPlayerState(
                    uri: "spotify:track:demo", title: "Who You Say I Am", artist: "Hillsong Worship", position: seconds, duration: 303, isPaused: false,
                    readAt: Date()))
        }
        func disconnect() {}
        func reconnect(token: String) {}
        func handle(url: URL) -> Bool { false }
    }
#endif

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

    private var lastTrack: SPTAppRemoteTrack?

    func fetchCover() async -> UIImage? {
        guard let latest = lastTrack, let images = remote?.imageAPI else { return nil }
        nonisolated(unsafe) let track = latest
        nonisolated(unsafe) let api = images
        return await withCheckedContinuation { continuation in
            api.fetchImage(forItem: track, with: CGSize(width: 300, height: 300)) { image, _ in continuation.resume(returning: image as? UIImage) }
        }
    }

    func canPlayOnDemand() async -> Bool? {
        guard let user = remote?.userAPI else { return nil }
        nonisolated(unsafe) let api = user
        return await withCheckedContinuation { continuation in
            api.fetchCapabilities { capabilities, _ in continuation.resume(returning: (capabilities as? SPTAppRemoteUserCapabilities)?.canPlayOnDemand) }
        }
    }

    func pause() { remote?.playerAPI?.pause(nil) }
    func resume() { remote?.playerAPI?.resume(nil) }
    func seek(to seconds: TimeInterval) { remote?.playerAPI?.seek(toPosition: Int(seconds * 1000), callback: nil) }
    func disconnect() {
        pendingURI = nil
        remote?.disconnect()
    }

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
            if let uri = pendingURI {
                appRemote.playerAPI?.play(uri, callback: nil)
                pendingURI = nil
            }
            onConnection?(true)
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        nonisolated(unsafe) let appRemote = appRemote
        MainActor.assumeIsolated {
            // The Spotify app is not running: this wakes it, plays the track, and Spotify opens this app again with a token.
            guard let uri = pendingURI else {
                onConnection?(false)
                return
            }
            Task { @MainActor in
                if !(await appRemote.authorizeAndPlayURI(uri)) {
                    self.pendingURI = nil
                    self.onConnection?(false)
                }
            }
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        MainActor.assumeIsolated { onConnection?(false) }
    }

    // MARK: SPTAppRemotePlayerStateDelegate

    nonisolated func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) {
        nonisolated(unsafe) let playerState = playerState
        MainActor.assumeIsolated {
            lastTrack = playerState.track
            onState?(
                SpotifyPlayerState(
                    uri: playerState.track.uri, title: playerState.track.name, artist: playerState.track.artist.name,
                    position: TimeInterval(playerState.playbackPosition) / 1000, duration: TimeInterval(playerState.track.duration) / 1000,
                    isPaused: playerState.isPaused, readAt: Date()))
        }
    }
}
