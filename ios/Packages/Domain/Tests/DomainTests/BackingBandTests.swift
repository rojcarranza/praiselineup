// the backing band (`BackingBandTests`: each chord keeps its chord and a repeat plays its chorus again, the band
// plays the chord the chart lights on every beat, the bass sounds each root or slash note in the person's key and
// never the capo's, rendered offline through the real player at the chord's first beat, a tempo change keeps it on
// the beat, a bass string is in tune from E1 to A2, nothing but sticks in the count-in, nothing past full scale in
// any style at 250 bpm, the song ends and the last chord rings out)

import AVFoundation
import StarterSongs
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PracticeAudio

/// The backing band (PLS-489, direction A): drums, a plucked bass and a chord pad made in code, played from the chart's chords in time on the click's own
/// clock. The intent is the task's goal: "drums, plucked bass and chord pad made in code, played by the song page's click from the chart's chords in the
/// person's key and tempo". The offline tests render the band through the real player, as the click's timing tests do.
final class BackingBandTests: XCTestCase {
    private let sampleRate = 48_000.0

    private let song = """
        {title: Band Song}
        {time: 4/4}
        {start_of_verse: Verse 1}
        [G]one [C]two [A]three [D]four
        {x_beats: 4 4 4 4}
        {end_of_verse}
        {start_of_chorus: Chorus}
        [C]ring [G]out
        {x_beats: 4 4}
        {end_of_chorus}
        {chorus: Chorus (2x)}
        """

    private func timeline(_ text: String, beatsPerBar: Int = 4) throws -> ChordTimeline {
        try XCTUnwrap(ChordTimeline(sections: ChordPro.parse(text).sections.anchoredToChart, beatsPerBar: beatsPerBar))
    }

    private func arranger(
        _ text: String? = nil, time: String = "4/4", writtenKey: String = "G", key: String = "G", style: BandStyle = .straight,
        bpm: Int = 120, parts: BandParts = .all
    ) throws -> BandArranger {
        let meter = Meter(time: time)
        let display = ChordDisplay(writtenKey: writtenKey, key: key)
        return BandArranger(
            played: try timeline(text ?? song, beatsPerBar: meter.lights).played, display: display, meter: meter, style: style, bpm: bpm, parts: parts)
    }

    private func schedule(_ a: BandArranger, bpm: Double, countInBars: Int = 0) -> ClickSchedule {
        ClickSchedule(
            bpm: bpm * Double(a.style.ticksPerBeat(a.meter)), beatsPerBar: a.ticksPerBar, countInBars: countInBars, sampleRate: sampleRate,
            startSampleTime: Int64(ClickPlayer.startDelay * sampleRate))
    }

    // MARK: Timeline

    // Intent: "ChordTimeline: each entry keeps its chord, and repeated sections play their chords."
    func testEachEntryKeepsItsChordAndARepeatPlaysTheChorusAgain() throws {
        let t = try timeline(song)
        XCTAssertEqual(t.entries.prefix(6).map(\.chord), ["G", "C", "A", "D", "C", "G"])
        XCTAssertEqual(t.entries.last?.replays, ChordTimeline.Entry.Replay(from: 16, length: 8))
        XCTAssertEqual(t.played.map(\.chord), ["G", "C", "A", "D", "C", "G", "C", "G", "C", "G"])
        XCTAssertEqual(t.played.map(\.start), [0, 4, 8, 12, 16, 20, 24, 28, 32, 36])
        XCTAssertEqual(t.played.filter(\.opensSection).map(\.start), [0, 16, 24])
        XCTAssertEqual(t.played.last.map { $0.start + $0.beats }, t.totalBeats)
    }

    // Intent: "the band's chord and the lit chord agree on every beat": the chord the arranger plays on a beat is the one the chart lights.
    func testTheBandPlaysTheChordTheChartLightsOnEveryBeat() throws {
        let t = try timeline(song)
        let band = try arranger()
        for beat in 0..<t.totalBeats {
            let entry = try XCTUnwrap(t.entry(atBeat: beat))
            guard entry.replays == nil else { continue }
            XCTAssertEqual(band.chord(atBeat: beat), entry.chord, "beat \(beat)")
        }
        XCTAssertEqual(band.chord(atBeat: 28), "G", "the repeated chorus plays its own chords: its second bar is G")
        XCTAssertNil(band.chord(atBeat: t.totalBeats), "nothing plays after the last beat")
    }

