// the store (including the schedule)

import XCTest

@testable import PraiseLineup

/// Intent (PRE-9 piece 2, done when): "a practice tempo leaves the team tempo unchanged"; Mark ready and song settings are kept
/// on the device (PRD 6.1 C); Combine songs keeps credits from both songs (design MergeScreen).
@MainActor
final class ChurchStoreTests: XCTestCase {
    private func makeStore() -> (ChurchStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-store-\(UUID().uuidString)")
        return (ChurchStore(directory: dir), dir)
    }

    /// A song the group's leaders keep: not a starter song, not one person's own.
    private static let groupGroove = Song(
        id: "group-groove", title: "Group groove", artist: "Anna", key: "E", time: "4/4", bpm: 72,
        chordPro: "{start_of_verse: Verse 1}\n[E]Hold the [A]groove\n{end_of_verse}")

    func testPracticeTempoLeavesTheTeamTempoUnchanged() {
        let (store, dir) = makeStore()
        store.mutate { $0.customSongs.append(Self.groupGroove) }
        let id = Self.groupGroove.id
        store.update(id) { $0.practiceBpm = 60 }
        XCTAssertEqual(store.song(id)?.bpm, 72, "the team tempo is still 72")
        XCTAssertEqual(store.prefs(id).practiceBpm, 60)
        XCTAssertEqual(ChurchStore(directory: dir).prefs(id).practiceBpm, 60, "the practice tempo survives a relaunch")
        store.saveTeamTempo(70, for: id, from: .library)
        XCTAssertEqual(store.song(id)?.bpm, 70, "Save for team changes the team tempo")
        XCTAssertNil(store.prefs(id).practiceBpm, "and clears the personal one")
    }

    /// Intent (PLS-485, PLS-492 Team tempo, answer starter_tempo = hide): Save for team on a chart opened from the Library changes the song's own tempo,
    /// which the server takes from a leader only. It is for a leader, a Just me player and anyone on a song of their own; a member who changes the tempo
    /// there keeps it as their practice tempo; and a group's starter song offers none, since a leader's save would stay on their phone, as Edit chart
    /// already refuses starter songs. A chart opened from This Sunday offers the date's tempo while the song is still on the date.
    func testTempoTargetNamesWhereSaveForTeamWritesForEachPlaceAndRole() {
        let mine = Song(
            id: "own-groove", title: "Ruth's groove", artist: "Ruth Jansen", key: "E", time: "4/4", bpm: 96,
            chordPro: "{start_of_verse: Verse 1}\n[E]Hold the [A]groove\n{end_of_verse}", own: true)
        let (store, _) = makeStore()
        store.mutate {
            $0.customSongs.append(Self.groupGroove)
            $0.customSongs.append(mine)
        }
        let group = Self.groupGroove.id
        XCTAssertEqual(store.tempoTarget(for: group, from: .library), .groupSong, "the leader saves a group song's tempo for the team")
        XCTAssertEqual(store.tempoTarget(for: "grace", from: .library), .notOffered, "a starter song in a group is not offered, as Edit chart does")
        XCTAssertEqual(store.tempoTarget(for: mine.id, from: .library), .ownSong)
        XCTAssertEqual(store.tempoTarget(for: "grace", from: .thisSunday), .date, "grace is on This Sunday's lineup")
        XCTAssertEqual(store.tempoTarget(for: group, from: .thisSunday), .notOffered, "a song that left the date offers no date tempo")
        XCTAssertEqual(store.tempoTarget(for: "no-such-song", from: .library), .notOffered)

        store.saveTeamTempo(80, for: "grace", from: .library)
        XCTAssertEqual(store.song("grace")?.bpm, 72, "a starter song's team tempo is not written")
        XCTAssertNil(store.state.teamBpm["grace"], "and nothing stays on this phone that the button promised the team")

        store.setMe("Ruth Jansen")
        store.update(group) { $0.practiceBpm = 80 }
        XCTAssertEqual(store.tempoTarget(for: group, from: .library), .notOffered, "a member may not change a group song's own tempo")
        store.saveTeamTempo(80, for: group, from: .library)
        XCTAssertEqual(store.song(group)?.bpm, 72, "a member's save leaves the team tempo alone")
        XCTAssertEqual(store.prefs(group).practiceBpm, 80, "and keeps the tempo they set")
        XCTAssertEqual(store.tempoTarget(for: mine.id, from: .library), .ownSong, "a member changes the tempo of a song of their own")
        store.saveTeamTempo(100, for: mine.id, from: .library)
        XCTAssertEqual(store.song(mine.id)?.bpm, 100)
        XCTAssertEqual(store.tempoTarget(for: "grace", from: .thisSunday), .date, "a member saves the date's tempo")

        let (alone, _) = makeStore()
        alone.startJustMe(starterSongs: false)
        XCTAssertTrue(alone.tempoTarget(for: "grace", from: .library).isOffered, "a Just me player has no one else's tempo to keep")
    }

