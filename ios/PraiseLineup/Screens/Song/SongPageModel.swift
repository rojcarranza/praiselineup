import ChordKit
import Domain
import PracticeAudio
import SwiftUI

/// What the song page's children share. Everything one child alone uses is that child's own private `@State`; what is here is read or moved
/// by two or more of them (the chart, the controls, the top bar, the sheets and the page's tasks).
/// The page's machines each keep one value here, written only from here: `ChartFollow.send` through `send(_:)` and `PracticeLoop.handle`
/// through `handle(_:)`. The draft of Edit chart is written by `beginEdit`, `endEdit`, `save(in:)` and `withEdit(_:)`; what it does on each
/// move is decided inside `ChartEditSession` (`send`, `setSide` and its save rule).
@MainActor @Observable
final class SongPageModel {
    /// The Draw button: with it on a finger draws on the chart as well as Apple Pencil, and Apple's tool picker shows.
    var drawing = false
    /// Apple's tool picker floats over the page (an iPad's palette, an iPhone's pen button), as the drawing canvas last heard when it showed;
    /// docked along an edge it does not.
    var paletteFloats = false
    /// While Draw is on where the tool picker floats, it sits at the bottom over the dock, so the dock and the strips that go with it move
    /// under the top bar, clear of it. Done puts them back.
    var controlsOnTop: Bool { drawing && paletteFloats }

    /// Edit chart (PLS-112): the draft while the chart is edited by tapping, nil while it is read.
    private(set) var edit: ChartEditSession?
    /// The group Edit chart was opened in.
    private var editGroup: UUID?
    /// Done, or Edit as text, with unsaved changes: Save, Discard changes or Keep editing.
    var leaving: SongScreen.EditLeave?
    /// Save found the song deleted: Save as a new song, or Keep editing.
    var askingAsNew = false
    /// What the last Save kept, read beside Save until the next change.
    var savedNote: String?

    /// Whether the chart moves by itself while the click plays (PLS-400).
    private(set) var follow = ChartFollow()
    /// Where each chord falls in time, read from the song's chart when it changes; nil for a song with no chord (nothing lights then).
    var timeline: ChordTimeline?
    /// The chord sounding now while the click plays: lit on the chart, which follows it.
    var lit: InkAnchor?
    /// The light's catch-up after a tap on a section's name (PLS-706 part 4); cleared whenever the click starts over.
    var catchUp = ChordCatchUp()

    /// The practice loop and tempo ladder (PLS-751), and a count that restarts the wait before an untaken Loop offer goes.
    private(set) var practiceLoop = PracticeLoop()
    var loopOfferTouch = 0

    /// While the click plays, its tempo bar (a drummer's full tempo panel) shows over the chart only until 3 s after the count-in or
    /// the last touch on it, so it does not take the song's room (PLS-31). Each touch counts up and starts the 3 s again.
    var barShown = false
    var barTouch = 0

    /// The parts of the recording that plays (`SongParts`) for its bar's buttons and the chart's section names.
    var parts: [SongPart] = []

    /// The size the chart is fitted at and the largest whole size, which the Display sheet shows.
    var fittedSize: CGFloat = 18
    var largestSize = ChartFitter.largestSize

    @discardableResult func send(_ event: ChartFollow.Event) -> ChartFollow.Move { follow.send(event) }

    @discardableResult func handle(_ event: PracticeLoop.Event) -> [PracticeLoop.Effect] { practiceLoop.handle(event) }

    func beginEdit(_ session: ChartEditSession, in group: UUID?) {
        savedNote = nil
        edit = session
        editGroup = group
    }

    /// The song the page shows, by the id it goes by now: the chart can open just before the song's first save is answered, and the answer
    /// renames it. A song that left the date's setlist while its chart is open shows as the library has it. One that was deleted stays while Edit
    /// chart holds an unsaved change that Save would ask about. A group's song stays only in the group the change was made in, or Save would
    /// add it to another one; the person's own stays whichever group is open, and goes with everything else at Start over.
    func song(_ id: String, on date: String?, in store: Store) -> Song? {
        let id = store.currentSongID(id)
        if let held = date.flatMap({ store.lineupSong(id, on: $0) }) ?? store.song(id) { return held }
        guard var edit else { return nil }
        edit.follow(id: id)
        let effect = edit.save(stored: nil, version: nil)
        guard effect == .conflict || effect == .askAsNew else { return nil }
        let song = edit.saved.song
        let stays = song.own == true ? store.deletedMarkup[id] != nil : editGroup == store.account?.church?.id
        return stays ? song : nil
    }

    func endEdit() { edit = nil }

    /// What Edit chart holds unsaved, as Save your changes asks about it on the way out; nil when nothing is.
    func unsaved(in store: Store) -> SaveQuestion.Work? {
        guard let edit, edit.hasChanges else { return nil }
        return SaveQuestion.Work(
            message: edit.songChanged
                ? String(localized: "You changed everyone's chart and have not saved.") : String(localized: "You changed the chart and have not saved."),
            save: { self.save(in: store) })
    }

    /// The same once the sign-in ended and the page is gone: no page is left to ask about a deleted song after Save, so the question does.
    func left(in store: Store) -> SaveQuestion.Work? {
        guard let edit, let unsaved = unsaved(in: store) else { return nil }
        return store.savesAsNew(edit, openedIn: editGroup) ? .onDeletedSong { _ = self.saveAsNew(in: store) } : unsaved
    }

    /// Changes the draft; a change after a save takes the save's note off the bar.
    func withEdit(_ body: (inout ChartEditSession) -> Void) {
        guard var e = edit else { return }
        body(&e)
        if e.hasChanges { savedNote = nil }
        edit = e
    }

    /// The page shows its song by another id: its first save was answered, or a removed song came back as a new one. Edit chart left open goes
    /// on as a draft of that song.
    func pageTurned(to id: String) { withEdit { $0.follow(id: id) } }

    /// Done, or Edit as text: with unsaved changes the page asks; without, the editor closes at once (`SongEditHost`).
    func leave(_ how: SongScreen.EditLeave) {
        guard edit != nil else { return }
        leaving = how
    }

    /// Just for me keeps the marks with this person's song settings; For everyone saves the team's song as the text editor does, as a new
    /// version, and the drawings on an edited line follow their words.
    func save(in store: Store) {
        guard var e = edit else { return }
        switch store.saveChart(&e, openedIn: editGroup) {
        case .saved(let number):  // A song on the server gets its version number there, which this device's count does not match.
            savedNote = SavedState.isServerID(e.song.id) ? String(localized: "Saved") : String(localized: "Saved as version \(number)")
        case .savedMarks: savedNote = String(localized: "Saved your marks")
        case .asked:  // A teammate changed the song while this was open: the question of whose to keep is up, so the editor closes on it.
            edit = nil
            leaving = nil
            return
        case .removed: askingAsNew = true
        case .nothing: break
        }
        edit = e
    }

    /// Save as a new song. False when nothing was saved, and then the change stays in the editor.
    func saveAsNew(in store: Store) -> Bool {
        guard var e = edit, store.saveAsNew(&e, openedIn: editGroup) else { return false }
        savedNote = String(localized: "Saved")
        edit = e
        return true
    }

    /// Whether Save as a new song has a library to save the song in.
    func canSaveAsNew(in store: Store) -> Bool {
        guard let song = edit?.saved.song else { return false }
        return store.whereOpened(song, in: editGroup) { $0.placeToSaveAgain(song, of: editGroup) != nil }
    }

    /// The bar comes back and its wait to fold starts again.
    func touchBar() { barTouch += 1 }
}
