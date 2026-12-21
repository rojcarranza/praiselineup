import ChordKit
import SwiftUI
import UIKit

/// The few of the person's display settings the song page reads, taken when the page is drawn; the one write, the side Edit chart opens on, goes back through `rememberEditScope`.
struct SongSettings {
    /// The person plays the drums, so the page gives a tempo panel instead of the dock; a person's part otherwise starts as chords or lyrics only.
    var drums: Bool
    var chords: Bool
    var smallestTextSize: Int
    var showSongOrder: Bool
    var lastEditScope: ChartEditSession.Scope
    var rememberEditScope: (ChartEditSession.Scope) -> Void
}

/// How the song page reads the song and where it was opened from: the setlist, the chart as this person sees it (their marks, the draft
/// while editing) and the timing the phone worked out. Built again on each draw of `SongScreen` from what it reads, never kept.
@MainActor
struct SongContext {
    let store: ChurchStore
    let settings: SongSettings
    let timer: ChordTimer
    let setlist: SongScreen.Setlist?
    let edit: ChartEditSession?
    let drawing: Bool
    /// False while a sheet is up: Listen closing makes the timing ask again (`timingWanted`).
    let listenClosed: Bool

    // MARK: Where the chart was opened from

    /// The date whose lineup the chart plays, by the id it goes by now; nil from the Library.
    var lineupDate: String? {
        switch setlist {
        case nil: nil
        case .thisSunday: store.thisSunday.id
        case .date(let id): store.state.currentServiceID(id)
        }
    }

    /// Opened from This Sunday's setlist, on This Sunday or on its date's own page.
    var fromThisSunday: Bool { lineupDate != nil && lineupDate == store.thisSunday.id }

    /// Where Save for team writes from this chart.
    var tempoPlace: TempoPlace {
        switch setlist {
        case nil: .library
        case .thisSunday: .thisSunday
        case .date(let id): .date(id)
        }
    }

    /// The date the leader's key for the team sets: one still to come, as a passed date's page sets nothing.
    var teamKeyDate: String? { lineupDate.flatMap { store.service($0) == nil ? nil : $0 } }

    // MARK: The chart as this person reads it

    func showsReady(_ song: Song) -> Bool { fromThisSunday && edit == nil && store.isOnThisSunday(song.id) }

    /// The person's progress mark shows at the end of the chart, never while editing.
    var showsProgress: Bool { edit == nil }

    /// The height `SongProgressRow` takes under the chart, kept free when the chart is fitted, as `readyBlock` is for Mark ready. Worked out
    /// from the row's parts at the person's text size, since the fit runs before the row is drawn. The Can play offer takes the marks' row.
    func progressBlock(_ song: Song, _ prefs: SongPrefs, typeSize: DynamicTypeSize) -> CGFloat {
        guard showsProgress else { return 0 }
        let scale = UIFontMetrics(forTextStyle: .body).scaledValue(for: 1, compatibleWith: UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory))
        var height = 16 + 11 * 1.4 * scale + 10 + max(44, 15 * 1.3 * scale + 12)
        if let practice = prefs.practiceBpm, practice < song.bpm { height += 10 + 15 * 1.4 * scale }
        return height
    }

    /// Editing, the chords are what is edited, so they show whatever the person reads otherwise.
    func lyricsOnly(_ prefs: SongPrefs) -> Bool { edit == nil && (prefs.lyricsOnly ?? (!settings.chords)) }

    /// Spells the chords for the key this person plays in. Editing, the chart drawn is the team's song in its own key, whatever Sunday's lineup
    /// transposes it to, and the display still moves it to the person's key. The chart passes `nashville` to draw Nashville numbers when they are on.
    func display(_ song: Song, _ prefs: SongPrefs, nashville: Bool = false) -> ChordDisplay {
        ChordDisplay(writtenKey: edit?.song.key ?? song.key, key: song.chartKey(prefs), capo: prefs.capo, nashville: nashville)
    }

    /// Editing shows chord names, as marks and menus work on them; reading shows numbers when this song's Nashville numbers are on.
    func numbers(_ prefs: SongPrefs) -> Bool { edit == nil && prefs.nashville }

    /// The Show notes switch hides drawings with the typed notes; Draw brings them up to draw on.
    func inkShown(_ prefs: SongPrefs) -> Bool { prefs.showNotes || drawing }

    /// The chart as this person sees it: the song with their marks on it (PLS-112), and a later section that repeats an earlier one in full
    /// drawn once and then reading "Chorus again", as in stage mode. Editing, the draft of the team's song with the draft marks, a hidden
    /// chord standing as a ghost, and every repeat written out so each chord is in reach.
    func sections(_ song: Song) -> [ChartSectionModel] {
        if let edit {
            return AddedChords.apply(edit.added, to: ChordMarks.apply(edit.marks, to: edit.sections, editing: true)).anchoredToChart(collapsing: false)
        }
        // The typed notes go on after repeats are folded, so a note on one verse does not unfold the repeats of it.
        return store.withLineNotes(
            AddedChords.apply(store.shownAddedChords(for: song), to: ChordMarks.apply(store.shownMarks(for: song), to: song.chart.sections, editing: false))
                .anchoredToChart, for: song)
    }

    /// A leader changes everyone's chart, and anyone their own song's; the starter songs stay as charted, marks aside.
    func canEditTeam(_ song: Song) -> Bool { song.own == true ? !song.starter && !store.isParkedSong(song.id) : store.mayChangeGroupSong(song) }

    // MARK: Timing by itself (PLS-767 part 3)

    /// What this phone is asked to time for the song on screen: the library's chart (a lineup's key or tempo does not time a song twice).
    /// `listenClosed` makes it ask again after Listen, where the recording is picked.
    struct TimingWanted: Equatable {
        var songID: String
        var chordPro: String
        var bpm: Int
        var time: String
        var listenClosed: Bool
    }

    func timingWanted(_ song: Song) -> TimingWanted? {
        guard let master = store.song(song.id) else { return nil }
        return TimingWanted(songID: master.id, chordPro: master.chordPro, bpm: master.bpm, time: master.time, listenClosed: listenClosed)
    }

    /// What the phone worked out for the song's chart, for the chart as the library holds it now; nil while it is being worked out.
    func timingOutcome(_ song: Song) -> ChordTimer.Outcome? {
        guard timingWanted(song) != nil, let master = store.song(song.id) else { return nil }
        return timer.outcome(for: master)
    }

    /// The song's chart with the beats the phone worked out written in (never saved), which its timeline reads.
    func timedChart(_ song: Song) -> ChordProSong {
        guard timingWanted(song) != nil, let master = store.song(song.id) else { return song.chart }
        return timer.timedChart(song.chordPro, for: master)
    }

    struct TimelineInput: Equatable {
        var chordPro: String
        var beatsPerBar: Int
        var outcome: ChordTimer.Outcome?
    }

    func timelineInput(_ song: Song) -> TimelineInput { TimelineInput(chordPro: song.chordPro, beatsPerBar: song.beatsPerBar, outcome: timingOutcome(song)) }
}