    func testReadyAndSongSettingsPersist() {
        let (store, dir) = makeStore()
        XCTAssertFalse(store.isReady("holy"))
        store.setReady(true, for: "holy")
        store.update("holy") {
            $0.key = "E"
            $0.capo = 2
            $0.lyricsOnly = true
            $0.showNotes = false
            $0.fit = false
            $0.size = 20
            $0.columns = 2
        }
        let again = ChurchStore(directory: dir)
        XCTAssertTrue(again.isReady("holy"))
        let p = again.prefs("holy")
        XCTAssertEqual(p.key, "E")
        XCTAssertEqual(p.capo, 2)
        XCTAssertEqual(p.lyricsOnly, true)
        XCTAssertFalse(p.showNotes)
        XCTAssertFalse(p.fit)
        XCTAssertEqual(p.size, 20)
        XCTAssertEqual(p.columns, 2)
        XCTAssertEqual(ChurchStore(directory: dir, reset: true).prefs("holy"), SongPrefs(), "-plResetStore starts clean")
    }

    /// Library fixes (PLS-492 combine-key): a mix is in one of the two songs' keys, never a key a changed song left behind.
    func testTheCombineKeyIsAlwaysOneOfTheTwoSongsKeys() {
        let (store, _) = makeStore()
        let grace = store.song("grace")!
        let well = store.song("well")!
        XCTAssertNotEqual(grace.key, well.key)
        XCTAssertEqual(ChurchStore.combineKey(well.key, first: grace, second: well), well.key)
        XCTAssertEqual(ChurchStore.combineKey(grace.key, first: grace, second: well), grace.key)
        XCTAssertEqual(ChurchStore.combineKey("F#", first: grace, second: well), grace.key, "a key neither song has goes to the first song's")
    }

    /// Library fixes (PLS-492 parked-song-edit): a song of a group that is not open is not edited from here; the open group's and own songs are.
    func testASongOfAGroupThatIsNotOpenIsParked() {
        let (store, _) = makeStore()
        store.seedTwoGroups()
        let church = store.groups.first { !$0.isOpen }!
        let parkedSong = Song(id: "parked-1", title: "Parked", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "{title: Parked}\n[G]Hi")
        store.mutate { $0.parked?[church.id.uuidString]?.songs = [parkedSong] }
        XCTAssertTrue(store.isParkedSong("parked-1"))
        XCTAssertNotNil(store.song("parked-1"))
        XCTAssertNil(store.state.song("parked-1"), "the open group's songs leave out a parked group's, so a group switch drops its pages")
        XCTAssertFalse(store.isParkedSong("grace"))
        XCTAssertFalse(store.isParkedSong("nobody"))
    }

    /// Library fixes (PLS-492 archive mark): Edit as text keeps a removed song's archived mark.
    func testEditAsTextKeepsTheArchivedMark() {
        let (store, _) = makeStore()
        var gone = store.song("grace")!
        gone.archived = true
        var draft = SongEditorDraft()
        draft.title = gone.title
        draft.key = gone.key
        draft.time = gone.time
        draft.bpm = gone.bpm
        draft.text = gone.chordPro
        XCTAssertEqual(draft.song(existing: gone, id: gone.id).archived, true)
    }

