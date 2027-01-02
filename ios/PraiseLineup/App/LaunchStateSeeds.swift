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

        /// `-plState notSent=1`, after `groups=2`, `events=...` or `band=1`: the server refused a new date of every group and a new song and post of
        /// the open one, as it does when this person planned them offline and no longer leads. The group that is not open has the soonest.
        @MainActor func seedNotSent(in store: Store) {
            let why = "Your role cannot do this"
            for group in store.groups {
                let kind = DateKind.allowed(in: group.church.kind)[0]
                let day = Calendar.current.date(byAdding: .day, value: group.isOpen ? 8 : 1, to: PLClock.now) ?? PLClock.now
                let date = GroupDate(id: "not-sent", date: day, kind: kind, place: group.isOpen ? "Chapel" : "The Old Mill")
                store.inGroup(group.id) { store in
                    store.mutate { state in
                        // `band=1` seeds no sync state, which is where a refused date is marked.
                        state.sync = state.sync ?? SyncState(churchID: group.id)
                        state.services = ((state.services ?? []) + [date]).sorted { $0.date < $1.date }
                        state.sync?.firstSave(.start(.sunday, key: UUID().uuidString), for: date.id)
                        state.sync?.firstSave(.refused(why), for: date.id)
                    }
                }
                guard !group.isOpen else { continue }
                store.mutate { $0.parked[group.id.uuidString]?.dates.append(GroupDateSummary(id: date.id, groupID: group.id, date: date.date, kind: kind)) }
            }
            let song = Song(
                id: "not-sent-song", title: "Abide with Me", artist: "Henry Francis Lyte", key: "Eb", time: "4/4", bpm: 70,
                chordPro: "{start_of_verse: Verse 1}\n[Eb]Abide with [Bb]me, fast [Cm]falls the [Ab]eventide\n{end_of_verse}")
            var post = Post(
                id: "not-sent-post", kind: .post, author: store.me.name, authorKey: store.me.key, body: song.title, createdAt: PLClock.now)
            post.move(.sendStarted)
            post.move(.refused(why))
            store.mutate { state in
                var team = state.team ?? TeamState()
                team.posts.append(post)
                state.team = team
                state.customSongs.append(song)
                state.sync?.firstSave(.start(.song, key: UUID().uuidString), for: song.id)
                state.sync?.firstSave(.refused(why), for: song.id)
            }
        }
    }
#endif
