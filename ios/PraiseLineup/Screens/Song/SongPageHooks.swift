import ChordKit
import Domain
import PracticeAudio
import SwiftUI

/// What the song page does as things change around the chart, with nothing on screen of its own: it times the song, lights the chord the
/// click is on, reads the recording's parts, keeps the follow, the band and the practice loop in step, tells the recording session which
/// song shows, and applies a launch state for tests and pictures. Owns the parts already read.
struct SongPageHooks: ViewModifier {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    let currentID: String
    var focus: Binding<Bool>?
    /// Told the song the chart shows each time it changes, so the iPad's Sunday columns follow a drummer's Prev and Next.
    var onShown: ((String) -> Void)?
    @Binding var sheet: SongSheet?

    @Environment(\.songLaunch) private var launch
    @Environment(RecordingSession.self) private var recording
    @Environment(RecentlyOpened.self) private var recentlyOpened
    @Environment(ChordTimer.self) private var timer
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var appleMusic
    /// The parts of the recordings already read, so a bar that comes back after a lost link does not ask LRCLIB again.
    @State private var partsKept: [PartsKey: [SongPart]] = [:]
    @State private var appliedLaunchState = false

    private var model: SongPageModel { click.model }
    private var store: Store { click.store }
    private var context: SongContext { click.context }

    func body(content: Content) -> some View {
        let drums = click.settings.drums
        // The team's song as saved: a change to it finds this person's marks their chords again (PLS-112).
        let master = store.song(song.id) ?? song
        content
            // A recording belongs to the song on screen: Prev, Next or leaving the page stops it. The session decides.
            .onChange(of: currentID) { _, id in
                recording.handle(.shown(songID: store.currentSongID(id)))
                recentlyOpened.opened(store.currentSongID(id))
                click.restartClickIfPlaying(song, prefs)
                // Another song ends a practice loop (PLS-751).
                click.endPracticeLoop(song)
            }
            .onChange(of: currentID, initial: true) { _, id in onShown?(id) }
            // The team changed the chart: each mark finds its chord again, or goes with one line of notice.
            .onChange(of: master.chordPro, initial: true) { _, _ in store.reconcileMarks(song.id, name: context.display(song, prefs).name(for:)) }
            .onAppear {
                recording.handle(.shown(songID: store.currentSongID(currentID)))
                applyLaunchState()
                store.noteSongOpened(inLineup: context.fromNextDate)
                recentlyOpened.opened(store.currentSongID(currentID))
            }
            .onDisappear {
                model.drawing = false
                store.endInkSteps()
                click.metronome.stop(for: click.clickOwner)
                store.clearMarkNotice(song.id)
                model.handle(.stop)
            }
            // Each phone times the song by itself from its recording: asked when the song shows, and again when its chart or recording pick changes.
            .task(id: context.timingWanted(song)) { await wantTiming() }
            .onChange(of: context.timelineInput(song), initial: true) { _, _ in
                let chart = context.timedChart(song)
                model.timeline = ChordTimeline(sections: chart.sections.anchoredToChart.playing(in: chart.order), beatsPerBar: song.beatsPerBar)
                model.lit = nil
                model.catchUp = ChordCatchUp()
                model.send(.song(hasTimeline: model.timeline != nil, drums: drums))
            }
            .onChange(of: drums) { _, new in model.send(.song(hasTimeline: model.timeline != nil, drums: new)) }
            .onChange(of: click.bandSource(song, prefs)) { _, _ in click.bandFollowsChart(song, prefs, drummer: click.settings.drums) }
            .onChange(of: click.lightOn(prefs), initial: true) { _, on in model.send(.pill(on)) }
            .onChange(of: click.clicking, initial: true) { _, on in model.send(.click(on)) }
            // The click stopping ends a loop.
            .onChange(of: click.clicking) { _, on in
                if !on { model.handle(.stop) }
            }
            .onChange(of: model.drawing) { _, on in model.send(.drawing(on)) }
            .task(id: model.practiceLoop.isLooping ? model.practiceLoop.section : nil) { await click.watchLoopPasses(song) }
            // While the click plays the chord sounding is lit and the chart follows it, from the audio clock, not a timer of the screen's own.
            .task(id: click.clicking ? model.timeline : nil) { await click.followClick() }
            // The recording's parts, for the bar's buttons: read while a recording plays.
            .task(id: partsWanted()) { await loadParts() }
            // Two minutes of the click or the band on this song in a day count as practice (Today's practice).
            .logsPractice(songID: store.currentSongID(currentID), playing: click.clicking)
    }

