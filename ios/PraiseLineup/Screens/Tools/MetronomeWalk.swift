import Foundation

/// Which song and tempo the Tools metronome plays: a date's lineup (the next date's until the person picks another, an earlier date's
/// included), held by song id and never by position, or Free.
/// `handle(_:lineup:)` is the one function every move goes through; it returns what the click must do, so a lineup that a
/// sync removes, reorders or retimes under a playing click restarts it only when the shown song, tempo or time changed
/// (as stage mode does), and a reorder alone never adds a count-in. The mode is a named value, not the segment's label.
struct MetronomeWalk: Equatable {
    enum Mode: Hashable { case lineup, free }

    /// What the click plays for one song of the lineup: the practice tempo over the team's where one is set.
    struct Entry: Equatable {
        var songID: String
        var bpm: Int
        var time: String
        var countInBars: Int
    }

    enum Event: Equatable {
        /// The metronome page opened. `hasSongs` is whether the next date has songs on this phone (never for a Just me player).
        case opened(hasSongs: Bool)
        /// The person started the click.
        case started
        case chose(Mode)
        /// The person picked a date's lineup in the chooser; nil is the next date. The lineup passed with the event is that date's.
        case dateChosen(String?)
        case load(songID: String)
        case previous
        case next
        /// The lineup, a song's tempo or time, or a practice tempo changed in the store.
        case lineupChanged
        /// The person set the tempo (the stepper, tap tempo): the click already follows it live.
        case tempoSet(Int)
        case timeSet(String)
    }

    /// What the click does after a move. `restart` also retunes a click a phone call stopped.
    enum Command: Equatable {
        case none
        case restart
        case stop
    }

    private(set) var mode: Mode = .lineup
    /// Whether the person picked a side or started the click: from then on the page opens on that side while the app runs,
    /// and a sync that fills or empties the lineup never moves it.
    private var sideKept = false
    /// The date whose lineup plays, by the id its page goes by; nil is the next date, whichever that is now.
    private(set) var dateID: String?
    /// The loaded song; nil until the first lineup is read, and while the lineup is empty.
    private(set) var songID: String?
    private(set) var freeBpm = 72
    private(set) var freeTime = "4/4"
    /// What the loaded song played as last read, to tell a real change from a reorder.
    private var seen: Entry?
    /// Where the loaded song stood in the lineup, so a removed song gives way to its neighbour.
    private var position = 0

    /// The loaded song's entry in this lineup, or nil when the lineup is empty. Before the first read it is the first song.
    func shown(in lineup: [Entry]) -> Entry? {
        songID.flatMap { id in lineup.first { $0.songID == id } } ?? (songID == nil ? lineup.first : nil)
    }

    mutating func handle(_ event: Event, lineup: [Entry]) -> Command {
        switch event {
        case .opened(let hasSongs):
            guard !sideKept else { return .none }
            mode = hasSongs ? .lineup : .free
            return .none
        case .started:
            sideKept = true
            return .none
        case .chose(let chosen):
            sideKept = true
            guard chosen != mode else { return .none }
            mode = chosen
            if chosen == .free { return .restart }
            _ = settle(in: lineup)
            return seen == nil ? .stop : .restart
        case .dateChosen(let id):
            sideKept = true
            let same = id == dateID && mode == .lineup
            dateID = id
            mode = .lineup
            guard !same else { return .none }
            songID = nil
            position = 0
            seen = nil
            _ = settle(in: lineup)
            return seen == nil ? .stop : .restart
        case .load(let id):
            guard let k = lineup.firstIndex(where: { $0.songID == id }) else { return .none }
            return move(to: k, in: lineup)
        case .previous:
            return move(to: position - 1, in: lineup)
        case .next:
            return move(to: position + 1, in: lineup)
        case .lineupChanged:
            let had = seen != nil
            let changed = settle(in: lineup)
            guard mode == .lineup else { return .none }
            if seen == nil { return had ? .stop : .none }
            return changed ? .restart : .none
        case .tempoSet(let bpm):
            if mode == .free { freeBpm = bpm } else { seen?.bpm = bpm }
            return .none
        case .timeSet(let time):
            guard mode == .free else { return .none }
            freeTime = time
            return .restart
        }
    }

    private mutating func move(to k: Int, in lineup: [Entry]) -> Command {
        guard lineup.indices.contains(k) else { return .none }
        songID = lineup[k].songID
        _ = settle(in: lineup)
        return .restart
    }

    /// Finds the loaded song in the lineup again, or its neighbour when it left. Returns whether the click would play something else.
    private mutating func settle(in lineup: [Entry]) -> Bool {
        let k: Int?
        if let id = songID, let found = lineup.firstIndex(where: { $0.songID == id }) {
            k = found
        } else if songID == nil || lineup.isEmpty {
            k = lineup.isEmpty ? nil : 0
        } else {
            k = min(position, lineup.count - 1)
        }
        let target = k.map { lineup[$0] }
        songID = target?.songID
        position = k ?? 0
        let before = seen
        seen = target
        return target?.songID != before?.songID || target?.bpm != before?.bpm || target?.time != before?.time
    }
}
