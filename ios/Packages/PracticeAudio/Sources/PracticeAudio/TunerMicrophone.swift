import AVFoundation

/// What the tuner asks of the phone's microphone: the person's leave, and the input opened and closed. A unit test and the replay of rule R12
/// (`proofs/cases/app/Sources/SoundReplay`) put one that records nothing in its place, since an opened input records the Mac's own room.
@MainActor
struct TunerMicrophone {
    var ask: @MainActor () async -> Bool
    var input: @MainActor (AVAudioEngine) -> AVAudioNode
    var start: @MainActor (AVAudioEngine) throws -> Void
    var stop: @MainActor (AVAudioEngine) -> Void

    static let device = TunerMicrophone(
        ask: { await AVAudioApplication.requestRecordPermission() },
        input: { $0.inputNode },
        start: {
            $0.prepare()
            try $0.start()
        },
        stop: { $0.stop() })
}
