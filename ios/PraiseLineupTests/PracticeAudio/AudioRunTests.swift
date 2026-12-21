// a call, Siri or an alarm (`AudioRunTests`, with the pad's in `PadTests`; the captain's answer `resume: carry-on`):
// one interruption reaches every holder and listener once, the click shows as stopped and carry on by themselves only
// when iOS offers to resume, with the tempo and time of the song shown then, the pad stays on and carries on on iOS's
// offer, and the tuner closes its microphone for the call, listens again when iOS gives the audio back and ends a
// listen that its page left during the microphone question)

import AVFoundation
import Foundation
import Testing

@testable import PracticeAudio
@testable import PraiseLineup

/// PLS-492 change 26, "Audio run". Source: the captain's answer `resume: carry-on` - after a phone call ends, the click carries on by itself where iOS allows it, as the pad does; otherwise it stays stopped until tapped. Every sound reads as
/// stopped, never as running, while iOS holds the audio. Source for the tuner: it listens again when its page comes back and closes
/// the microphone when its page is left.
@MainActor
struct AudioRunTests {
    // MARK: The machine

    @Test func aCallStopsASoundingEngineAndItCarriesOnOnlyWhenIOSSaysItMay() {
        #expect(AudioRun.running.after(.systemStopped) == .suspended)
        #expect(AudioRun.suspended.after(.systemResumed(shouldResume: true)) == .starting)
        #expect(AudioRun.starting.after(.started) == .running)
        #expect(AudioRun.suspended.after(.systemResumed(shouldResume: false)) == .stopped)
        #expect(AudioRun.suspended.after(.start) == .starting, "a tap while stopped by a call starts it")
        #expect(AudioRun.suspended.after(.stop) == .stopped)
        #expect(!AudioRun.suspended.isSounding)
    }

    @Test func aStoppedEngineIgnoresTheSystem() {
        #expect(AudioRun.stopped.after(.systemStopped) == .stopped)
        #expect(AudioRun.stopped.after(.systemResumed(shouldResume: true)) == .stopped)
    }

    @Test func anEngineThatCannotStartIsFailedUntilTapped() {
        #expect(AudioRun.starting.after(.startFailed) == .failed)
        #expect(!AudioRun.failed.isSounding)
        #expect(AudioRun.failed.after(.start) == .starting)
    }

    // MARK: The session sends every holder the same two events

    @Test func oneInterruptionReachesEveryHolderAndListener() {
        var calls: [String] = []
        let session = PlaybackSession(activate: { _ in calls.append("play") }, deactivate: { calls.append("inactive") }, listen: { calls.append("record") })
        let click = NSObject()
        let tuner = NSObject()
        var clickSaw: [AudioRunEvent] = []
        var tunerSaw: [AudioRunEvent] = []
        session.claim(by: click, onSystemEvent: { clickSaw.append($0) })
        session.startListening(by: tuner, onSystemEvent: { tunerSaw.append($0) })
        session.interruptionBegan()
        #expect(session.state == .interrupted)
        session.interruptionEnded(shouldResume: true)
        #expect(clickSaw == [.systemStopped, .systemResumed(shouldResume: true)])
        #expect(tunerSaw == clickSaw)
        #expect(session.state == .listening)
        #expect(calls.suffix(1) == ["record"], "the session is made active again before the holders carry on")
    }

    @Test func aReleasedHolderHearsNothingMore() {
        let session = PlaybackSession(activate: { _ in }, deactivate: {})
        let click = NSObject()
        var saw: [AudioRunEvent] = []
        session.claim(by: click, onSystemEvent: { saw.append($0) })
        session.release(by: click)
        session.interruptionBegan()
        #expect(saw.isEmpty)
    }

    @Test func aCallWithNoOfferToResumeLeavesTheSessionToTheHolders() {
        var calls: [String] = []
        let session = PlaybackSession(activate: { _ in calls.append("play") }, deactivate: { calls.append("inactive") })
        let click = NSObject()
        session.claim(by: click)
        session.interruptionBegan()
        session.interruptionEnded(shouldResume: false)
        #expect(calls == ["play"], "the session was not reactivated for a sound that stays stopped")
        #expect(session.state == .playing)
    }

    // MARK: The click