    // MARK: Chords in the person's key

    // Intent: "the bass sounds each chord's root, or its slash note, at the chord's first beat, in the person's key and not the capo's".
    func testBassPlaysRootsAndSlashNotesInThePersonsKeyAndNeverTheCapos() throws {
        let text = "{start_of_verse}\n[G]a [D/F#]b [Em]c [(C)]d\n{x_beats: 4 4 4 4}\n{end_of_verse}"
        let inG = try arranger(text, key: "G")
        XCTAssertEqual((0..<4).map { inG.bassMidi(atBeat: $0 * 4) }, [31, 30, 28, 36], "G, D/F♯ (F♯), Em and an optional (C)")
        // The song played a whole step up: every root moves with it. A capo changes the shapes the chart shows, never what the band plays.
        let inA = try arranger(text, key: "A")
        XCTAssertEqual((0..<4).map { inA.bassMidi(atBeat: $0 * 4) }, [33, 32, 30, 38], "A, E/G♯, F♯m and (D)")
        XCTAssertNotEqual(ChordDisplay(writtenKey: "G", key: "A", capo: 2).transposition, ChordDisplay(writtenKey: "G", key: "A").transposition)
    }

    // Intent: the spec's slash chord, bass-only mark, optional chord and N.C. rules.
    func testSlashBassOnlyOptionalAndNoChordMarks() throws {
        let text = "{start_of_verse}\n[G]a [/B]b [N.C.]c [(D)]d\n{x_beats: 4 4 4 4}\n{end_of_verse}"
        let band = try arranger(text, parts: [.bass, .pad])
        let pad = band.step(tick: 0).pad
        XCTAssertEqual(pad?.ticks, 16, "the pad holds G through the bass-only mark, one chord of eight beats")
        XCTAssertEqual(band.step(tick: 8).bass?.midi, BandArranger.bassMidi(pitchClass: 11), "the mark moves the bass to B")
        XCTAssertNil(band.step(tick: 8).pad, "and the pad keeps its chord")
        XCTAssertTrue(band.step(tick: 16).isSilent, "N.C. rests the bass and the pad")
        XCTAssertNotNil(band.step(tick: 24).bass, "an optional chord in brackets plays")
        let slash = try arranger("{start_of_verse}\n[D/F#]a\n{x_beats: 4}\n{end_of_verse}", parts: .bass)
        XCTAssertEqual(slash.step(tick: 0).bass?.midi, BandArranger.bassMidi(pitchClass: 6), "a slash chord puts its slash note in the bass")
    }

    // Review finding (resume-drops-held-chord): when the click resumes part way into a chord, the band strikes the chord and bass held there for the
    // steps they have left, instead of leaving the pad silent until the next chord. Oracle: a G held two bars (16 eighths), resumed at bar 2 (step 8),
    // has 8 steps left; in the Ballad the bass's own steps are beats 1 and 3 only, so a resume on beat 1 of bar 2 is struck by the rule, not the table.
    func testAResumePartWayIntoAChordStrikesTheChordAndBassHeldThere() throws {
        let text = "{start_of_verse}\n[G]a [C]b\n{x_beats: 8 4}\n{end_of_verse}"
        let band = try arranger(text, style: .ballad, bpm: 70, parts: [.bass, .pad])
        XCTAssertNil(band.step(tick: 9).pad, "a step inside the chord strikes nothing when the band did not start there")
        let resumed = band.step(tick: 9, first: 9)
        XCTAssertEqual(resumed.pad?.ticks, 7, "the pad strikes G for the seven steps left of it")
        XCTAssertEqual(resumed.pad?.midis, band.step(tick: 0).pad?.midis, "and voices it as the chord's first step did")
        XCTAssertEqual(resumed.bass?.midi, BandArranger.bassMidi(pitchClass: 7), "the bass strikes the G held there")
        XCTAssertNil(band.step(tick: 9).bass, "which the Ballad does not play on that step of its own")
        XCTAssertEqual(band.step(tick: 16, first: 9).pad?.ticks, 8, "the next chord starts as it would have")
    }

