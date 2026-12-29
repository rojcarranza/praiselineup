import AVFoundation
import Foundation

@testable import PracticeAudio

/// A speaker that makes no sound and plays until it is told to stop.
@MainActor
final class SilentSpeaker: ChimeSpeaker {
    private var waiting: CheckedContinuation<Void, Never>?
    var sounds: Bool { waiting != nil }
    /// Ended chimes the app has not yet gone on from.
    private(set) var goingOn = 0

    func play(_ chime: FinishChime) async {
        await withCheckedContinuation { waiting = $0 }
        goingOn -= 1
    }

    func stop() {
        guard let waiting else { return }
        self.waiting = nil
        goingOn += 1
        waiting.resume()
    }
}

/// One phone with the app's own tuner and audio session. Only the microphone, the speaker and iOS are stand-ins: iOS refuses a microphone during
/// a call, and tells the app when a call begins and ends.
@MainActor
final class TunerPhone {
    struct Refused: Error {}

    private(set) var shows = false
    private(set) var inFront = true
    private(set) var call = false
    private(set) var isOpen = false
    /// The microphone was open at some moment of this order.
    private(set) var everOpen = false
    private var questions: [CheckedContinuation<Bool, Never>] = []
    private var tones: [CheckedContinuation<Void, Never>] = []
    /// Answered questions and ended notes the app has not yet gone on from: Swift may bring those back through its thread pool, at any time.
    private var goingOn = 0
    private let tuner = Tuner()
    private let speaker = SilentSpeaker()
    private var tuning = false
    /// A call closed this tuner's microphone, and it has not listened since, with its page showing all the while.
    private var waitsForTheCall = false

    /// What rule R12 of proofs/tla/SoundSession.tla says.
    var keepsR12: Bool { !isOpen || (shows && inFront && !call) }
    /// What rule ChimeFits says.
    var keepsChimeFits: Bool { !speaker.sounds || (isOpen && shows && inFront && !call && PlaybackSession.shared.state == .listening) }
    /// A chime sounded at some moment of this order.
    private(set) var everSounded = false

    init() {
        Tuner.microphone = TunerMicrophone(
            ask: { [unowned self] in
                let answer = await withCheckedContinuation { self.questions.append($0) }
                goingOn -= 1
                return answer
            },
            input: { engine in
                let node = AVAudioMixerNode()
                engine.attach(node)
                return node
            },
            start: { [unowned self] _ in
                if call { throw Refused() }
                isOpen = true
                everOpen = true
            },
            stop: { [unowned self] _ in isOpen = false })
        tuner.chimeSpeaker = speaker
        tuner.tonePlayer = { [unowned self] _ in
            await withCheckedContinuation { self.tones.append($0) }
            goingOn -= 1
        }
    }

    /// The steps that can come next: what a person can tap, what iOS can do, and the work the app left waiting.
    var next: [String] {
        var steps = shows ? ["leave"] : ["show"]
        steps.append(inFront ? "behind" : "front")
        steps += call ? ["end", "end without offer"] : ["call"]
        if !questions.isEmpty { steps += ["allow"] }
        if !tones.isEmpty { steps += ["note ends"] }
        if shows && inFront { steps += ["note", "retune"] }
        if isOpen { steps += [speaker.sounds ? "chime ends" : "finish", "headphones"] }
        return steps
    }

    func make(_ step: String) {
        defer { noteTheWait() }
        switch step {
        case "show":
            shows = true
            tuner.page(shows: true)
        case "leave":
            shows = false
            tuner.page(shows: false)
        case "behind", "front":
            inFront = step == "front"
            tuner.app(inFront: inFront)
        case "call":
            call = true
            PlaybackSession.shared.interruptionBegan()
        case "end", "end without offer":
            call = false
            PlaybackSession.shared.interruptionEnded(shouldResume: step == "end")
        case "allow", "refuse":
            goingOn += questions.count
            for question in questions { question.resume(returning: step == "allow") }
            questions = []
        case "note": tuner.playNote(ofString: 0)
        case "note ends":
            goingOn += tones.count
            for tone in tones { tone.resume() }
            tones = []
        case "finish": tuner.playFinish(ofString: 0, isLast: false)
        case "chime ends": speaker.stop()
        case "headphones": NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: tuner.engine)
        case "retune":
            tuning.toggle()
            tuner.use(tuning ? Tuning.named("guitar.dropD")! : .guitarStandard)
        default: fatalError("no step is called \(step)")
        }
    }

    /// The work the app left waiting on the main actor runs, and it goes on from every answer and ended note. This drains the main queue by
    /// hand: a program that waited its own turn with `await` would go through the thread pool each time, a minute for a thousand orders.
    func rest() {
        var drained = false
        DispatchQueue.main.async { drained = true }
        while !drained || goingOn + speaker.goingOn > 0 { CFRunLoopRunInMode(.defaultMode, 0.01, true) }
        noteTheWait()
    }

    private func noteTheWait() {
        if speaker.sounds { everSounded = true }
        if tuner.phase == .suspended { waitsForTheCall = true }
        if isOpen || !shows || !inFront { waitsForTheCall = false }
    }

    /// What rule TunerComesBack of proofs/tla/SoundSession.tla says, once the call has ended, no note sounds and the microphone question is answered.
    func comesBack() -> Bool {
        if call { make("end") }
        rest()
        make("note ends")
        rest()
        make("allow")
        rest()
        return !waitsForTheCall
    }

    var ending: String {
        isOpen ? speaker.sounds ? "listening, chiming" : "listening" : "not listening, \(tuner.phase)"
    }

    /// Leaves the page and lets every waiting question and note go, so the next order starts on a phone with nothing waiting. False when the tuner
    /// kept the microphone or the audio session all the same.
    func close() -> Bool {
        if call { make("end") }
        make("leave")
        rest()
        make("refuse")
        make("note ends")
        rest()
        return !isOpen && !speaker.sounds && PlaybackSession.shared.state == .inactive
    }
}