    private func offlineClick() throws -> MetronomeEngine {
        let suite = "audio-run-tests-click"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let offline = AVAudioEngine()
        try offline.enableManualRenderingMode(
            .offline, format: #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)), maximumFrameCount: 4_096)
        return MetronomeEngine(defaults: defaults, engine: offline, managesSession: false)
    }

    @Test func theClickShowsStoppedAfterACallAndCarriesOnWhenIOSOffersToResume() throws {
        let click = try offlineClick()
        click.start(owner: .tools, bpm: 90, time: "4/4", countInBars: 0)
        #expect(click.isPlaying(for: .tools))
        click.systemEvent(.systemStopped)
        #expect(!click.isPlaying, "the click kept its Stop button while silent")
        #expect(click.beatPosition() == nil)
        click.systemEvent(.systemResumed(shouldResume: true))
        #expect(click.isPlaying(for: .tools), "the click did not carry on")
        click.stop()
    }

    @Test func theClickStaysStoppedWhenIOSDoesNotOfferToResume() throws {
        let click = try offlineClick()
        click.start(owner: .song, bpm: 90, time: "4/4", countInBars: 0)
        click.systemEvent(.systemStopped)
        click.systemEvent(.systemResumed(shouldResume: false))
        #expect(!click.isPlaying)
        #expect(click.run == .stopped)
        #expect(click.state == .stopped)
    }

    @Test func aClickLeftWhileStoppedByACallDoesNotComeBackLater() throws {
        let click = try offlineClick()
        click.start(owner: .tools, bpm: 90, time: "4/4", countInBars: 0)
        click.systemEvent(.systemStopped)
        click.stop(for: .tools)
        click.systemEvent(.systemResumed(shouldResume: true))
        #expect(!click.isPlaying, "the Tools click came back after Tools was left")
    }

    /// Source: gate review - a song change in stage mode during a call must not leave the click carrying on with the old song's tempo.
    @Test func aClickStoppedByACallResumesWithTheTempoAndTimeOfTheSongShown() throws {
        let click = try offlineClick()
        click.start(owner: .stage, bpm: 90, time: "4/4", countInBars: 0)
        click.systemEvent(.systemStopped)
        #expect(click.isSuspended(for: .stage))
        click.retuneSuspended(for: .stage, bpm: 140, time: "3/4")
        click.systemEvent(.systemResumed(shouldResume: true))
        #expect(click.isPlaying(for: .stage))
        #expect(click.bpm == 140)
        #expect(click.time == "3/4")
        click.stop()
    }

    // MARK: The tuner

    @Test func aStopDuringTheMicrophoneQuestionEndsTheListenBeforeItStarts() {
        var phase = ListenPhase.off.after(.want)
        #expect(phase == .asking)
        phase = phase.after(.unwant)
        #expect(phase == .off)
        #expect(phase.after(.granted) == .off, "the microphone opened for a page nobody wanted")
    }

    @Test func theTunerListensAgainWhenIOSGivesTheAudioBack() {
        let listening = ListenPhase.asking.after(.granted)
        #expect(listening == .listening)
        let suspended = listening.after(.systemStopped)
        #expect(suspended == .suspended)
        #expect(suspended.after(.systemResumed(shouldResume: true)) == .asking)
        #expect(suspended.after(.systemResumed(shouldResume: false)) == .asking, "the page has no Listen button, so it listens again whatever iOS offers")
        #expect(suspended.after(.unwant) == .off, "leaving the page during a call must not listen again")
        #expect(suspended.after(.want) == .asking, "coming back to the page while stopped listens again")
    }

    /// Source: gate review - iOS does not promise an ended notification after every began (another app's audio takes over and leaves).
    @Test func aNewClaimClearsAnInterruptionThatNeverEnded() {
        let session = PlaybackSession(activate: { _ in }, deactivate: {})
        let recording = NSObject()
        session.claim(by: recording)
        session.interruptionBegan()
        #expect(session.state == .interrupted)
        session.claim(by: recording)
        #expect(session.state == .playing)
    }

    @Test func aRefusedMicrophoneStaysRefusedWhenThePageIsLeft() {
        #expect(ListenPhase.asking.after(.refused) == .denied)
        #expect(ListenPhase.denied.after(.unwant) == .denied)
        #expect(ListenPhase.unavailable.after(.unwant) == .off)
    }

    @Test func theTunerReadsListeningOnlyWhileItsMicrophoneIsOpen() {
        let tuner = Tuner()
        #expect(tuner.status == .idle)
        tuner.markListeningForTests()
        #expect(tuner.status == .listening)
    }
}