    // Intent: the pad's voicing: root, third, fifth and seventh between E3 and G4, nearest the last chord.
    func testPadVoicesRootThirdFifthAndSeventhBetweenE3AndG4NearTheLastChord() throws {
        let cmaj7 = try XCTUnwrap(Chord.parse("Cmaj7"))
        let first = BandArranger.voicing(cmaj7, near: nil)
        XCTAssertEqual(Set(first.map { $0 % 12 }), [0, 4, 7, 11])
        XCTAssertTrue(first.allSatisfy { BandArranger.padRange.contains($0) })
        let next = BandArranger.voicing(try XCTUnwrap(Chord.parse("Am7")), near: first)
        XCTAssertEqual(Set(next.map { $0 % 12 }), [9, 0, 4, 7])
        XCTAssertTrue(next.allSatisfy { BandArranger.padRange.contains($0) })
        let distance = Double(next.reduce(0, +) - first.reduce(0, +)).magnitude / 4
        XCTAssertLessThan(distance, 6, "the voicing stays near the last chord")
    }

    // MARK: Styles

    // Intent: "styles cover every time signature in the starter library": each one gets a style that plays drums on its bar's first step.
    func testEveryTimeSignatureInTheStarterLibraryHasAStyle() throws {
        let times = Set(StarterLibrary.songs.map(\.time))
        XCTAssertTrue(times.isSuperset(of: ["4/4", "6/8", "3/4", "9/8", "6/4"]))
        for time in times {
            let meter = Meter(time: time)
            let choices = BandStyle.choices(for: meter, bpm: 100)
            XCTAssertFalse(choices.isEmpty, time)
            for style in choices {
                let first = style.drums(tick: 0, meter: meter, fill: false)
                XCTAssertTrue(first.contains { $0.voice == .kick }, "\(time) \(style): the kick lands on the bar")
                XCTAssertEqual(style.fitted(to: meter, bpm: 100), style)
            }
        }
        XCTAssertEqual(BandStyle.choices(for: Meter(time: "4/4"), bpm: 70).first, .ballad, "slow 4/4 starts as a ballad")
        XCTAssertEqual(BandStyle.choices(for: Meter(time: "4/4"), bpm: 100).first, .straight)
        XCTAssertEqual(BandStyle.choices(for: Meter(time: "6/4"), bpm: 100), [.waltz])
        XCTAssertEqual(BandStyle.choices(for: Meter(time: "12/8"), bpm: 60), [.compound])
        XCTAssertEqual(BandStyle.straight.fitted(to: Meter(time: "6/8"), bpm: 90), .compound, "a style that does not fit the time signature gives way")
    }

    // Intent: "a fill closes every fourth bar and the bar before a new section".
    func testAFillClosesEveryFourthBarAndTheBarBeforeANewSection() throws {
        let band = try arranger(parts: .drums)
        let barTicks = band.ticksPerBar
        func snares(_ bar: Int) -> Int {
            (0..<barTicks).filter { band.step(tick: bar * barTicks + $0).drums.contains { $0.voice == .snare && $0.gain < 0.6 } }.count
        }
        XCTAssertEqual(snares(3), 1, "the fourth bar (the bar before the chorus) ends in a fill")
        XCTAssertEqual(snares(5), 1, "the bar before the repeated chorus too")
        XCTAssertEqual(snares(1), 0)
    }

    // MARK: The sounds

    // Intent: "plucked bass ... made in code" in tune: the probe measured under 0.05 cent; the app's render stays within a few cents from E1 to A2.
    func testTheBassStringIsInTuneFromE1ToA2() {
        for midi in 28...45 {
            let samples = BandSound.bass(midi: midi, seconds: 0.5, sampleRate: sampleRate)
            let hz = measuredPitch(samples, from: 3_000, count: 8_192)
            let cents = 1200 * log2(hz / BandSound.frequency(midi: midi))
            XCTAssertEqual(cents, 0, accuracy: 3, "MIDI \(midi) measured \(hz) Hz")
        }
    }

