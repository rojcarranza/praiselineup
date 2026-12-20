import Foundation

// Undo, Redo and Clear for a drawing on the song page (PLS-461). The app keeps its own list of steps, built like ChartEditSession's past and
// future, so a turn of the phone (which lays the chart out again and makes Apple's own undo forget) cannot lose them. The steps live only on
// the device and only while the song page is open (a key, capo or view change keeps each place's steps); nothing here is ever sent. Every change they make goes through the store's setInk.

/// How this person's drawing stood in one key, capo and view: the marks, and whether a leader shared them with the team.
struct InkState {
    var groups: [InkGroup] = []
    var shared = false
    /// The lineup song the shared drawing named, so Undo can share it again.
    var lineupSongID: String?
}

extension InkState: Equatable {
    /// Two states are the same drawing when they hold the same marks. The Share setting rides along: a cleared shared layer leaves the store
    /// when its note is deleted, and that must not make the steps look like a change from elsewhere.
    static func == (a: InkState, b: InkState) -> Bool { a.groups == b.groups }
}

/// The steps of one drawing: what stood before each change (`past`) and what an Undo took back (`future`).
struct InkSteps: Equatable {
    /// How many steps back Undo reaches; the oldest fall off.
    static let limit = 50

    /// The song, key, capo and lyrics view the steps belong to. The store keeps one InkSteps per Place until the song page closes.
    struct Place: Hashable {
        var songID: String, key: String, capo: Int, lyricsOnly: Bool
    }

    let place: Place
    private(set) var past: [InkState] = []
    private(set) var future: [InkState] = []
    /// The drawing as the steps last left it; when the store holds something else, the drawing changed from elsewhere and the steps are void.
    private(set) var standing: InkState

    init(place: Place, standing: InkState) {
        self.place = place
        self.standing = standing
    }

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// The Share setting is not a step, so it is read from the store again before each step. A step keeps the stored setting; only a layer that
    /// had left the store (a cleared shared drawing whose note was deleted) is shared again as it was.
    mutating func carry(_ now: InkState) {
        standing.shared = now.shared
        standing.lineupSongID = now.lineupSongID
    }

    /// One touch of a tool, or one Clear, left the drawing as `new`. A change drops the steps an Undo had taken back.
    mutating func record(_ new: InkState) {
        guard new != standing else {
            standing = new
            return
        }
        past.append(standing)
        if past.count > Self.limit { past.removeFirst(past.count - Self.limit) }
        future = []
        standing = new
    }

    /// The drawing one step back, or nil with none.
    mutating func undo() -> InkState? {
        guard let back = past.popLast() else { return nil }
        future.append(standing)
        standing = back
        return back
    }

    /// The drawing one step forward, or nil with none.
    mutating func redo() -> InkState? {
        guard let forward = future.popLast() else { return nil }
        past.append(standing)
        standing = forward
        return forward
    }
}

extension ChurchStore {
    /// The one place that builds the key the steps are kept under.
    private func inkPlace(_ songID: String, _ key: String, _ capo: Int, _ lyricsOnly: Bool) -> InkSteps.Place {
        InkSteps.Place(songID: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
    }

    /// How this person's drawing stands in this view now.
    func inkState(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkState {
        guard let layer = ink(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) else { return InkState() }
        return InkState(groups: layer.groups, shared: layer.shared == true, lineupSongID: layer.lineupSongID)
    }

    /// The steps for this view, or nil when there are none or the drawing changed from elsewhere since (another device, a chord edit).
    private func currentInkSteps(_ songID: String, key: String, capo: Int, lyricsOnly: Bool) -> InkSteps? {
        guard let steps = inkSteps[inkPlace(songID, key, capo, lyricsOnly)],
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
            ?? InkSteps(place: inkPlace(songID, key, capo, lyricsOnly), standing: standing)
        steps.carry(standing)
        apply()
        steps.record(inkState(songID, key: key, capo: capo, lyricsOnly: lyricsOnly))
        keepInkSteps(steps)
    }

    private func step(_ songID: String, key: String, capo: Int, lyricsOnly: Bool, _ move: (inout InkSteps) -> InkState?) -> Bool {
        guard var steps = currentInkSteps(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) else { return false }
        steps.carry(inkState(songID, key: key, capo: capo, lyricsOnly: lyricsOnly))
        guard let target = move(&steps) else { return false }
        let gone = ink(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) == nil
        setInk(target.groups, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
        if gone, target.shared, let lineup = target.lineupSongID ?? thisSundayLineupSongID(songID) {
            setInkShared(true, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly, lineupSongID: lineup)
        }
        keepInkSteps(steps)
        return true
    }
}
