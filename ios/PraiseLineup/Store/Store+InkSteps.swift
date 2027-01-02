import Domain
import Foundation

extension Store {
    /// The one place that builds the key the steps are kept under.
    private func inkPlace(_ songID: String, _ key: String, _ capo: Int, _ lyricsOnly: Bool) -> InkSteps.Place {
        InkSteps.Place(songID: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
    }

    /// How this person's drawing stands in this view now.
    func inkState(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkState {
        let view = InkView(key: key, capo: capo, lyricsOnly: lyricsOnly)
        let layers = inkLayers(songID)
        guard let layer = view.shown(in: layers) else { return InkState() }
        // Not `layer.shared`, which is true while any part is: Undo shares a cleared drawing again, and must not share a private part.
        return InkState(groups: layer.groups, shared: view.staysShared(in: layers), lineupSongID: layer.lineupSongID)
    }

    /// The steps for this view, or nil when there are none or the drawing changed from elsewhere since (another device).
    private func currentInkSteps(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkSteps? {
        let kept = inkSteps[inkPlace(songID, key, capo, lyricsOnly)]
        guard let steps = song(songID).flatMap({ kept?.named(on: $0) }) ?? kept,
            steps.standing == inkState(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
        else { return nil }
        return steps
    }

    func canUndoInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> Bool {
        currentInkSteps(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)?.canUndo == true
    }

    func canRedoInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> Bool {
        currentInkSteps(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)?.canRedo == true
    }

    /// Whether this person has any mark in this view, for Clear.
    func hasInk(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> Bool {
        ink(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)?.groups.isEmpty == false
    }

    /// The canvas drew or erased: keeps what was drawn, as one step.
    func drawInk(_ groups: [InkGroup], for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        change(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) { setInk(groups, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly) }
    }

    /// Removes every mark of this person's in this key, capo and view, on every page, as one step.
    func clearInk(for songID: String, key: String, capo: Int, lyricsOnly: Bool) {
        guard hasInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) else { return }
        drawInk([], for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
    }

    @discardableResult
    func undoInk(for songID: String, key: String, capo: Int, lyricsOnly: Bool) -> Bool {
        step(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) { $0.undo() }
    }

    @discardableResult
    func redoInk(for songID: String, key: String, capo: Int, lyricsOnly: Bool) -> Bool {
        step(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) { $0.redo() }
    }

    /// The song page closed: every place's steps are forgotten. A key, capo or view change does not end them.
    func endInkSteps() { keepInkSteps(nil) }

    private func change(_ songID: String, key: String, capo: Int, lyricsOnly: Bool, _ apply: () -> Void) {
        let standing = inkState(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
        // Steps that no longer match what is stored (another device changed the drawing) start again from what is stored.
        var steps =
            currentInkSteps(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
            ?? InkSteps(place: inkPlace(songID, key, capo, lyricsOnly), standing: standing, on: song(songID))
        steps.carry(standing)
        apply()
        steps.record(inkState(songID, key: key, capo: capo, lyricsOnly: lyricsOnly))
        keepInkSteps(steps)
    }

    private func step(_ songID: String, key: String, capo: Int, lyricsOnly: Bool, _ move: (inout InkSteps) -> InkState?) -> Bool {
        guard var steps = currentInkSteps(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) else { return false }
        steps.carry(inkState(songID, key: key, capo: capo, lyricsOnly: lyricsOnly))
        guard let target = move(&steps) else { return false }
        let gone = !hasInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
        setInk(target.groups, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
        if gone, target.shared, !target.groups.isEmpty, let lineup = target.lineupSongID ?? nextDateLineupSongID(songID) {
            setInkShared(true, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly, lineupSongID: lineup)
        }
        keepInkSteps(steps)
        return true
    }
}