    // Intent: "chord pad made in code": a held chord with a slow attack and a release, whose notes sound and whose other pitches do not, on both channels.
    func testThePadHoldsItsChordWithASlowAttackAndARelease() {
        let (left, right) = BandSound.pad(midis: [55, 59, 62], seconds: 2, sampleRate: sampleRate)
        XCTAssertEqual(left.count, right.count)
        XCTAssertEqual(left.count, Int((2 + BandSound.padRelease) * sampleRate))
        XCTAssertEqual(max(left.map(abs).max() ?? 0, right.map(abs).max() ?? 0), BandSound.padLevel, accuracy: 1e-4)
        XCTAssertLessThan(abs(left[100]), 0.01 * BandSound.padLevel, "the pad swells in rather than striking")
        XCTAssertEqual(left.last ?? 1, 0, accuracy: 1e-4)
        func energy(_ samples: [Float], at midi: Int) -> Double {
            let w = 2 * Double.pi * BandSound.frequency(midi: midi) / sampleRate
            var re = 0.0
            var im = 0.0
            for i in 24_000..<72_000 {
                re += Double(samples[i]) * cos(w * Double(i))
                im += Double(samples[i]) * sin(w * Double(i))
            }
            return (re * re + im * im).squareRoot()
        }
        for channel in [left, right] {
            let chord = [55, 59, 62].map { energy(channel, at: $0) }.min() ?? 0
            XCTAssertGreaterThan(chord, 20 * energy(channel, at: 57), "G, B and D sound; A, a step off, does not")
        }
    }

    // MARK: Through the click's clock

    private func rendered(
        _ band: BandArranger, bpm: Double, countInBars: Int = 0, seconds: Double, gain: Float = 1, keepsSamples: Bool = true, changeAfter: Double = 0,
        change: ((OfflineClick, inout ClickSchedule) -> Void)? = nil
    ) throws -> OfflineClick {
        let rig = try OfflineClick(sampleRate: sampleRate, keepsSamples: keepsSamples)
        rig.player.pattern = MetronomePattern(sound: .drums, meter: band.meter)
        rig.player.band = band
        rig.player.gain = gain
        var plan = schedule(band, bpm: bpm, countInBars: countInBars)
        try rig.start(plan)
        if let change {
            try rig.render(seconds: changeAfter)
            change(rig, &plan)
            try rig.render(seconds: seconds - changeAfter)
        } else {
            try rig.render(seconds: seconds)
        }
        return rig
    }

    // Intent: "offline renders check roots and slash bass in the person's key": a bass-only band, rendered through the player, sounds each chord's root
    // from the chord's first beat, in the person's key (the song is written in G and played in A).
    func testRenderedBassSoundsEachRootInThePersonsKeyFromTheChordsFirstBeat() throws {
        let text = "{start_of_verse}\n[G]a [D/F#]b [Em]c [C]d\n{x_beats: 4 4 4 4}\n{end_of_verse}"
        let band = try arranger(text, key: "A", style: .ballad, bpm: 120, parts: .bass)
        let rig = try rendered(band, bpm: 120, seconds: 9)
        let plan = schedule(band, bpm: 120)
        // A, E/G♯, F♯m and D: the root, or the slash note, at its chord's first beat.
        for (chord, midi) in [(0, 33), (1, 32), (2, 30), (3, 38)] {
            let start = Int(plan.sampleTime(ofBeat: chord * 8))
            let hz = measuredPitch(rig.samples, from: start + 1_500, count: 6_000)
            XCTAssertEqual(1200 * log2(hz / BandSound.frequency(midi: midi)), 0, accuracy: 8, "chord \(chord)")
        }
    }

