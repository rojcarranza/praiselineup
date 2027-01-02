// Which stored fields of the church's state are copied into an area: a field no area copies is observed by nobody, so a write to it redraws no screen.

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-1102, the captain's choice "Add a unit test that writes each field and expects a redraw"): every stored field of `SavedState`,
/// `GroupRows`, `ParkedGroup` and `SyncState` is written through a writer this test owns, and the area values built from the state must change.
/// A field with no writer fails by name, so a field added later is given an area, or an entry here, before it merges. The state is the
/// two-group seed (`seedTwoGroups`); the values written are ones it does not hold.
@MainActor
final class StoreAreaFieldsTests: XCTestCase {
    private typealias Write = (inout SavedState) -> Void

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
    private var event: GroupEvent { GroupEvent(id: "f-event", title: "t", startsAt: day, endsAt: nil, place: "p", note: "n") }

    private func seededState() -> SavedState {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        return store.state
    }

    /// Every area's value, as the store builds them in `refreshAreas`.
    private func areas(_ s: SavedState) -> [Snapshot] {
        [
            Snapshot(SongsArea(s)), Snapshot(LineupsArea(s)), Snapshot(GroupsArea(s)), Snapshot(InkNotesArea(s)), Snapshot(PracticeArea(s)),
            Snapshot(PrefsArea(s)), Snapshot(SyncBookkeepingArea(s)), Snapshot(SyncQueueArea(s)),
        ]
    }

    /// Fields that hold other fields: the rows of every group (`GroupRows`, `ParkedGroup.rows`), which this test writes one by one, the
    /// length of one `inGroup` call, and who the file says the phone holds (`HeldMarks`), which the store writes as it saves and no screen shows.
    private let holders: Set<String> = [
        "SavedState.groups", "SavedState.looseRows", "SavedState.focus", "SavedState.marks", "ParkedGroup.rows", "GroupRows.sync",
    ]

    private func writers() -> [String: Write] {
        let song = song
        let day = day
        let someone = someone
        let layer = layer
        let note = note
        let event = event
        func parked(_ s: inout SavedState, _ change: (inout ParkedGroup) -> Void) {
            if let key = s.groups.keys.sorted().first { change(&s.groups[key]!) }
        }
        return [
            "SavedState.ownSongs": { $0.ownSongs.append(song) },
            "SavedState.deletedOwnSongs": { $0.deletedOwnSongs["f"] = day },
            "SavedState.prefs": { $0.prefs["f"] = SongPrefs() },
            "SavedState.ready": { $0.ready = ($0.ready ?? []).union(["f"]) },
            "SavedState.memberName": { $0.memberName = "F" },
            "SavedState.revisions": { $0.revisions = ["f": []] },
            "SavedState.person": { $0.person?.user.displayName += "x" },
            "SavedState.sessionState": { $0.move(.ended) },
            "SavedState.justMe": { $0.justMe.toggle() },
            "SavedState.plus": { $0.plus = !($0.plus ?? false) },
            "SavedState.setlist": { $0.setlist = PersonalSetlist(name: "f", songIDs: ["a"]) },
            "SavedState.showStarterSongs": { $0.showStarterSongs = !($0.showStarterSongs ?? false) },
            "SavedState.songbookPicks": { $0.songbookPicks.append("f") },
            "SavedState.libraryName": { $0.libraryName = "F" },
            "SavedState.libraryNameHintSeen": { $0.libraryNameHintSeen.toggle() },
            "SavedState.libraryLooks": { $0.libraryLooks.pick(GroupLook(icon: .dove, color: .gray), for: .mine, by: someone) },
            "SavedState.guide": { $0.guide.hidden = !($0.guide.hidden ?? false) },
            "SavedState.groupGuide": { $0.groupGuide["f"] = GettingStartedState() },
            "SavedState.starterSongsUnsent": { $0.starterSongsUnsent = !($0.starterSongsUnsent ?? false) },
            "SavedState.starterSongsOwner": { $0.starterSongsOwner = someone },
            "SavedState.openGroupID": { s in
                let open = s.openGroupID
                s.openGroup(s.groups.keys.compactMap { UUID(uuidString: $0) }.first { $0 != open })
            },
            "SavedState.myAway": { $0.myAway.unread = !($0.myAway.unread ?? false) },
            "SavedState.unsent": { $0.unsent.handle(.awayCounted(from: [])) },
            "SavedState.starterPrefsUnsent": { $0.starterPrefsUnsent = UnsentStarterPrefs(userID: someone, songs: ["f"]) },
            "SavedState.localParts": { $0.localParts = ["F"] },
            "SavedState.ink": { $0.ink["f"] = [layer] },
            "SavedState.lineNotes": { $0.lineNotes["f"] = [note] },
            "SavedState.membersByAccount": { $0.membersByAccount = !($0.membersByAccount ?? false) },
            "SavedState.heldSettingsCounted": { $0.heldSettingsCounted.toggle() },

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
            "ParkedGroup.dates": { s in parked(&s) { $0.dates.append(GroupDateSummary(id: "f", groupID: someone, date: day)) } },
            "ParkedGroup.owner": { s in parked(&s) { $0.owner = someone } },

            "SyncState.churchID": { $0.sync?.churchID = someone },
            "SyncState.since": { $0.sync?.since = day },
            "SyncState.lastSyncedAt": { $0.sync?.lastSyncedAt = day },
            "SyncState.outbox": { $0.sync?.move(.enqueue(.song("f"))) },
            "SyncState.unanswered": { $0.sync?.unanswered(.sending(UnansweredSave(op: .parts, method: .put, path: "f", body: nil))) },
            "SyncState.songVersions": { $0.sync?.songVersions["f"] = 1 },
            "SyncState.unheardSongSaves": { $0.sync?.songSent(SongBody(title: "f", copyright: "c", chordpro: "[C]f", key: "C"), for: "f") },
            "SyncState.unsentDateWords": { $0.sync?.dateEdited([.link], for: "f") },
            "SyncState.unsentEventWords": { $0.sync?.eventEdited([.place], for: "f") },
            "SyncState.fewestSets": { $0.sync?.setsRemoved(leaving: 1, for: "f") },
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
            "SyncState.dateList": { $0.sync?.dateList(.asked) },
            "SyncState.eventsRead": { $0.sync?.eventsRead.toggle() },
            "SyncState.removedSongsRead": { $0.sync?.removedSongsRead.toggle() },
            "SyncState.plannedValuesRead": { $0.sync?.plannedValuesRead.toggle() },
            "SyncState.keyNameShifts": { $0.sync?.keyNameShifts["f"] = 7 },
            "SyncState.keysSentUnread": { $0.sync?.keysSentUnread.insert("f") },
            "SyncState.unsent": { $0.sync?.unsent.handle(.partsCounted(from: ["f"])) },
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
            ("SavedState", base as Any), ("GroupRows", base.currentRows as Any), ("ParkedGroup", parkedGroup as Any), ("SyncState", sync as Any),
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
