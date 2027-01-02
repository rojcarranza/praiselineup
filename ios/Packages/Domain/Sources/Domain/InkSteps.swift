import Foundation

// Undo, Redo and Clear for a drawing on the song page (PLS-461). The app keeps its own list of steps, built like ChartEditSession's past and
// future, so a turn of the phone (which lays the chart out again and makes Apple's own undo forget) cannot lose them. The steps live only on
// the device and only while the song page is open (a key, capo or view change keeps each place's steps); nothing here is ever sent. Every change they make goes through the store's setInk.

/// How this person's drawing stood in one key, capo and view: the marks, and whether a leader shared them with the team.
public struct InkState: Sendable {
    public var groups: [InkGroup] = []
    public var shared = false
    /// The lineup song the shared drawing named, so Undo can share it again.
    public var lineupSongID: String?

    public init(groups: [InkGroup] = [], shared: Bool = false, lineupSongID: String? = nil) {
        self.groups = groups
        self.shared = shared
        self.lineupSongID = lineupSongID
    }
}

extension InkState: Equatable {
    /// Two states are the same drawing when they hold the same marks. The Share setting rides along: a cleared shared layer leaves the store
    /// when its note is deleted, and that must not make the steps look like a change from elsewhere.
    public static func == (a: InkState, b: InkState) -> Bool { a.groups == b.groups }
}

/// The steps of one drawing: what stood before each change (`past`) and what an Undo took back (`future`).
public struct InkSteps: Equatable, Sendable {
    /// How many steps back Undo reaches; the oldest fall off.
    public static let limit = 50

    /// The song, key, capo and lyrics view the steps belong to. The store keeps one InkSteps per Place until the song page closes.
    public struct Place: Hashable, Sendable {
        public var songID: String, key: String, capo: Int, lyricsOnly: Bool

        public init(songID: String, key: String, capo: Int, lyricsOnly: Bool) {
            self.songID = songID
            self.key = key
            self.capo = capo
            self.lyricsOnly = lyricsOnly
        }
    }

    public let place: Place
    /// The chart the drawings of every step are placed on.
    private var chart: KeyedChart?
    public private(set) var past: [InkState] = []
    public private(set) var future: [InkState] = []
    /// The drawing as the steps last left it; when the store holds something else, the drawing changed from elsewhere and the steps are void.
    public private(set) var standing: InkState

    public init(place: Place, standing: InkState, on song: Song? = nil) {
        self.place = place
        self.standing = standing
        chart = song.map(KeyedChart.init)
    }

    /// The steps on the song as it is now: after a leader changed the chart, Undo puts each drawing back by its word.
    public func named(on song: Song) -> InkSteps {
        guard let words = chart?.words(on: song) else { return self }
        func moved(_ state: InkState) -> InkState {
            var state = state
            state.groups = state.groups.map { $0.moved(by: words) }
            return state
        }
        var steps = self
        (steps.past, steps.future, steps.standing) = (past.map(moved), future.map(moved), moved(standing))
        steps.chart = KeyedChart(song)
        return steps
    }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    /// The Share setting is not a step, so it is read from the store again before each step. A step keeps the stored setting; only a drawing
    /// that was cleared, whether or not its note has left the server yet, is shared again as it was.
    public mutating func carry(_ now: InkState) {
        standing.shared = now.shared
        standing.lineupSongID = now.lineupSongID
    }

    /// One touch of a tool, or one Clear, left the drawing as `new`. A change drops the steps an Undo had taken back.
    public mutating func record(_ new: InkState) {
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
    public mutating func undo() -> InkState? {
        guard let back = past.popLast() else { return nil }
        future.append(standing)
        standing = back
        return back
    }

    /// The drawing one step forward, or nil with none.
    public mutating func redo() -> InkState? {
        guard let forward = future.popLast() else { return nil }
        past.append(standing)
        standing = forward
        return forward
    }
}
