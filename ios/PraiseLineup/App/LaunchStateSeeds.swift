import Domain
import Foundation

extension LaunchState {
    /// `away=Ruth Jansen:2026-11-14:2026-11-16+Daniel Bakker:2026-11-22` marks those people away in the sample church, for pictures and
    /// tests without a server: a range's first and last day, or one day. This person's own range goes into their list (`seedAway`).
    var sampleAway: [String: [AwayRange]] {
        var all: [String: [AwayRange]] = [:]
        for entry in (values["away"] ?? "").split(separator: "+") {
            let parts = entry.split(separator: ":").map(String.init)
            guard parts.count >= 2 else { continue }
            all[parts[0], default: []].append(AwayRange(startsOn: parts[1], endsOn: parts.count > 2 ? parts[2] : parts[1]))
        }
        return all
    }

    #if DEBUG
        @MainActor func seedAway(in store: Store) {
            if let mine = sampleAway[store.me.name] { store.setMyAway(mine) }
        }
    #endif
}

#if DEBUG
    extension LaunchState {
        /// `-plState practiceDays=<n>` marks the n days before today as practice days, and `played=<song id>` that song as played today, for the
        /// pictures and UI tests of Today's practice.
        @MainActor func seedPractice(_ practice: PracticeModel) {
            let today = PracticeDay(PLClock.now)
            for back in stride(from: Int(self["practiceDays"] ?? "") ?? 0, to: 0, by: -1) {
                practice.send(.played(song: "seeded-practice", seconds: PracticeLog.practisedSeconds, day: today.adding(days: -back)))
            }
            if let song = self["played"] { practice.send(.played(song: song, seconds: PracticeLog.practisedSeconds, day: today)) }
        }
    }
#endif