    func testCombinedSongKeepsCreditsAndMovesSectionsIntoOneKey() {
        let (store, _) = makeStore()
        let grace = store.song("grace")!
        let well = store.song("well")!
        let mix = ChurchStore.combined(
            name: "Amazing Grace with It Is Well chorus", first: grace, second: well,
            picks: [
                .init(songID: "grace", sectionIndex: 0), .init(songID: "well", sectionIndex: 1),
                .init(songID: "grace", sectionIndex: 1), .init(songID: "well", sectionIndex: 1),
            ], key: "G")
        XCTAssertTrue(mix.combined)
        XCTAssertEqual(mix.key, "G")
        XCTAssertEqual(mix.artist, "John Newton / Horatio Spafford")
        XCTAssertEqual(mix.credits.first, "Combined from Amazing Grace and It Is Well with My Soul")
        for credit in grace.credits + well.credits { XCTAssertTrue(mix.credits.contains(credit), "keeps \(credit)") }
        let sections = mix.chart.sections
        XCTAssertEqual(sections.map(\.label), ["Verse 1", "Chorus", "Verse 2", "Chorus"])
        XCTAssertEqual(sections[1].lines[0].chordPro, "It is [G]well [D]with my [G]soul,", "the chorus moved from C to G")
        XCTAssertEqual(sections[1].note, "build", "notes travel with their section")
        store.add(mix)
        XCTAssertEqual(store.songs.map(\.id), [mix.id], "the starter songs are hidden by default, so the library is the combined song")
        XCTAssertEqual(store.song(mix.id)?.title, mix.title)
    }

    /// Intent (PRE-9 piece 3, done when): "marking a song ready updates the ring on This Sunday"; who this person is, the leader's
    /// assignments, an added service and a dismissed announcement are kept on the device (assumption 8) and reset with the store.
    func testReadyCountAndScheduleChangesPersist() {
        let (store, dir) = makeStore()
        XCTAssertEqual(store.me.name, "Anna Visser")
        XCTAssertTrue(store.isLeader)
        XCTAssertEqual(store.lineup.map(\.id), SampleChurch.lineup)
        XCTAssertEqual(store.lineup.filter { store.isReady($0.id) }.count, 0)
        store.setReady(true, for: "holy")
        XCTAssertEqual(store.lineup.filter { store.isReady($0.id) }.count, 1, "the ring counts the song just marked ready")
        XCTAssertFalse(store.readyForSunday)
        for id in SampleChurch.lineup { store.setReady(true, for: id) }
        XCTAssertTrue(store.readyForSunday)
        XCTAssertTrue(store.isTeammateReady(store.me))

        let n15 = store.services[2]
        XCTAssertEqual(n15.openRoles(in: store.parts), 1)
        XCTAssertNil(n15.member(for: ServiceRole.bass.rawValue))
        store.assign(n15.assignments.merging([ServiceRole.bass.rawValue: "Sam Mulder"]) { $1 }, to: n15.id)
        store.setMe("Daniel Bakker")
        store.dismissAnnouncement()
        let added = store.addService()

        let again = ChurchStore(directory: dir)
        XCTAssertEqual(again.services[2].member(for: ServiceRole.bass.rawValue), "Sam Mulder")
        XCTAssertEqual(again.services[2].openRoles(in: again.parts), 0)
        XCTAssertEqual(again.me.name, "Daniel Bakker")
        XCTAssertFalse(again.isLeader)
        XCTAssertEqual(again.myRoles(in: again.thisSunday), [ServiceRole.keys.rawValue])
        XCTAssertFalse(again.showsAnnouncement)
        XCTAssertEqual(again.services.last?.id, added.id)
        XCTAssertEqual(again.services.count, SampleChurch.schedule.count + 1)
        XCTAssertEqual(Calendar.current.dateComponents([.day], from: SampleChurch.schedule.last!.date, to: added.date).day, 7, "the Sunday after the last one")
        XCTAssertEqual(added.openRoles(in: again.parts), ServiceRole.allCases.count)
        XCTAssertEqual(added.lineup, .none)

        again.unscheduleMeThisSunday()
        XCTAssertTrue(again.myRoles(in: again.thisSunday).isEmpty)
        XCTAssertEqual(again.nextServiceOfMine?.shortDate, "Sun 15 Nov", "Daniel is next on the 15th")

        let fresh = ChurchStore(directory: dir, reset: true)
        XCTAssertEqual(fresh.me.name, "Anna Visser")
        XCTAssertEqual(fresh.services.count, SampleChurch.schedule.count)
        XCTAssertTrue(fresh.showsAnnouncement)
        XCTAssertEqual(fresh.lineup.filter { fresh.isReady($0.id) }.count, 0)
    }

    // MARK: Closed announcements (kept by post id)

