import ChordKit
import PracticeAudio
import SwiftUI
import UIKit

enum SongSheet: Identifiable, Hashable {
    case key, capo, display, sound
    case chord(String)
    /// Listen opens on which pick (the strip's switch asks for the sing-along choice when the song has none yet), and whether it opens on the
    /// results with the saved pick kept aside (the strip's Change recording).
    case listen(RecordingMode, changing: Bool)
    /// Song order (PLS-750): the order the song is played in, which a leader changes for the team.
    case order
    /// The tempo ladder's start and step (PLS-751).
    case ladder
    /// Edit chart (PLS-112): a chord's menu, a word's menu, the chord picker, the word editor and the saved versions.
    case chordMenu(ChartChordTarget)
    case pickChord(ChartChordPick)
    case editWord(ChartWordTarget)
    case versions
    /// A typed note on a line or a section's heading: its section and line (`LineNote.heading`).
    case note(section: Int, line: Int)
    var id: String {
        switch self {
        case .key: "key"
        case .capo: "capo"
        case .display: "display"
        case .listen: "listen"
        case .sound: "sound"
        case .order: "order"
        case .chord(let c): "chord-\(c)"
        case .ladder: "ladder"
        case .chordMenu(let t): "chord-menu-\(t.anchor.id)"
        case .pickChord(let p): "pick-\(p.id)"
        case .editWord(let w): "edit-word-\(w.anchor.id)-\(w.offset)"
        case .versions: "versions"
        case .note(let section, let line): "note-\(section)-\(line)"
        }
    }
    /// The sheets with a text field leave room for the keyboard.
    var takesTyping: Bool { if case .pickChord = self { true } else if case .editWord = self { true } else if case .note = self { true } else { false } }
}

/// The song chart (PRD 7.3): title, badges, the fitted chart, Mark ready (opened from This Sunday only), and the five-button dock with its sheets.
/// Drummers get the tempo panel instead of the dock; vocals start with lyrics only.
/// This view keeps the state its children share and builds them: the chart (`SongChartPane`), the controls around it (`SongControlsLayer`),
/// the top bar (`SongToolbar`), Edit chart's way out (`SongEditHost`), the sheets (`SongPageSheets`) and what happens as things change
/// (`SongPageHooks`). Each owns the rest of its own state.
struct SongScreen: View {
    /// The setlist a chart is opened from, which decides whose version of the song it shows.
    enum Setlist: Hashable, Codable {
        /// The saved name stays `thisSunday`: a route written by an earlier build still reads.
        enum CodingKeys: String, CodingKey {
            case nextDate = "thisSunday"
            case date
        }
        /// This Sunday's, whichever date that is now.
        case nextDate
        /// A date's, opened from its page: This Sunday's own page, or a later or earlier date's.
        case date(String)
    }

    enum EditLeave { case done, text }

    var focus: Binding<Bool>?
    /// Opened from a date's setlist: the chart as that date's lineup plays it (its key, tempo, time and note), Prev and Next go through that
    /// setlist, and the drummer's Save for team and a leader's key for the team set that date's, while the date is still to come. From This
    /// Sunday, Mark ready shows under the chart and a leader can share a drawing or note on its lineup song. nil is the Library: a song is not
    /// being practised for a date there, so it has none of these.
    var setlist: Setlist?
    /// Told the song the chart shows each time it changes, so the iPad's Sunday columns follow a drummer's Prev and Next.
    var onShown: ((String) -> Void)?

    @Environment(Store.self) private var store
    @Environment(DisplaySettings.self) private var settings
    @Environment(ChordTimer.self) private var timer
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var model = SongPageModel()
    @State private var currentID: String
    @State private var sheet: SongSheet?

    init(songID: String, focus: Binding<Bool>? = nil, setlist: Setlist? = nil, onShown: ((String) -> Void)? = nil) {
        self.focus = focus
        self.setlist = setlist
        self.onShown = onShown
        _currentID = State(initialValue: songID)
    }

    /// Read by the id the song goes by now: the chart can open just before the song's first save is answered, and the answer renames it.
    /// A song that left the date's setlist while its chart is open shows as the library has it.
    private var current: Song? {
        let id = store.currentSongID(currentID)
        return context.lineupDate.flatMap { store.lineupSong(id, on: $0) } ?? store.song(id)
    }

    private var songSettings: SongSettings {
        SongSettings(
            drums: settings.myPart == .drums, chords: settings.myPart == .chords, smallestTextSize: settings.smallestTextSize,
            showSongOrder: settings.showSongOrder, lastEditScope: settings.lastEditScope, rememberEditScope: { settings.lastEditScope = $0 })
    }

    private var context: SongContext {
        SongContext(store: store, settings: songSettings, timer: timer, setlist: setlist, edit: model.edit, drawing: model.drawing, listenClosed: sheet == nil)
    }

    var body: some View {
        if let song = current {
            content(song)
        } else {
            ContentUnavailableView("Song not found", systemImage: "music.note")
        }
    }

    private func content(_ song: Song) -> some View {
        let prefs = store.prefs(song.id)
        let click = SongClick(store: store, settings: songSettings, model: model, context: context, voiceOver: voiceOver)
        return SongChartPane(song: song, prefs: prefs, click: click, currentID: currentID, sheet: $sheet)
            .modifier(SongControlsLayer(song: song, prefs: prefs, click: click, wide: sizeClass == .regular, currentID: $currentID, sheet: $sheet))
            .modifier(SongEditHost(song: song, click: click))
            .modifier(SongToolbar(song: song, prefs: prefs, click: click, focus: focus, sheet: $sheet))
            .modifier(SongPageSheets(song: song, prefs: prefs, click: click, sheet: $sheet))
            .modifier(SongPageHooks(song: song, prefs: prefs, click: click, currentID: currentID, focus: focus, onShown: onShown, sheet: $sheet))
    }
}