    // Intent: "a tempo change mid-song keeps the band on the beat": after the change every chord starts on the new schedule's beat.
    func testATempoChangeKeepsTheBandOnTheBeat() throws {
        let band = try arranger(
            "{start_of_verse}\n[G]a [C]b [A]c [D]d [G]e [C]f [A]g [D]h\n{x_beats: 4 4 4 4 4 4 4 4}\n{end_of_verse}", style: .ballad, parts: .bass)
        var changedAt = 0
        let rig = try rendered(band, bpm: 120, seconds: 21, changeAfter: 4) { rig, plan in
            plan.bpm = 80 * Double(band.style.ticksPerBeat(band.meter))
            rig.player.change(schedule: plan)
            changedAt = rig.player.nextBeatIndex
        }
        let final = try XCTUnwrap(rig.player.schedule)
        let roots = [31, 36, 33, 38, 31, 36, 33, 38]
        var checked = 0
        for (chord, midi) in roots.enumerated() where chord * 8 > changedAt {
            let start = Int(final.sampleTime(ofBeat: chord * 8))
            guard start + 8_000 < rig.samples.count else { continue }
            let after = measuredPitch(rig.samples, from: start + 600, count: 6_000)
            XCTAssertEqual(1200 * log2(after / BandSound.frequency(midi: midi)), 0, accuracy: 8, "chord \(chord) starts on the new tempo's beat")
            let before = measuredPitch(rig.samples, from: start - 6_600, count: 6_000)
            let previous = roots[chord - 1] + 7
            XCTAssertEqual(1200 * log2(before / BandSound.frequency(midi: previous)), 0, accuracy: 8, "the chord before still sounds just ahead of it")
            checked += 1
        }
        XCTAssertGreaterThanOrEqual(checked, 4)
    }

    // Intent: "a repeated chorus plays its chords": the repeat's chords, rendered, sound at the beats the timeline gives them.
    func testARepeatedChorusSoundsItsChords() throws {
        let band = try arranger(style: .ballad, parts: .bass)
        let rig = try rendered(band, bpm: 160, seconds: 25)
        let plan = schedule(band, bpm: 160)
        // The chorus plays at beats 16 to 24 and again at 24 to 32 and 32 to 40: C then G, a fourth above.
        for (beat, midi) in [(24, 36), (28, 31), (32, 36), (36, 31)] {
            let start = Int(plan.sampleTime(ofBeat: beat * 2))
            let hz = measuredPitch(rig.samples, from: start + 1_500, count: 6_000)
            XCTAssertEqual(1200 * log2(hz / BandSound.frequency(midi: midi)), 0, accuracy: 8, "beat \(beat)")
        }
    }

    // Intent: "nothing but sticks sounds in the count-in": the band's count-in is the drum beat's own sticks, bass and pad starting on song beat 0.
    func testOnlySticksSoundInTheCountIn() throws {
        let band = try arranger()
        let counted = try rendered(band, bpm: 100, countInBars: 1, seconds: 3)
        let sticks = try OfflineClick(sampleRate: sampleRate, keepsSamples: true)
        sticks.player.pattern = MetronomePattern(sound: .drums, meter: band.meter)
        var plan = schedule(band, bpm: 100, countInBars: 1)
        plan.countInBars = 1
        try sticks.start(plan)
        try sticks.render(seconds: 3)
        let start = Int(plan.startSampleTime)
        let end = Int(plan.sampleTime(ofBeat: plan.countInBeats))
        let ratio = BandSound.headroom / MetronomePattern(sound: .drums, meter: band.meter).headroom
        var loudest: Float = 0
        var worst: Float = 0
        for i in start..<end {
            loudest = max(loudest, abs(sticks.samples[i]))
            worst = max(worst, abs(counted.samples[i] - sticks.samples[i] * ratio))
        }
        XCTAssertGreaterThan(loudest, 0.1, "the sticks sound")
        XCTAssertLessThan(worst, 1e-4, "and nothing else does")
        let first = counted.samples[end..<min(end + 4_000, counted.samples.count)].reduce(0) { max($0, abs($1)) }
        XCTAssertGreaterThan(first, 0.1, "the band comes in on song beat 0")
    }

    // Intent: "the loudest moment stays under full scale at 250 bpm", in every style, with all three players at the volume slider's top.
    func testTheLoudestMomentStaysUnderFullScaleAt250Bpm() throws {
        let text =
            "{start_of_verse}\n[A]a [E]b [F#m]c [D]d\n{x_beats: 1 1 1 1}\n{end_of_verse}\n{start_of_chorus: Chorus}\n[Bm7]a [E7]b [A]c [A]d\n{x_beats: 1 1 1 1}\n{end_of_chorus}\n{chorus: Chorus (8x)}"
        for time in ["4/4", "3/4", "6/8", "6/4", "12/8"] {
            let meter = Meter(time: time)
            for style in BandStyle.choices(for: meter, bpm: 250) {
                let band = try arranger(text, time: time, style: style, bpm: 250)
                let rig = try rendered(band, bpm: 250, seconds: 10)
                let peak = rig.samples.reduce(0) { max($0, abs($1)) }
                XCTAssertGreaterThan(peak, 0.3, "\(time) \(style) sounds")
                XCTAssertLessThan(peak, 0.97, "\(time) \(style) stays under full scale")
            }
        }
    }