    private func syncedStore() -> (ChurchStore, URL) {
        let (store, dir) = makeStore()
        let church = ChurchDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: .leader, kind: .church)
        store.mutate {
            $0.account = AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true), church: church)
            $0.sync = SyncState(churchID: church.id)
            $0.team = TeamState()
        }
        return (store, dir)
    }

    /// Intent (PLS-529 change I): closing an announcement remembers that post, not its words, so a weekly reminder posted again shows.
    func testTheSameWordsPostedAgainShowOnThisSunday() {
        let (store, dir) = syncedStore()
        store.post(.announcement, body: "Rehearsal at 19:30.", at: Date(timeIntervalSince1970: 1_000), id: "a1")
        XCTAssertTrue(store.showsAnnouncement)
        store.dismissAnnouncement()
        XCTAssertFalse(store.showsAnnouncement)
        store.post(.announcement, body: "Rehearsal at 19:30.", at: Date(timeIntervalSince1970: 2_000), id: "a2")
        XCTAssertTrue(store.showsAnnouncement, "a new announcement with the same words is a new announcement")
    }

    /// Intent (PLS-529 change I): an announcement a person closed stays closed after a newer one is removed.
    func testARemovedNewerAnnouncementDoesNotBringBackAClosedOne() {
        let (store, dir) = syncedStore()
        store.post(.announcement, body: "Old news.", at: Date(timeIntervalSince1970: 1_000), id: "a1")
        store.dismissAnnouncement()
        store.post(.announcement, body: "Newer news.", at: Date(timeIntervalSince1970: 2_000), id: "a2")
        store.dismissAnnouncement()
        store.remove("a2")
        XCTAssertFalse(store.showsAnnouncement, "the older one was closed before")
        XCTAssertEqual(ChurchStore(directory: dir).team.closedAnnouncements, ["a1", "a2"], "and it is kept across a launch")
    }

    /// Intent (PLS-529 change I): the send renames a post, and its closed mark goes with the new id.
    func testARenamedPostStaysClosed() {
        let (store, dir) = syncedStore()
        store.post(.announcement, body: "Soundcheck at 9.", id: "local-1")
        store.dismissAnnouncement()
        let server = UUID().uuidString
        store.renamePost("local-1", to: server)
        XCTAssertFalse(store.showsAnnouncement)
        XCTAssertEqual(store.team.closedAnnouncements, [server])
    }

    /// Intent (PLS-529 change I): a banner closed before this change, saved as words, stays closed once, then the words go.
    func testWordsClosedBeforeBecomeAnIdOnce() throws {
        let (store, dir) = syncedStore()
        store.post(.announcement, body: "Rehearsal at 19:30.", at: Date(timeIntervalSince1970: 1_000), id: "a1")
        store.mutate { $0.dismissedAnnouncement = "Rehearsal at 19:30." }
        let again = ChurchStore(directory: dir)
        XCTAssertFalse(again.showsAnnouncement)
        XCTAssertNil(again.state.dismissedAnnouncement)
        again.post(.announcement, body: "Rehearsal at 19:30.", at: Date(timeIntervalSince1970: 2_000), id: "a2")
        XCTAssertTrue(again.showsAnnouncement)
    }

    /// Intent (PLS-529 change I): a feed saved before this change has no closed set and still reads.
    func testAFeedSavedBeforeReadsWithNoClosedAnnouncements() throws {
        let old = #"{"posts":[],"reported":["r"],"removed":[],"blocked":[]}"#
        let team = try JSONDecoder().decode(TeamState.self, from: Data(old.utf8))
        XCTAssertEqual(team.reported, ["r"])
        XCTAssertTrue(team.closedAnnouncements.isEmpty)
    }

    /// Intent (PLS-529 change I): a session ends and the same person signs in again to the church: the closed announcement stays closed.
    func testAClosedAnnouncementSurvivesASessionEndingAndASignInAgain() {
        let (store, _) = syncedStore()
        let account = store.state.account!
        store.post(.announcement, body: "Soundcheck at 9.", id: UUID().uuidString)
        store.dismissAnnouncement()
        XCTAssertFalse(store.showsAnnouncement)
        store.endSession()
        store.setAccount(account)
        XCTAssertFalse(store.showsAnnouncement, "the feed came back with the group, and the closed mark with it")
    }
}
