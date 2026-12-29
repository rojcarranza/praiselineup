import AVFoundation

/// What the app's one audio session is doing.
public enum AudioSessionState: Equatable, Sendable {
    /// Nobody holds it; other apps' audio is at full.
    case inactive
    /// The click or the pad sounds.
    case playing
    /// The microphone is open for the tuner or the key finder. For the key finder alone the session only records,
    /// which silences any playback; for the tuner it also plays, so its chime sounds.
    case listening
    /// iOS took the audio (a call, Siri, an alarm) and has not given it back. Every holder has been told (`AudioRun.systemStopped`).
    case interrupted
}

/// Who holds the audio session: the click and the pad (PLS-329) each claim it while they sound, and the tuner
/// and the key finder each hold it while they listen. The session is let go only when the last holder is done, because letting it go
/// stops every engine still playing: stopping the click, or the click moving to the next song's tempo in stage mode, would otherwise cut
/// off the pad. When a listen ends under a holder still playing, the playback category comes back instead of the
/// session going.
///
/// The session also observes iOS's interruptions once, and tells each holder and listener (`AudioRunEvent.systemStopped`, then
/// `systemResumed(shouldResume:)`), so every sound follows `AudioRun`'s one rule after a call.
@MainActor
public final class PlaybackSession {
    #if os(iOS)
        public static let shared = PlaybackSession(
            activate: { mixesWithOthers in
                let session = AVAudioSession.sharedInstance()
                // Errors are ignored: the simulator has no real session and the sound still renders.
                try? session.setCategory(.playback, mode: .default, options: mixesWithOthers ? [.mixWithOthers] : [])
                try? session.setActive(true)
            },
            deactivate: {
                try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            },
            listen: { playsSound in
                let session = AVAudioSession.sharedInstance()
                if playsSound {
                    // To the loud speaker, not the one at the ear, and to Bluetooth headphones without taking their microphone. This category
                    // sounds in Silent Mode.
                    try? session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
                } else {
                    try? session.setCategory(.record, mode: .measurement, options: [])
                }
                // iOS keeps the phone from tapping while an app records, unless it asks.
                try? session.setAllowHapticsAndSystemSoundsDuringRecording(playsSound)
                try? session.setActive(true)
            }, observesInterruptions: true)
    #else
        /// macOS, where only the package's tests run, has no audio session to claim.
        public static let shared = PlaybackSession(activate: { _ in }, deactivate: {})
    #endif

    /// Each playing holder, and whether it lets other apps' audio play along (the click does; the tuner's reference tone does not).
    private var holders: [ObjectIdentifier: Bool] = [:]
    /// Each listener, and whether it also plays a sound of its own while it listens (the tuner does; the key finder does not).
    private var listeners: [ObjectIdentifier: Bool] = [:]
    /// What each holder and listener does when iOS stops or gives back the audio.
    private var onSystemEvent: [ObjectIdentifier: (AudioRunEvent) -> Void] = [:]
    private var interrupted = false
    private nonisolated(unsafe) var interruptionObserver: NSObjectProtocol?
    private let activate: (_ mixesWithOthers: Bool) -> Void
    private let deactivate: () -> Void
    private let listen: (_ playsSound: Bool) -> Void

    /// `observesInterruptions` is true for the app's own session only; a test sends the two moves itself.
    public init(
        activate: @escaping (Bool) -> Void, deactivate: @escaping () -> Void, listen: @escaping (Bool) -> Void = { _ in }, observesInterruptions: Bool = false
    ) {
        self.activate = activate
        self.deactivate = deactivate
        self.listen = listen
        #if os(iOS)
            if observesInterruptions {
                interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) {
                    [weak self] note in
                    let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
                    let options =
                        (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init(rawValue:)) ?? []
                    MainActor.assumeIsolated {
                        switch type {
                        case .began?: self?.interruptionBegan()
                        case .ended?: self?.interruptionEnded(shouldResume: options.contains(.shouldResume))
                        case nil: break
                        @unknown default: break
                        }
                    }
                }
            }
        #endif
    }

    deinit { if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) } }

    public var state: AudioSessionState {
        if interrupted { return .interrupted }
        if !listeners.isEmpty { return .listening }
        return holders.isEmpty ? .inactive : .playing
    }

    /// Sets the playback category and makes the session active, for `holder` as for the others already holding it. Other apps' audio
    /// mixes in only while every holder allows it. While the microphone is open the claim is kept and the session stays as it is.
    func claim(by holder: AnyObject, mixesWithOthers: Bool = true, onSystemEvent: ((AudioRunEvent) -> Void)? = nil) {
        holders[ObjectIdentifier(holder)] = mixesWithOthers
        // A new claim means iOS gave the audio back, even if it never said so (another app's audio took it and left).
        interrupted = false
        if let onSystemEvent { self.onSystemEvent[ObjectIdentifier(holder)] = onSystemEvent }
        if listeners.isEmpty { activate(holders.values.allSatisfy { $0 }) }
    }

    /// `holder` is done; the session goes, letting other apps' audio back to full, once nobody else holds it. A holder that never
    /// claimed changes nothing.
    public func release(by holder: AnyObject) {
        let id = ObjectIdentifier(holder)
        let held = holders.removeValue(forKey: id) != nil
        if !listeners.keys.contains(id) { onSystemEvent[id] = nil }
        guard held, listeners.isEmpty else { return }
        if holders.isEmpty { deactivate() } else { activate(holders.values.allSatisfy { $0 }) }
    }

    /// Opens the session for recording, for `listener`; also for its own sound when it `playsSound`.
    public func startListening(by listener: AnyObject, playsSound: Bool = false, onSystemEvent: ((AudioRunEvent) -> Void)? = nil) {
        listeners[ObjectIdentifier(listener)] = playsSound
        interrupted = false
        if let onSystemEvent { self.onSystemEvent[ObjectIdentifier(listener)] = onSystemEvent }
        openForListening()
    }

    private func openForListening() { listen(listeners.values.contains(true)) }

    /// `listener` is done. The session goes once nobody holds it; under a holder still playing, its playback category comes back.
    public func stopListening(by listener: AnyObject) {
        let id = ObjectIdentifier(listener)
        let listened = listeners.removeValue(forKey: id) != nil
        if !holders.keys.contains(id) { onSystemEvent[id] = nil }
        guard listened, listeners.isEmpty else { return }
        if holders.isEmpty { deactivate() } else { activate(holders.values.allSatisfy { $0 }) }
    }

    // MARK: iOS interruptions

    /// iOS took the audio: every holder and listener is told once.
    func interruptionBegan() {
        guard !interrupted else { return }
        interrupted = true
        send(.systemStopped)
    }

    /// iOS gave the audio back. When it offers to resume, the session is made active again first (a holder that carries on needs it),
    /// then each holder and listener is told; each decides to carry on or stay stopped, and a stopped one lets the session go itself.
    func interruptionEnded(shouldResume: Bool) {
        // Always sent, even when a claim cleared `interrupted` meanwhile: each sound acts only if it is `suspended`, so a late notice is harmless.
        interrupted = false
        if shouldResume {
            if !listeners.isEmpty { openForListening() } else if !holders.isEmpty { activate(holders.values.allSatisfy { $0 }) }
        }
        send(.systemResumed(shouldResume: shouldResume))
    }

    private func send(_ event: AudioRunEvent) {
        for handler in Array(onSystemEvent.values) { handler(event) }
    }
}
