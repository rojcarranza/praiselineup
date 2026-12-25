import Domain
import Foundation
import StarterSongs

#if DEBUG || PL_SPEED
    extension Store {
        /// `large=N` after `groups=2`: a big church for the speed tests (PLS-567). New Life Church gets N songs (copies of the starter charts with their
        /// real ChordPro, a third tagged), a year of past Sundays and half a year ahead, each with five songs and a full band; The Wanderers gets N/3
        /// songs and 40 dates; Ruth gets 25 songs of her own. At 400 that is 559 Library rows. Nothing is random, so every run draws the same church.
        func seedLargeChurch(songs n: Int, weeksAhead: Int = 26, weeksBack: Int = 52, now: Date = PLClock.now) {
            let templates = SampleGroup.allStarters
            let tags = ["Communion", "Christmas", "Easter", "Fast", "Opener", "Slow", "Response", "Advent", "Baptism"]
            func make(_ i: Int, prefix: String) -> Song {
                let t = templates[i % templates.count]
                var chord = t.chordPro
                if i % 3 == 0 { chord = "{tag: \(tags[i % tags.count])}\n" + chord }
                // Every chart its own text, as real songs are: copies of a few charts hid the cost of reading each one (PLS-743).
                chord += "\n{comment: \(prefix) \(i)}"
                let id = UUID(uuidString: String(format: "%@-0000-4000-8000-%012d", prefix, i)) ?? UUID()
                return Song(
                    id: id.uuidString, title: i < templates.count ? t.title : "\(t.title) (\(i / templates.count + 1))", artist: t.artist, key: t.key,
                    time: t.time, bpm: t.bpm, credits: t.credits, chordPro: chord)
            }
            let church = (0..<n).map { make($0, prefix: "C0C0C0C0") }
            let band = (0..<max(n / 3, 1)).map { make($0, prefix: "BA0D0000") }
            let own = (0..<25).map { i -> Song in
                var s = make(i + 7, prefix: "0A0A0A0A")
                s.id = "own-perf-\(i)"
                s.own = true
                s.title = "My " + s.title
                return s
            }
            let calendar = Calendar.current
            let sunday =
                calendar.nextDate(after: calendar.startOfDay(for: now), matching: DateComponents(hour: 10, weekday: 1), matchingPolicy: .nextTime) ?? now
            let parts = ["Leader", "Keys", "Guitar", "Bass", "Drums", "Vocals"]
            // The church's members by account, the rest as people without the app.
            let members = state.account?.members ?? []
            let people = ["Anna Visser", "Daniel Bakker", "Sam Mulder", "Lotte Smit", "Ruth Jansen", "Bram de Wit"].map { name in
                members.first { $0.displayName == name }.map { PersonKey.account($0.userID) } ?? .name(name)
            }
            var services: [GroupDate] = []
            var lineups: [String: Lineup] = [:]
            var ready: [(date: String, song: String)] = []
            for w in -weeksBack..<weeksAhead {
                let date = calendar.date(byAdding: .day, value: 7 * w, to: sunday) ?? sunday
                let id = UUID(uuidString: String(format: "5E5E5E5E-0000-4000-8000-%012d", w + 1000))!.uuidString
                var assignments: [String: PersonKey] = [:]
                for (k, p) in parts.enumerated() { assignments[p] = people[(k + w + 600) % people.count] }
                services.append(GroupDate(id: id, date: date, lineup: .published, assignments: assignments))
                let picks = (0..<5).map { k in church[(w + 1000 + 37 * k) * 31 % church.count] }
                lineups[id] = Lineup(entries: picks.map { LineupEntry(songID: $0.id, key: $0.key) })
                if w >= 0 && w < 3 { for p in picks.prefix(3) { ready.append((id, p.id)) } }
            }
            let bandID = "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"
            mutate { state in
                state.customSongs = church + own + state.customSongs.filter { $0.own == true }
                var sync = state.sync ?? SyncState(churchID: state.account!.church!.id)
                for s in church { sync.songVersions[s.id] = 1 }
                state.sync = sync
                state.services = services
                state.lineups = lineups
                for mark in ready { state.readyEvent(.marked(date: mark.date, song: mark.song)) }
                if var parked = state.parked[bandID] {
                    parked.songs = band
                    var dates: [GroupDateSummary] = []
                    var bandServices: [GroupDate] = []
                    for d in -20..<20 {
                        let date = calendar.date(byAdding: .day, value: 7 * d + 5, to: sunday) ?? sunday
                        let id = "gig-perf-\(d + 100)"
                        dates.append(GroupDateSummary(id: id, groupID: parked.church.id, date: date, myPart: "Drums", kind: .gig, songs: 12, ready: 3))
                        bandServices.append(
                            GroupDate(id: id, date: date, assignments: ["Drums": .account(state.account!.user.id)], kind: .gig, place: "The Rusty Anchor"))
                    }
                    parked.dates = dates
                    parked.services = bandServices
                    state.parked[bandID] = parked
                }
            }
        }
    }
#endif
