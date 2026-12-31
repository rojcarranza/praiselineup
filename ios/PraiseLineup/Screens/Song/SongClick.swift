import ChordKit
import Domain
import PracticeAudio
import SwiftUI

/// What the song page does with the click, the backing band (PLS-489) and the practice loop (PLS-751): the moves its children ask for. It
/// holds no state of its own: the page's shared state is `model`, and the click itself is `MetronomeEngine.shared`.
@MainActor
struct SongClick {
    let store: Store
    let settings: SongSettings
    let model: SongPageModel
    let context: SongContext
    let voiceOver: Bool
    let metronome = MetronomeEngine.shared

    /// The click this page started and follows: a click from Tools or stage mode is not its own.
    var clickOwner: ClickOwner { .song }
    var clicking: Bool { metronome.isPlaying(for: clickOwner) }

    static let barShowsFor: Duration = .seconds(3)
    static let loopOfferShowsFor: Duration = .seconds(5)

    // MARK: Click

    /// One tap starts the click at the song's tempo, or this person's practice tempo if they set one.
    func toggleClick(_ song: Song, _ prefs: SongPrefs) {
        if clicking {
            metronome.stop()
            model.barShown = false
        } else {
            model.catchUp = ChordCatchUp()
            let band = bandArranger(song, prefs, drummer: settings.drums)
            store.countPracticeStart(band == nil ? .songClick : .backingBand)
            metronome.start(owner: clickOwner, bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: song.countInBars, band: band)
            // The bar shows where it is, without moving in, so a drummer's panel stays under the finger that started the click.
            model.barShown = true
            model.touchBar()
        }
    }

    func showBar() {
        withAnimation(PLMotion.easeOut) { model.barShown = true }
        model.touchBar()
    }

    /// Next or Previous while this page's click plays: the click follows the new song's tempo and time with no count-in, as stage mode does,
    /// so the panel, the strip and the chord lights all read the song on screen.
    func restartClickIfPlaying(_ song: Song, _ prefs: SongPrefs) {
        guard clicking else { return }
        model.catchUp = ChordCatchUp()
        metronome.stop()
        metronome.start(
            owner: clickOwner, bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: 0,
            band: bandArranger(song, prefs, drummer: settings.drums))
    }

    /// A practice tempo is personal: the team tempo stays as the leader saved it (PRD 6.1 C).
    func setPractice(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        store.update(song.id) { $0.practiceBpm = clamped == song.bpm ? nil : clamped }
        if clicking || metronome.isSuspended(for: clickOwner) { metronome.bpm = clamped }
    }

    /// Hides the bar 3 s after the count-in ends and after the last touch on it. With VoiceOver on it stays, so every control stays in reach.
    func hideBarLater() async {
        guard model.barShown, !voiceOver else { return }
        do {
            while clicking, metronome.beatPosition()?.isCountIn != false { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: Self.barShowsFor)
            // A bar brought back over a Loop offer stays until the offer goes, or the offer would drop under the finger reaching for it
            // (issue #1038). A drummer's panel opens over the offer rather than under it, so it folds on time.
            while model.practiceLoop.isOffered, !settings.drums { try await Task.sleep(for: .milliseconds(100)) }
        } catch { return }
        guard !voiceOver else { return }
        withAnimation(PLMotion.easeOut) { model.barShown = false }
    }

    // MARK: Chord lights

    /// Whether the chord light and the follow are on for this song (`SongPrefs.lightOn`).
    func lightOn(_ prefs: SongPrefs) -> Bool { prefs.lightOn(timed: model.timeline?.isTimed == true) }

    /// Whether a tap on a section's name catches the light up to it: the click plays and its light is on.
    func lightFollowsClick(_ prefs: SongPrefs) -> Bool { lightOn(prefs) && clicking && model.timeline != nil }

