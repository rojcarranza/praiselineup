import Domain
import SwiftUI

/// The five-button dock under the chart (Key, Capo, Click, Lyrics or Chords, Display).
struct SongDock: View {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    @Binding var sheet: SongSheet?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let chords = click.settings.chords
        let key = song.chartKey(prefs)
        let lyricsOnly = click.context.lyricsOnly(prefs)
        let clicking = click.clicking
        let metronome = click.metronome
        let store = click.store
        PLFitRow(whenTooWide: .shrink) {
            DockButton(label: "Key", value: key) { sheet = .key }
            if chords { DockButton(label: "Capo", value: prefs.capo > 0 ? "\(prefs.capo)" : "–") { sheet = .capo } }
            if clicking {
                // The tempo you hear and the beat, with beat 1 in gold. With the bar hidden a tap brings it back; with it shown a tap stops the click.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
                    DockButton(
                        label: "Click", value: "\(metronome.bpm)", active: true, beats: metronome.beatsPerBar, group: metronome.meter.lightGroup,
                        beat: metronome.beatPosition(at: ctx.date)?.beatInBar ?? -1
                    ) {
                        if click.model.barShown { click.toggleClick(song, prefs) } else { click.showBar() }
                    }
                }
            } else {
                DockButton(label: "Click", icon: "metronome") { click.toggleClick(song, prefs) }
            }
            if chords {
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
}

/// The click's bar over the chart: tempo, tap tempo, the chord light's switch and Sound.
struct SongMetronomeBar: View {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    let bpm: Binding<Int>
    @Binding var sheet: SongSheet?

    var body: some View {
        let metronome = click.metronome
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !click.clicking)) { ctx in
            let position = metronome.beatPosition(at: ctx.date)
            PLMetronomeBar(
                bpm: bpm, teamBpm: song.bpm, isBand: click.store.words(ofSong: song.id).isBand, time: song.time, playing: click.clicking,
                beat: position?.beatInBar ?? -1,
                countIn: position?.isCountIn == true, autoScroll: click.model.follow.pillShows(click.lightOn(prefs)),
                onToggle: { click.toggleClick(song, prefs) }, onTap: { if let tapped = metronome.tap() { click.setPractice(tapped, song: song) } },
                onAutoScroll: {
                    if click.model.follow.tapped { click.model.send(.resume) } else { click.store.update(song.id) { $0.light = !click.lightOn(prefs) } }
                },
                onSound: { sheet = .sound })
        }
    }
}

/// A drummer's full tempo panel.
struct SongDrumPanel: View {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    let bpm: Binding<Int>
    @Binding var currentID: String
    @Binding var sheet: SongSheet?

    var body: some View {
        let store = click.store
        let metronome = click.metronome
        let songs = click.context.lineupDate.map(store.lineupSongs(for:)) ?? store.songs
        let index = songs.firstIndex { $0.id == song.id } ?? 0
        let next = index + 1 < songs.count ? songs[index + 1] : nil
        let lyricsOnly = click.context.lyricsOnly(prefs)
        // On the panel's card: in a bare row above it, the panel open over the Listen strip showed the strip's title and its Stop and Play
        // between and behind these buttons.
        let accessory = HStack(spacing: 6) {
            PLIconButton(icon: "music-2", variant: .secondary, size: 34, label: "Show chords", active: !lyricsOnly) {
                store.update(song.id) { $0.lyricsOnly = !lyricsOnly }
            }
            PLIconButton(icon: "audio-lines", variant: .secondary, size: 34, label: "Sound") { sheet = .sound }  // A drummer has no tempo bar.
            PLIconButton(icon: "type", variant: .secondary, size: 34, label: "Display") { sheet = .display }
        }
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !click.clicking)) { ctx in
            let position = metronome.beatPosition(at: ctx.date)
            PLTempoPanel(
                feel: song.feel, bpm: bpm, teamBpm: song.bpm, isBand: store.words(ofSong: song.id).isBand, time: song.time, subdivision: song.subdivision,
                countIn: song.countInBars,
                playing: click.clicking, beat: position?.beatInBar ?? -1,
                nextLabel: next.map { "\($0.title) · \($0.bpm) · \($0.time)" },
                onToggle: { click.toggleClick(song, prefs) }, onTap: { if let tapped = metronome.tap() { click.setPractice(tapped, song: song) } },
                onPrev: index > 0 ? { currentID = songs[index - 1].id } : nil,
                onNext: next.map { n in { currentID = n.id } },
                onSaveTeam: saveTeam(bpm: bpm), accessory: AnyView(accessory))
        }
    }

    /// Save for team, offered only where `tempoTarget` says so: the tempo of the date the chart was opened from, or the Library song's own tempo.
    private func saveTeam(bpm: Binding<Int>) -> (() -> Void)? {
        let place = click.context.tempoPlace
        let store = click.store
        return store.tempoTarget(for: song.id, from: place).isOffered ? { store.saveTeamTempo(bpm.wrappedValue, for: song.id, from: place) } : nil
    }
}

/// The drummer's folded strip: the tempo and beat, and a way to open the panel or stop the click.
struct SongDrumStrip: View {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick

    var body: some View {
        let metronome = click.metronome
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !click.clicking)) { ctx in
            DrumStrip(
                bpm: metronome.bpm, teamBpm: song.bpm, beats: metronome.beatsPerBar, group: metronome.meter.lightGroup,
                beat: metronome.beatPosition(at: ctx.date)?.beatInBar ?? -1,
                onOpen: click.showBar, onStop: { click.toggleClick(song, prefs) })
        }
    }
}