    // Intent: "plays the song once, rings the last chord and stops": the band's end is the song's last step, nothing sounds after the last chord rings out.
    func testTheBandPlaysTheSongOnceAndStopsAfterTheLastChordRings() throws {
        let band = try arranger("{start_of_verse}\n[G]a [C]b\n{x_beats: 4 4}\n{end_of_verse}", bpm: 150)
        let rig = try rendered(band, bpm: 150, seconds: 8)
        let plan = schedule(band, bpm: 150)
        let end = Int(try XCTUnwrap(rig.player.bandEndSampleTime))
        XCTAssertEqual(Int64(end), plan.sampleTime(ofBeat: 16), "eight beats of two steps")
        let ring = Int(BandLanes.ringSeconds * sampleRate)
        XCTAssertGreaterThan(rig.samples[(end - 4_800)..<end].reduce(0) { max($0, abs($1)) }, 0.05, "the song sounds up to its end")
        XCTAssertLessThan(rig.samples[(end + ring)...].reduce(0) { max($0, abs($1)) }, 1e-4, "and nothing plays once the last chord has rung")
    }

    // Intent: the click's own engine plays the band: a band makes the click run in eighths as a drum beat does, and its end stops the click.
    @MainActor func testTheEnginePlaysABandInDrumEighthsAndHandsTheClickBack() throws {
        let suite = "band-tests-engine"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let offline = AVAudioEngine()
        try offline.enableManualRenderingMode(
            .offline, format: XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)), maximumFrameCount: 4_096)
        let engine = MetronomeEngine(defaults: defaults, engine: offline, managesSession: false)
        let band = try arranger(bpm: 100)
        XCTAssertEqual(engine.sound, .click)
        engine.start(owner: .song, bpm: 100, time: "4/4", countInBars: 1, band: band)
        XCTAssertTrue(engine.isPlaying)
        XCTAssertTrue(engine.bandPlays)
        XCTAssertEqual(engine.playingSound, .drums)
        engine.setBand(nil)
        XCTAssertFalse(engine.bandPlays, "turning the band off carries on with the click")
        XCTAssertEqual(engine.playingSound, .click)
        engine.stop()
        engine.start(owner: .song, bpm: 100, time: "4/4", countInBars: 1)
        XCTAssertFalse(engine.bandPlays, "a click started without a band plays none")
        engine.stop()
    }

    // Review decision: a band switched on once the click has run past the song's end plays the song from its top, without a count-in,
    // and does not stop the click. The song is two bars (4 s at 120 bpm from 0.1 s); the band is switched on at 6 s, in bar 4.
    @MainActor func testABandSwitchedOnPastTheSongsEndPlaysTheSongFromItsTop() throws {
        let suite = "band-tests-past-end"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let offline = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        try offline.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_096))
        func render(seconds: Double) throws {
            var left = AVAudioFrameCount(seconds * sampleRate)
            while left > 0 {
                let frames = min(left, 4_096)
                XCTAssertEqual(try offline.renderOffline(frames, to: block), .success)
                left -= frames
                RunLoop.main.run(until: .now + MetronomeEngine.schedulingInterval * 1.5)
            }
        }
        let engine = MetronomeEngine(defaults: defaults, engine: offline, managesSession: false)
        engine.start(owner: .song, bpm: 120, time: "4/4", countInBars: 0, sound: .click)
        defer { engine.stop() }
        try render(seconds: 6)
        XCTAssertEqual(engine.songBeat(), 11, "the click runs on past the song's eight beats")
        engine.setBand(try arranger("{start_of_verse}\n[G]a [C]b\n{x_beats: 4 4}\n{end_of_verse}", bpm: 120))
        try render(seconds: 1.5)
        XCTAssertTrue(engine.bandPlays, "the click keeps playing with the band")
        XCTAssertEqual(engine.songBeat(), 2, "the band starts the song again from its first beat, with no count-in")
    }

    // Intent (PLS-751): a section loops while the backing band plays: the band goes back to the section's first beat after its last one, and
    // the song's end no longer stops the click. The song is two bars (4 s at 120 bpm from 0.1 s); the second bar loops from about 0.6 s.
    @MainActor func testTheBandPlaysALoopedSectionPastTheSongsEnd() throws {
        let suite = "band-tests-loop"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let offline = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        try offline.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_096))
        var loudest: Float = 0
        func render(seconds: Double) throws {
            var left = AVAudioFrameCount(seconds * sampleRate)
            loudest = 0
            while left > 0 {
                let frames = min(left, 4_096)
                XCTAssertEqual(try offline.renderOffline(frames, to: block), .success)
                for i in 0..<Int(block.frameLength) { loudest = max(loudest, abs(block.floatChannelData![0][i])) }
                left -= frames
                RunLoop.main.run(until: .now + MetronomeEngine.schedulingInterval * 1.5)
            }
        }
        let engine = MetronomeEngine(defaults: defaults, engine: offline, managesSession: false)
        let song = "{start_of_verse}\n[G]a [C]b\n{x_beats: 4 4}\n{end_of_verse}"
        engine.start(owner: .song, bpm: 120, time: "4/4", countInBars: 0, band: try arranger(song, bpm: 120))
        defer { engine.stop() }
        try render(seconds: 0.5)
        engine.loop(4..<8)
        try render(seconds: 8)
        XCTAssertTrue(engine.bandPlays, "the song's end does not stop a loop")
        XCTAssertEqual(engine.loopPasses(for: .song), 3)
        XCTAssertGreaterThan(loudest, 0.05, "the band still sounds long after the song's two bars")
        XCTAssertTrue((4..<8).contains(try XCTUnwrap(engine.songBeat())))
    }

    // Intent: the Band choice is kept with the person's song preferences; a store saved before the band still reads.
    func testTheBandChoiceIsKeptWithSongPreferencesAndOldStoresStillRead() throws {
        var prefs = SongPrefs()
        XCTAssertFalse(prefs.band.on)
        prefs.band = BandPrefs(on: true, style: .ballad, drums: false)
        let decoded = try JSONDecoder().decode(SongPrefs.self, from: JSONEncoder().encode(prefs))
        XCTAssertEqual(decoded.band, prefs.band)
        let old = try JSONDecoder().decode(SongPrefs.self, from: Data(#"{"capo":2,"showNotes":true,"fit":true,"columns":0,"autoScroll":false}"#.utf8))
        XCTAssertEqual(old.band, BandPrefs(), "a store saved before the band reads it off")
        XCTAssertEqual(BandPrefs(on: true).parts(drummer: true), [.bass, .pad], "a drummer's band starts without drums")
        XCTAssertEqual(BandPrefs(on: true).parts(drummer: false), .all)
        XCTAssertEqual(BandPrefs(on: true, drums: true).parts(drummer: true), .all, "a choice the drummer made stands")
    }

    // MARK: Measuring

    /// The pitch in hertz of `samples[from..<from+count]` from its autocorrelation, between 30 and 150 Hz.
    private func measuredPitch(_ samples: [Float], from: Int, count: Int) -> Double {
        let window = Array(samples[from..<(from + count)])
        let low = Int(sampleRate / 150)
        let high = Int(sampleRate / 30)
        func correlation(_ lag: Int) -> Double {
            var sum = 0.0
            var a = 0.0
            var b = 0.0
            for i in 0..<(count - high) {
                let x = Double(window[i])
                let y = Double(window[i + lag])
                sum += x * y
                a += x * x
                b += y * y
            }
            return sum / max((a * b).squareRoot(), 1e-12)
        }
        let scores = (low...high).map(correlation)
        let best = scores.max() ?? 0
        // The shortest lag that scores nearly as well: the period, not a multiple of it.
        var index = scores.firstIndex { $0 >= 0.9 * best } ?? 0
        while index + 1 < scores.count, scores[index + 1] > scores[index] { index += 1 }
        let lag = Double(low + index)
        guard index > 0, index + 1 < scores.count else { return sampleRate / lag }
        let a = scores[index - 1]
        let b = scores[index]
        let c = scores[index + 1]
        let shift = 0.5 * (a - c) / (a - 2 * b + c)
        return sampleRate / (lag + shift)
    }
}
