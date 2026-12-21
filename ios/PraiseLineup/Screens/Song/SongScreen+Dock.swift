import ChordKit
import PracticeAudio
import SwiftUI

extension SongScreen {
    // MARK: Dock and click

    func dock(_ song: Song, _ prefs: SongPrefs) -> some View {
        let part = settings.myPart
        let key = song.chartKey(prefs)
        let lyricsOnly = lyricsOnly(prefs)
        return PLFitRow(whenTooWide: .shrink) {
            DockButton(label: "Key", value: key) { sheet = .key }
            if part == .chords { DockButton(label: "Capo", value: prefs.capo > 0 ? "\(prefs.capo)" : "–") { sheet = .capo } }
            if clicking {
                // The tempo you hear and the beat, with beat 1 in gold. With the bar hidden a tap brings it back; with it shown a tap stops the click.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
                    DockButton(
                        label: "Click", value: "\(metronome.bpm)", active: true, beats: metronome.beatsPerBar, group: metronome.meter.lightGroup,
                        beat: metronome.beatPosition(at: ctx.date)?.beatInBar ?? -1
                    ) {
                        if barShown { toggleClick(song, prefs) } else { showBar() }
                    }
                }
            } else {
                DockButton(label: "Click", icon: "metronome") { toggleClick(song, prefs) }
            }
            if part == .chords {
                DockButton(label: "Lyrics", icon: "mic-vocal", active: lyricsOnly) { store.update(song.id) { $0.lyricsOnly = !lyricsOnly } }
            } else {
                DockButton(label: "Chords", icon: "music-2", active: !lyricsOnly) { store.update(song.id) { $0.lyricsOnly = !lyricsOnly } }
            }
            DockButton(label: "Display", icon: "type") { sheet = .display }
        }
        .padding(5)
        // At the accessibility sizes the labels reach the dock's ends on its low line, where a capsule's curve crosses the first and last
        // letters; there its corners round like the buttons' own fill (DockButton), 14 points inside its 5 points of padding.
        .plGlass(in: typeSize.isAccessibilitySize ? AnyShape(RoundedRectangle(cornerRadius: 19, style: .continuous)) : AnyShape(Capsule()))
        .accessibilityIdentifier("song-dock")
    }

    func metronomeBar(_ song: Song, _ prefs: SongPrefs, bpm: Binding<Int>) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
            let position = metronome.beatPosition(at: ctx.date)
            PLMetronomeBar(
                bpm: bpm, teamBpm: song.bpm, time: song.time, playing: clicking, beat: position?.beatInBar ?? -1,
                countIn: position?.isCountIn == true, autoScroll: follow.pillShows(lightOn(prefs)),
                onToggle: { toggleClick(song, prefs) }, onTap: { if let tapped = metronome.tap() { setPractice(tapped, song: song) } },
                onAutoScroll: { if follow.tapped { follow.send(.resume) } else { store.update(song.id) { $0.light = !lightOn(prefs) } } },
                onSound: { sheet = .sound })
        }
    }

    func drumPanel(_ song: Song, _ prefs: SongPrefs, bpm: Binding<Int>) -> some View {
        let songs = lineupDate.map(store.lineupSongs(for:)) ?? store.songs
        let index = songs.firstIndex { $0.id == song.id } ?? 0
        let next = index + 1 < songs.count ? songs[index + 1] : nil
        let lyricsOnly = lyricsOnly(prefs)
        // On the panel's card: in a bare row above it, the panel open over the Listen strip showed the strip's title and its Stop and Play
        // between and behind these buttons.
        let accessory = HStack(spacing: 6) {
            PLIconButton(icon: "music-2", variant: .secondary, size: 34, label: "Show chords", active: !lyricsOnly) {
                store.update(song.id) { $0.lyricsOnly = !lyricsOnly }
            }
            PLIconButton(icon: "audio-lines", variant: .secondary, size: 34, label: "Sound") { sheet = .sound }  // A drummer has no tempo bar.
            PLIconButton(icon: "type", variant: .secondary, size: 34, label: "Display") { sheet = .display }
        }
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
            let position = metronome.beatPosition(at: ctx.date)
            PLTempoPanel(
                feel: song.feel, bpm: bpm, teamBpm: song.bpm, time: song.time, subdivision: song.subdivision, countIn: song.countInBars,
                playing: clicking, beat: position?.beatInBar ?? -1,
                nextLabel: next.map { "\($0.title) · \($0.bpm) · \($0.time)" },
                onToggle: { toggleClick(song, prefs) }, onTap: { if let tapped = metronome.tap() { setPractice(tapped, song: song) } },
                onPrev: index > 0 ? { currentID = songs[index - 1].id } : nil,
                onNext: next.map { n in { currentID = n.id } },
                onSaveTeam: saveTeam(song, bpm: bpm, from: tempoPlace), accessory: AnyView(accessory))
        }
    }

    /// Save for team, offered only where `tempoTarget` says so: the tempo of the date the chart was opened from, or the Library song's own tempo.
    private func saveTeam(_ song: Song, bpm: Binding<Int>, from place: TempoPlace) -> (() -> Void)? {
        store.tempoTarget(for: song.id, from: place).isOffered ? { store.saveTeamTempo(bpm.wrappedValue, for: song.id, from: place) } : nil
    }

    func drumStrip(_ song: Song, _ prefs: SongPrefs) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
            DrumStrip(
                bpm: metronome.bpm, teamBpm: song.bpm, beats: metronome.beatsPerBar, group: metronome.meter.lightGroup,
                beat: metronome.beatPosition(at: ctx.date)?.beatInBar ?? -1,
                onOpen: showBar, onStop: { toggleClick(song, prefs) })
        }
    }

    /// One tap starts the click at the song's tempo, or this person's practice tempo if they set one.
    func toggleClick(_ song: Song, _ prefs: SongPrefs) {
        if clicking {
            metronome.stop()
            barShown = false
        } else {
            catchUp = ChordCatchUp()
            let band = bandArranger(song, prefs, drummer: settings.myPart == .drums)
            store.countPracticeStart(band == nil ? .songClick : .backingBand)
            metronome.start(owner: clickOwner, bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: song.countInBars, band: band)
            // The bar shows where it is, without moving in, so a drummer's panel stays under the finger that started the click.
            barShown = true
            barTouch += 1
        }
    }

    func showBar() {
        withAnimation(PLMotion.easeOut) { barShown = true }
        barTouch += 1
    }

    /// Hides the bar 3 s after the count-in ends and after the last touch on it. With VoiceOver on it stays, so every control stays in reach.
    func hideBarLater() async {
        guard barShown, !voiceOver else { return }
        do {
            while clicking, metronome.beatPosition()?.isCountIn != false { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: Self.barShowsFor)
            // A bar brought back over a Loop offer stays until the offer goes, or the offer would drop under the finger reaching for it
            // (issue #1038). A drummer's panel opens over the offer rather than under it, so it folds on time.
            while practiceLoop.isOffered, settings.myPart != .drums { try await Task.sleep(for: .milliseconds(100)) }
        } catch { return }
        guard !voiceOver else { return }
        withAnimation(PLMotion.easeOut) { barShown = false }
    }

    /// The bar slides out of the way toward the dock's edge (down, or up while the dock is under the top bar), or fades where the person asked for less motion.
    var barTransition: AnyTransition { reduceMotion ? .opacity : .move(edge: controlsOnTop ? .top : .bottom).combined(with: .opacity) }

    /// A practice tempo is personal: the team tempo stays as the leader saved it (PRD 6.1 C).
    func setPractice(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        store.update(song.id) { $0.practiceBpm = clamped == song.bpm ? nil : clamped }
        if clicking || metronome.isSuspended(for: clickOwner) { metronome.bpm = clamped }
    }
}
