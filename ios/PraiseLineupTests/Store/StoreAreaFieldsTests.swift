// Which stored fields of the church's state are copied into an area: a field no area copies is observed by nobody, so a write to it redraws no screen.

import XCTest

@testable import PraiseLineup

/// Intent (PLS-1102, the captain's choice "Add a unit test that writes each field and expects a redraw"): every stored field of `ChurchState`,
/// `GroupRows`, `ParkedGroup` and `SyncState` is written through a writer this test owns, and the area values built from the state must change.
/// A field with no writer fails by name, so a field added later is given an area, or an entry here, before it merges. The state is the
/// two-group seed (`seedTwoGroups`); the values written are ones it does not hold.
@MainActor
final class StoreAreaFieldsTests: XCTestCase {
    private typealias Write = (inout ChurchState) -> Void

    private var dir: URL!
    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-fields-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private let song = Song(id: "f-song", title: "F", artist: "A", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private let someone = UUID()
    private var layer: InkLayer { InkLayer(key: "D", capo: 0, lyricsOnly: false) }
    private var note: LineNote { LineNote(section: 0, line: 0, text: "t") }
    private var event: ChurchEvent { ChurchEvent(id: "f-event", title: "t", startsAt: day, endsAt: nil, place: "p", note: "n") }

    private func seededState() -> ChurchState {
        let store = ChurchStore(directory: dir)
        store.seedTwoGroups()
        return store.state
    }

    /// Every area's value, as the store builds them in `refreshAreas`.
    private func areas(_ s: ChurchState) -> [Snapshot] {
        [
            Snapshot(SongsArea(s)), Snapshot(LineupsArea(s)), Snapshot(GroupsArea(s)), Snapshot(InkNotesArea(s)), Snapshot(PracticeArea(s)),
            Snapshot(PrefsArea(s)), Snapshot(SyncBookkeepingArea(s)), Snapshot(SyncQueueArea(s)),
        ]
    }

    /// Fields that hold other fields: the rows of every group (`GroupRows`, `ParkedGroup.rows`), which this test writes one by one, and the
    /// length of one `inGroup` call.
    private let holders: Set<String> = ["ChurchState.groups", "ChurchState.looseRows", "ChurchState.focus", "ParkedGroup.rows", "GroupRows.sync"]

    private func writers() -> [String: Write] {
        let song = song
        let day = day
        let someone = someone
        let layer = layer
        let note = note
        let event = event
        func parked(_ s: inout ChurchState, _ change: (inout ParkedGroup) -> Void) {
            if let key = s.groups.keys.sorted().first { change(&s.groups[key]!) }
        }
        return [
            "ChurchState.ownSongs": { $0.ownSongs.append(song) },
            "ChurchState.deletedOwnSongs": { $0.deletedOwnSongs["f"] = day },
            "ChurchState.prefs": { $0.prefs["f"] = SongPrefs() },
            "ChurchState.ready": { $0.ready = ($0.ready ?? []).union(["f"]) },
            "ChurchState.memberName": { $0.memberName = "F" },
            "ChurchState.revisions": { $0.revisions = ["f": []] },
            "ChurchState.person": { $0.person?.user.displayName += "x" },
            "ChurchState.sessionState": { $0.move(.ended) },
            "ChurchState.justMe": { $0.justMe.toggle() },
            "ChurchState.plus": { $0.plus = !($0.plus ?? false) },
            "ChurchState.setlist": { $0.setlist = PersonalSetlist(name: "f", songIDs: ["a"]) },
            "ChurchState.showStarterSongs": { $0.showStarterSongs = !($0.showStarterSongs ?? false) },
            "ChurchState.songbookPicks": { $0.songbookPicks.append("f") },
            "ChurchState.libraryName": { $0.libraryName = "F" },
            "ChurchState.libraryNameHintSeen": { $0.libraryNameHintSeen.toggle() },
            "ChurchState.guide": { $0.guide.hidden = !($0.guide.hidden ?? false) },
            "ChurchState.groupGuide": { $0.groupGuide["f"] = GettingStartedState() },
            "ChurchState.starterSongsUnsent": { $0.starterSongsUnsent = !($0.starterSongsUnsent ?? false) },
            "ChurchState.openGroupID": { s in
                let open = s.openGroupID
                s.openGroup(s.groups.keys.compactMap { UUID(uuidString: $0) }.first { $0 != open })
            },
            "ChurchState.myAway": { $0.myAway.unsent = !($0.myAway.unsent ?? false) },
            "ChurchState.starterPrefsUnsent": { $0.starterPrefsUnsent = UnsentStarterPrefs(userID: someone, songs: ["f"]) },
            "ChurchState.localParts": { $0.localParts = ["F"] },
            "ChurchState.ink": { $0.ink["f"] = [layer] },
            "ChurchState.lineNotes": { $0.lineNotes["f"] = [note] },
            "ChurchState.membersByAccount": { $0.membersByAccount = !($0.membersByAccount ?? false) },

            "GroupRows.songs": { $0.currentRows.songs.append(song) },
            "GroupRows.services": { s in
                var list = s.currentRows.services ?? []
                if let first = list.first { list.append(first) }
                s.currentRows.services = list
            },
            "GroupRows.lineups": { s in
                var all = s.currentRows.lineups ?? [:]
                all["f"] = Lineup()
                s.currentRows.lineups = all
            },
            "GroupRows.readyMarks": { $0.currentRows.readyMarks = $0.currentRows.readyMarks.after(.marked(date: "f-date", song: "f-song")) },
            "GroupRows.teamBpm": { $0.currentRows.teamBpm["f"] = 100 },
            "GroupRows.dismissedAnnouncement": { $0.currentRows.dismissedAnnouncement = "f" },
            "GroupRows.team": { s in
                var team = s.currentRows.team ?? TeamState()
                team.reported.insert("f")
                s.currentRows.team = team
            },
            "GroupRows.sharedInk": { $0.currentRows.sharedInk["f"] = [layer] },
            "GroupRows.sharedLineNotes": { $0.currentRows.sharedLineNotes["f"] = [note] },

            "ParkedGroup.church": { s in parked(&s) { $0.church.name += "x" } },
            "ParkedGroup.teamID": { s in parked(&s) { $0.teamID = UUID() } },
            "ParkedGroup.teamName": { s in parked(&s) { $0.teamName = "f" } },
            "ParkedGroup.members": { s in parked(&s) { $0.members.append(MemberDTO(userID: someone, displayName: "f", role: .member, teamIDs: [], part: "p")) }
            },
            "ParkedGroup.inviteCode": { s in parked(&s) { $0.inviteCode = "f" } },
            "ParkedGroup.ready": { s in parked(&s) { $0.ready = ($0.ready ?? []).union(["f"]) } },
            "ParkedGroup.dates": { s in parked(&s) { $0.dates.append(GroupDate(id: "f", groupID: someone, date: day)) } },
            "ParkedGroup.owner": { s in parked(&s) { $0.owner = someone } },

            "SyncState.churchID": { $0.sync?.churchID = someone },
            "SyncState.since": { $0.sync?.since = day },
            "SyncState.lastSyncedAt": { $0.sync?.lastSyncedAt = day },
            "SyncState.outbox": { $0.sync?.move(.enqueue(.song("f"))) },
            "SyncState.songVersions": { $0.sync?.songVersions["f"] = 1 },
            "SyncState.readyMarks": { $0.sync?.readyMarks["f"] = ["g": true] },
            "SyncState.cantMake": { $0.sync?.cantMake.insert("f") },
            "SyncState.unavailable": { $0.sync?.unavailable["f"] = ["g"] },
            "SyncState.away": { $0.sync?.away["f"] = [AwayRange(startsOn: "2030-01-01", endsOn: "2030-01-02")] },
            "SyncState.conflicts": { $0.sync?.record(SongConflict(mine: song, theirs: song, theirsVersion: 1)) },
            "SyncState.starters": { $0.sync?.starters.append(song) },
            "SyncState.catalog": { $0.sync?.catalog.append(song) },
            "SyncState.adopted": { $0.sync?.adopted.insert("f") },
            "SyncState.lastRefusal": { $0.sync?.lastRefusal = "f" },
            "SyncState.renamedSongs": { $0.sync?.renamedSongs["f"] = "g" },
            "SyncState.renamedServices": { $0.sync?.renamedServices["f"] = "g" },
            "SyncState.renamedPosts": { $0.sync?.renamedPosts = ["f": "g"] },
            "SyncState.removedServices": { $0.sync?.removedServices.insert("f") },
            "SyncState.pastDatesRead": { $0.sync?.pastDatesRead.toggle() },
            "SyncState.eventsRead": { $0.sync?.eventsRead.toggle() },
            "SyncState.firstSaves": { _ = $0.sync?.firstSave(.start(.song, key: "k"), for: "f") },
            "SyncState.people": { $0.sync?.people.append(PersonDTO(id: someone, displayName: "f")) },
            "SyncState.reports": {
                $0.sync?.reports.append(
                    ReportDTO(id: someone, postID: someone, postKind: "k", postBody: "b", postRemoved: false, authorName: "a", createdAt: nil))
            },
            "SyncState.events": { $0.sync?.events.append(event) },
            "SyncState.renamedEvents": { $0.sync?.renamedEvents["f"] = "g" },
            "SyncState.removedEvents": { $0.sync?.removedEvents.insert("f") },
            "SyncState.legacySongClientIDs": { $0.sync?.legacySongClientIDs = ["f": "g"] },
            "SyncState.legacySundayClientIDs": { $0.sync?.legacySundayClientIDs = ["f": "g"] },
            "SyncState.legacyEventsTried": { $0.sync?.legacyEventsTried = ["f"] },
            "SyncState.legacyEventsLeaving": { $0.sync?.legacyEventsLeaving = ["f": event] },
            "SyncState.legacySundaysLeaving": { s in
                if let service = s.currentRows.services?.first { s.sync?.legacySundaysLeaving = ["f": service] }
            },
        ]
    }

    private func storedFields(of value: Any) -> [String] { Mirror(reflecting: value).children.compactMap(\.label) }

    func testWritingAnyStoredFieldChangesAnAreaValue() throws {
        let base = seededState()
        let sync = try XCTUnwrap(base.sync, "the seed holds a sync row for the open group")
        let parkedGroup = try XCTUnwrap(base.groups.values.first, "the seed holds a group")
        let before = areas(base)
        let writers = writers()
        var known: Set<String> = []
        for (type, value) in [
            ("ChurchState", base as Any), ("GroupRows", base.currentRows as Any), ("ParkedGroup", parkedGroup as Any), ("SyncState", sync as Any),
        ] {
            for field in storedFields(of: value) {
                let name = "\(type).\(field)"
                known.insert(name)
                if holders.contains(name) { continue }
                guard let write = writers[name] else {
                    XCTFail("\(name) has no writer in this test: give it an area (`StoreAreas.swift`) and a writer")
                    continue
                }
                var changed = base
                write(&changed)
                XCTAssertNotEqual(areas(changed), before, "\(name) is written but no area value changed, so a write to it redraws no screen")
            }
        }
        XCTAssertEqual(Set(writers.keys).subtracting(known), [], "a writer names a field that no longer exists")
    }
}