    /// Lights the chord the click is on, about 30 times a second, and clears it when the click stops or counts in. A change of chord is all the chart hears.
    func followClick() async {
        guard let timeline = model.timeline, clicking else {
            model.lit = nil
            return
        }
        var last: ChordTimeline.Entry?
        while !Task.isCancelled, clicking {
            let clickBeat = metronome.songBeat(for: clickOwner)
            if let clickBeat { model.catchUp.observe(clickBeat: clickBeat) }
            let entry = clickBeat.flatMap { timeline.entry(atBeat: model.catchUp.beat(atClickBeat: $0)) }
            if entry != last {
                last = entry
                model.lit = entry?.anchor
            }
            try? await Task.sleep(for: .milliseconds(30))
        }
        model.lit = nil
    }

    /// A tap on a section's name while the click plays: the light goes to that section at the next bar and counts on from there.
    func catchUpLight(to section: Int, _ song: Song) {
        guard let timeline = model.timeline, let beat = metronome.songBeat(for: clickOwner) else { return }
        model.catchUp.tap(section: section, atClickBeat: beat, in: timeline, beatsPerBar: song.beatsPerBar)
        // The chart's own tap gesture holds the follow for the same touch; a catch-up is the person asking the chart to come along, so it resumes after that.
        Task { model.send(.resume) }
    }

    // MARK: Backing band (PLS-489)

    /// The band for this song as this person plays it, or nil when it is off or the song has no chords in time. It plays in the person's key, whatever the capo.
    func bandArranger(_ song: Song, _ prefs: SongPrefs, drummer: Bool) -> BandArranger? {
        let band = prefs.band
        guard band.on, let timeline = model.timeline else { return nil }
        return BandArranger(
            played: timeline.played, display: ChordDisplay(writtenKey: song.key, key: song.chartKey(prefs)), meter: Meter(time: song.time),
            style: bandStyle(song, prefs), bpm: prefs.practiceBpm ?? song.bpm, parts: band.parts(drummer: drummer))
    }

    /// The style the band plays: the person's choice when it fits the meter and tempo, else the first that does.
    func bandStyle(_ song: Song, _ prefs: SongPrefs) -> BandStyle {
        let meter = Meter(time: song.time)
        let bpm = prefs.practiceBpm ?? song.bpm
        return prefs.band.style?.fitted(to: meter, bpm: bpm) ?? BandStyle.choices(for: meter, bpm: bpm)[0]
    }

    /// What the band plays from besides its own choices: the key the person hears, the chart's chords and the style the tempo gives.
    struct BandSource: Equatable {
        var writtenKey: String
        var key: String
        var timeline: ChordTimeline?
        var style: BandStyle
    }

    func bandSource(_ song: Song, _ prefs: SongPrefs) -> BandSource {
        BandSource(writtenKey: song.key, key: song.chartKey(prefs), timeline: model.timeline, style: bandStyle(song, prefs))
    }

    /// A band that plays on through a change of key, chords or style plays the new ones from the top of the next bar.
    func bandFollowsChart(_ song: Song, _ prefs: SongPrefs, drummer: Bool) {
        guard clicking || metronome.isSuspended(for: clickOwner), metronome.band != nil else { return }
        metronome.setBand(bandArranger(song, prefs, drummer: drummer))
    }

    // MARK: Practice loop (PLS-751)

    /// A tap on a section's tag can loop it: this page's click plays a song with beats. Stage mode has no loop.
    var loopsSections: Bool { clicking && model.timeline != nil && model.edit == nil }

    /// A tap on a section's tag while the click plays: the light moves there as before and Loop is offered; while a loop plays, the loop moves there.
    func sectionTapped(_ section: Int, _ song: Song, _ prefs: SongPrefs) {
        guard loopsSections else {
            catchUpLight(to: section, song)
            return
        }
        if model.practiceLoop.isLooping {
            apply(model.handle(.tagTapped(section: section)), song)
            return
        }
        if lightFollowsClick(prefs) { catchUpLight(to: section, song) }
        let offerComes = !model.practiceLoop.isOffered
        model.handle(.tagTapped(section: section))
        model.loopOfferTouch += 1
        // Loop sits on the click's bar, and a bar that hid 3 s later took it down under the finger reaching for it (issue #1038). So the
        // bar (a drummer's panel, which opens over the offer) folds away as the offer comes, and the offer sits over the dock, where the
        // design draws it. With VoiceOver the bar sits under the chart, out of the offer's way, and stays.
        if offerComes, !voiceOver { withAnimation(PLMotion.easeOut) { model.barShown = false } }
    }