    // MARK: Timing by itself (PLS-767 part 3)

    /// Asks the timer to time the song from the recording this device picked in Listen, else its lineup link, else the tempo service's search, ahead of any
    /// song only coming. With no recording found, nothing is asked.
    private func wantTiming() async {
        guard context.timingWanted(song) != nil, let master = store.song(song.id),
            let pick = await TimingPick.resolved(for: master, in: store, apple: appleMusic)
        else { return }
        guard !Task.isCancelled else { return }
        timer.want(master, pick: pick, priority: .shown)
    }

    // MARK: Song parts (PLS-786 piece 2)

    /// What the player that plays reads now, whichever phase the bar is in (a lost link keeps the bar and its state).
    private var playerState: SpotifyPlayerState? {
        switch recording.service {
        case .spotify?: playback.state
        case .appleMusic?: appleMusic.state
        case nil: nil
        }
    }

    /// What the part buttons are made for: the recording's own version playing for this song (the sing-along version's seconds do not line up
    /// with the recording's lyrics) from Apple Music, and a chart as it stands. Nil when nothing is wanted. A Spotify recording
    /// gets none (the captain's song_parts answer, PLS-1065): Spotify's Developer Policy (III.5) bars lyrics with its recordings, and asking
    /// LRCLIB would send Spotify's track data to another service.
    struct PartsKey: Hashable {
        var songID: String
        var uri: String
        var chart: String
    }

    private func partsWanted() -> PartsKey? {
        guard recording.plays(.appleMusic),
            recording.version(for: song.id) == .recording, recording.showsBar(for: song.id), let state = playerState
        else { return nil }
        return PartsKey(songID: song.id, uri: state.uri, chart: ChordTimer.chartHash(of: song))
    }

    /// The parts of the recording that plays, from its timed lyrics; none when the lyrics are not found or match no section of the chart, so the
    /// bar keeps only its position bar. A recording already read is not asked for again when its bar returns after a lost link.
    private func loadParts() async {
        guard let wanted = partsWanted(), let state = playerState else {
            model.parts = []
            return
        }
        if let kept = partsKept[wanted] {
            model.parts = kept
            return
        }
        model.parts = []
        let found = LRCLib.Recording(title: state.title, artist: state.artist, duration: state.duration)
        guard let lyrics = try? await SongPartsSource.lyrics(for: found), !Task.isCancelled, partsWanted() == wanted else { return }
        let made = SongParts.parts(sections: song.chart.sections, beatsPerBar: song.beatsPerBar, lyrics: lyrics, order: song.chart.order)
        partsKept[wanted] = made
        model.parts = made
    }

    // MARK: Launch state (screenshots and tests)

    private func applyLaunchState() {
        guard !appliedLaunchState, launch.songID == song.id else { return }
        appliedLaunchState = true
        let state = launch
        if state.playing { click.toggleClick(song, prefs) }
        // `loop=<section>` loops that section (its place in the chart, from 0) once the click plays, and `ladder=1` turns the tempo ladder on.
        if let section = state.loopSection {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                model.handle(.tagTapped(section: section))
                click.apply(model.handle(.loop), song)
                if state.ladder {
                    click.apply(model.handle(.ladder(on: true, target: song.bpm, saved: prefs.practiceBpm)), song)
                }
            }
        }
        if state.focus { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focus?.wrappedValue = true } }
        // `edit=me` or `edit=all` opens Edit chart in that scope, for tests and pictures.
        if let scope = state.edit { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { click.startEditing(song, scope: scope == "all" ? .all : .me) } }
        if let s = state.sheet {
            let parts = s.split(separator: ":", maxSplits: 1).map(String.init)
            let item: SongSheet? =
                switch parts[0] {
                case "key": .key
                case "capo": .capo
                case "display": .display
                case "sound": .sound
                case "order": .order
                case "chord": parts.count > 1 ? .chord(parts[1]) : nil
                default: nil
                }
            if let item { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sheet = item } }
        }
    }
}
