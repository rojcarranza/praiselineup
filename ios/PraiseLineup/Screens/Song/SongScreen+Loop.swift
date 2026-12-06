import SwiftUI

/// Looping a section and the tempo ladder while this page's click or band plays (PLS-751). `PracticeLoop` decides; this page plays what it says.
extension SongScreen {
    /// A tap on a section's tag can loop it: the switch is on and this page's click plays a song with beats. Stage mode has no loop.
    var loopsSections: Bool { store.practiceLoopOn && clicking && timeline != nil && edit == nil }

    /// A tap on a section's tag while the click plays: the light moves there as before and Loop is offered; while a loop plays, the loop moves there.
    func sectionTapped(_ section: Int, _ song: Song, _ prefs: SongPrefs) {
        guard loopsSections else {
            catchUpLight(to: section, song)
            return
        }
        if practiceLoop.isLooping {
            apply(practiceLoop.handle(.tagTapped(section: section)), song)
            return
        }
        if lightFollowsClick(prefs) { catchUpLight(to: section, song) }
        let offerComes = !practiceLoop.isOffered
        practiceLoop.handle(.tagTapped(section: section))
        loopOfferTouch += 1
        // Loop sits on the click's bar, and a bar that hid 3 s later took it down under the finger reaching for it (issue #1038). So the
        // bar (a drummer's panel, which opens over the offer) folds away as the offer comes, and the offer sits over the dock, where the
        // design draws it. With VoiceOver the bar sits under the chart, out of the offer's way, and stays.
        if offerComes, !voiceOver { withAnimation(PLMotion.easeOut) { barShown = false } }
    }

    /// What a tap on a section's tag does: catch the light up while it follows the click, and offer Loop while the click plays.
    func sectionTap(_ song: Song, _ prefs: SongPrefs) -> ((Int) -> Void)? {
        guard edit == nil, lightFollowsClick(prefs) || loopsSections else { return nil }
        return { sectionTapped($0, song, prefs) }
    }

    func sectionTapLabeler(_ prefs: SongPrefs) -> ((String) -> String)? {
        guard edit == nil, loopsSections else { return nil }
        return { sectionTapLabel($0, prefs) }
    }

    func sectionTapLabel(_ name: String, _ prefs: SongPrefs) -> String {
        if practiceLoop.isLooping { return String(localized: "Loop \(name)") }
        if lightFollowsClick(prefs) { return String(localized: "Move the chord light to \(name) and offer to loop it") }
        return String(localized: "Offer to loop \(name)")
    }

    /// The section's name as its tag shows it.
    func loopName(_ section: Int, _ song: Song) -> String {
        let shown = sections(song)
        if let label = shown.first(where: { $0.origin == section })?.label { return label }
        return String(localized: "Part \(section + 1)")
    }

    func apply(_ effects: [PracticeLoop.Effect], _ song: Song) {
        for effect in effects {
            switch effect {
            case .loop(let section):
                guard let beats = timeline?.sectionBeats(section) else { continue }
                catchUp = ChordCatchUp()
                metronome.loop(beats)
            case .tempo(let bpm):
                setPractice(bpm, song: song)
            case .reached(let bpm):
                let clamped = MetronomeEngine.clamp(bpm: bpm)
                store.update(song.id) { $0.ladderReached(clamped, target: song.bpm) }
                if clicking { metronome.bpm = clamped }
            case .endLoop:
                metronome.loop(nil)
                catchUp = ChordCatchUp()
            case .count(let tool):
                store.countPracticeStart(tool)
            }
        }
    }

    func endPracticeLoop(_ song: Song) { apply(practiceLoop.handle(.stop), song) }

    /// The offer, or the panel while a loop plays, over the chart on the dock's side.
    @ViewBuilder func loopControls(_ song: Song, _ prefs: SongPrefs) -> some View {
        switch practiceLoop.state {
        case .off:
            EmptyView()
        case .offered(let section):
            LoopOffer(name: loopName(section, song)) { apply(practiceLoop.handle(.loop), song) }
                .frame(maxWidth: .infinity)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
        case .looping(let section, let passes, let ladder):
            LoopPanel(
                name: loopName(section, song), passes: passes, bpm: metronome.bpm, target: song.bpm, ladder: ladder,
                onClose: { endPracticeLoop(song) },
                onLadder: { on in apply(practiceLoop.handle(.ladder(on: on, target: song.bpm, saved: prefs.practiceBpm)), song) },
                onAgain: { practiceLoop.handle(.again) },
                onSettings: { sheet = .ladder }
            )
            // A page-turner pedal holds the tempo for one more pass, as Again does; only while no sheet takes the keys.
            .background { if sheet == nil, ladder != nil { StageKeyCatcher { _ in practiceLoop.handle(.again) }.frame(width: 1, height: 1) } }
            .transition(barTransition)
        }
    }

    /// An offer nobody took leaves after 5 s. With VoiceOver it stays, so it can be reached.
    func expireLoopOffer() async {
        guard case .offered = practiceLoop.state, !voiceOver else { return }
        do { try await Task.sleep(for: Self.loopOfferShowsFor) } catch { return }
        withAnimation(PLMotion.easeOut) { _ = practiceLoop.handle(.offerExpired) }
    }

    static var loopOfferShowsFor: Duration { .seconds(5) }

    /// Counts each pass the click plays through the loop, from the audio clock, and tells the loop.
    func watchLoopPasses(_ song: Song) async {
        guard practiceLoop.isLooping else { return }
        var seen = 0
        while !Task.isCancelled, practiceLoop.isLooping {
            if let passes = metronome.loopPasses(for: clickOwner), passes > seen {
                for _ in seen..<passes { apply(practiceLoop.handle(.passEnded), song) }
                seen = passes
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    func ladderSheet(_ song: Song) -> some View {
        Group {
            if let ladder = practiceLoop.ladder {
                LadderSheet(
                    ladder: ladder, onStart: { apply(practiceLoop.handle(.setStart($0)), song) }, onStep: { apply(practiceLoop.handle(.setStep($0)), song) },
                    onClose: { sheet = nil })
            }
        }
    }
}