    /// What a tap on a section's name does: catch the light up while it follows the click, and offer Loop while the click plays.
    func sectionTap(_ song: Song, _ prefs: SongPrefs) -> ((Int) -> Void)? {
        guard model.edit == nil, lightFollowsClick(prefs) || loopsSections else { return nil }
        return { sectionTapped($0, song, prefs) }
    }

    func sectionTapLabeler(_ prefs: SongPrefs) -> ((String) -> String)? {
        guard model.edit == nil, loopsSections else { return nil }
        return { sectionTapLabel($0, prefs) }
    }

    func sectionTapLabel(_ name: String, _ prefs: SongPrefs) -> String {
        if model.practiceLoop.isLooping { return String(localized: "Loop \(name)") }
        if lightFollowsClick(prefs) { return String(localized: "Move the chord light to \(name) and offer to loop it") }
        return String(localized: "Offer to loop \(name)")
    }

    /// The section's name as its tag shows it.
    func loopName(_ section: Int, _ song: Song) -> String {
        let shown = context.sections(song)
        if let label = shown.first(where: { $0.origin == section })?.label { return label }
        return String(localized: "Part \(section + 1)")
    }

    func apply(_ effects: [PracticeLoop.Effect], _ song: Song) {
        for effect in effects {
            switch effect {
            case .loop(let section):
                guard let beats = model.timeline?.sectionBeats(section) else { continue }
                model.catchUp = ChordCatchUp()
                metronome.loop(beats)
            case .tempo(let bpm):
                setPractice(bpm, song: song)
            case .reached(let bpm):
                let clamped = MetronomeEngine.clamp(bpm: bpm)
                store.update(song.id) { $0.ladderReached(clamped, target: song.bpm) }
                if clicking { metronome.bpm = clamped }
            case .endLoop:
                metronome.loop(nil)
                model.catchUp = ChordCatchUp()
            case .count(let tool):
                store.countPracticeStart(tool)
            }
        }
    }

    func endPracticeLoop(_ song: Song) { apply(model.handle(.stop), song) }

    /// An offer nobody took leaves after 5 s. With VoiceOver it stays, so it can be reached.
    func expireLoopOffer() async {
        guard case .offered = model.practiceLoop.state, !voiceOver else { return }
        do { try await Task.sleep(for: Self.loopOfferShowsFor) } catch { return }
        withAnimation(PLMotion.easeOut) { _ = model.handle(.offerExpired) }
    }

    /// Counts each pass the click plays through the loop, from the audio clock, and tells the loop.
    func watchLoopPasses(_ song: Song) async {
        guard model.practiceLoop.isLooping else { return }
        var seen = 0
        while !Task.isCancelled, model.practiceLoop.isLooping {
            if let passes = metronome.loopPasses(for: clickOwner), passes > seen {
                for _ in seen..<passes { apply(model.handle(.passEnded), song) }
                seen = passes
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    // MARK: Edit chart

    func startEditing(_ song: Song, scope: ChartEditSession.Scope? = nil) {
        guard let master = store.song(song.id) else { return }
        model.drawing = false
        if clicking || metronome.isSuspended(for: clickOwner) {
            metronome.stop()
            model.barShown = false
        }
        // Edit chart opens on the side this person used last on this device; a person who cannot change the team's chart is on their own.
        model.beginEdit(
            ChartEditSession(
                song: master, marks: store.marks(master.id), added: store.addedChords(master.id),
                scope: scope ?? settings.lastEditScope, mayChangeTeam: context.canEditTeam(master),
                base: store.songVersion(master.id)),
            in: store.account?.church?.id, key: store.draftKey(.chart(song: master.id), onSong: master.id))
    }
}
