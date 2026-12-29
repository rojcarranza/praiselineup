// it also leaves another sound its session, and a key listen ending under a playing holder brings playback back

import Foundation
import Testing

@testable import PracticeAudio

/// Who holds the audio session (PLS-400, candidate 11): letting it go stops every engine still sounding, so it goes only when the
/// last holder is done, and a listen that ends under a playing holder gives the playback category back instead.
@MainActor
struct PlaybackSessionTests {
    private final class Log {
        var calls: [String] = []
    }

    private func make() -> (PlaybackSession, Log) {
        let log = Log()
        let session = PlaybackSession(
            activate: { log.calls.append($0 ? "play-mixed" : "play") },
            deactivate: { log.calls.append("inactive") },
            listen: { log.calls.append($0 ? "record-and-play" : "record") })
        return (session, log)
    }

    /// Source: the captain's fault 1 - stopping or restarting the click silenced another sound that still showed it playing.
    @Test func stoppingTheClickLeavesARecordingItsSession() {
        let (session, log) = make()
        let click = NSObject()
        let recording = NSObject()
        session.claim(by: recording, mixesWithOthers: false)
        session.claim(by: click)
        session.release(by: click)
        session.claim(by: click)
        session.release(by: click)
        #expect(!log.calls.contains("inactive"), "the click let the session go under the recording")
        #expect(session.state == .playing)
        session.release(by: recording)
        #expect(log.calls.last == "inactive")
        #expect(session.state == .inactive)
    }

    /// Source: fault 2 - listening for a key ended by letting the session go under the recording.
    @Test func endingAListenUnderAPlayingHolderBringsPlaybackBack() {
        let (session, log) = make()
        let recording = NSObject()
        let listener = NSObject()
        session.claim(by: recording, mixesWithOthers: false)
        session.startListening(by: listener)
        #expect(session.state == .listening)
        session.stopListening(by: listener)
        #expect(log.calls == ["play", "record", "play"])
        #expect(session.state == .playing)
    }

    /// Source: the owner's yes to the finish sound in Silent Mode, which only the tuner asked for: the key finder's session stays the recording one,
    /// and a call gives each back what it had.
    @Test func onlyAListenerThatPlaysASoundOpensTheSessionForBoth() {
        let (session, log) = make()
        let tuner = NSObject()
        let keyFinder = NSObject()
        session.startListening(by: tuner, playsSound: true)
        session.interruptionBegan()
        session.interruptionEnded(shouldResume: true)
        session.stopListening(by: tuner)
        #expect(log.calls == ["record-and-play", "record-and-play", "inactive"])
        log.calls = []
        session.startListening(by: keyFinder)
        session.interruptionBegan()
        session.interruptionEnded(shouldResume: true)
        #expect(log.calls == ["record", "record"])
    }

    @Test func aListenAloneLetsTheSessionGoWhenItEnds() {
        let (session, log) = make()
        let listener = NSObject()
        session.startListening(by: listener)
        session.stopListening(by: listener)
        #expect(log.calls == ["record", "inactive"])
        #expect(session.state == .inactive)
    }

    @Test func aClaimWhileListeningLeavesTheMicrophoneOpenUntilItEnds() {
        let (session, log) = make()
        let click = NSObject()
        let listener = NSObject()
        session.startListening(by: listener)
        session.claim(by: click)
        #expect(log.calls == ["record"])
        #expect(session.state == .listening)
        session.stopListening(by: listener)
        #expect(log.calls == ["record", "play-mixed"])
        #expect(session.state == .playing)
    }

    /// Other apps' audio mixes in under the click alone; a recording on top of it stops that until the recording is done.
    @Test func otherAudioMixesInOnlyWhileEveryHolderAllowsIt() {
        let (session, log) = make()
        let click = NSObject()
        let recording = NSObject()
        session.claim(by: click)
        session.claim(by: recording, mixesWithOthers: false)
        session.release(by: recording)
        #expect(log.calls == ["play-mixed", "play", "play-mixed"])
    }

    @Test func aHolderThatNeverClaimedChangesNothing() {
        let (session, log) = make()
        let click = NSObject()
        session.claim(by: click)
        session.release(by: NSObject())
        session.stopListening(by: NSObject())
        #expect(log.calls == ["play-mixed"])
    }
}
