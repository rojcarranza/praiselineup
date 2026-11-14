import AVFoundation

/// What the app's one audio session is doing.
enum AudioSessionState: Equatable {
    /// Nobody holds it; other apps' audio is at full.
    case inactive
    /// The click, the pad or the Play along recording sounds.
    case playing
    /// The microphone is open for the tuner or the key finder. The session records then, which silences any playback.
    case listening
}

/// Who holds the audio session: the click, the pad (PLS-329) and the Play along recording each claim it while they sound, and the tuner
/// and the key finder each hold it while they listen. The session is let go only when the last holder is done, because letting it go
/// stops every engine still playing: stopping the click, or the click moving to the next song's tempo in stage mode, would otherwise cut
/// off the pad or the recording. When a listen ends under a holder still playing, the playback category comes back instead of the
/// session going.
@MainActor
final class PlaybackSession {
    static let shared = PlaybackSession(activate: { mixesWithOthers in
        let session = AVAudioSession.sharedInstance()
        // Errors are ignored: the simulator has no real session and the sound still renders.
        try? session.setCategory(.playback, mode: .default, options: mixesWithOthers ? [.mixWithOthers] : [])
        try? session.setActive(true)
    }, deactivate: {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }, listen: {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.record, mode: .measurement, options: [])
        try? session.setActive(true)
    })

    /// Each playing holder, and whether it lets other apps' audio play along (the click does; a recording does not).
    private var holders: [ObjectIdentifier: Bool] = [:]
    private var listeners: Set<ObjectIdentifier> = []
    private let activate: (_ mixesWithOthers: Bool) -> Void
    private let deactivate: () -> Void
    private let listen: () -> Void

    init(activate: @escaping (Bool) -> Void, deactivate: @escaping () -> Void, listen: @escaping () -> Void = {}) {
        self.activate = activate
        self.deactivate = deactivate
        self.listen = listen
    }

    var state: AudioSessionState {
        if !listeners.isEmpty { return .listening }
        return holders.isEmpty ? .inactive : .playing
    }

    /// Sets the playback category and makes the session active, for `holder` as for the others already holding it. Other apps' audio
    /// mixes in only while every holder allows it. While the microphone is open the claim is kept and the session stays as it is.
    func claim(by holder: AnyObject, mixesWithOthers: Bool = true) {
        holders[ObjectIdentifier(holder)] = mixesWithOthers
        if listeners.isEmpty { activate(holders.values.allSatisfy { $0 }) }
    }

    /// `holder` is done; the session goes, letting other apps' audio back to full, once nobody else holds it. A holder that never
    /// claimed changes nothing.
    func release(by holder: AnyObject) {
        guard holders.removeValue(forKey: ObjectIdentifier(holder)) != nil, listeners.isEmpty else { return }
        if holders.isEmpty { deactivate() } else { activate(holders.values.allSatisfy { $0 }) }
    }

    /// Opens the session for recording, for `listener`.
    func startListening(by listener: AnyObject) {
        listeners.insert(ObjectIdentifier(listener))
        listen()
    }

    /// `listener` is done. The session goes once nobody holds it; under a holder still playing, its playback category comes back.
    func stopListening(by listener: AnyObject) {
        guard listeners.remove(ObjectIdentifier(listener)) != nil, listeners.isEmpty else { return }
        if holders.isEmpty { deactivate() } else { activate(holders.values.allSatisfy { $0 }) }
    }
}
