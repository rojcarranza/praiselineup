import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-12, PRD L "Several groups, one Home, joining and leaving"): one person in any number of groups; the app keeps each
/// group's songs, dates and feed apart; Home lists every group's dates soonest first; Add song asks where the song goes; leaving
/// keeps your own songs and takes the group's songs, dates and feed off the device. The server is replaced by canned answers in the shape
/// of the real one (a person already in New Life Church joins The Wanderers with a code, PRD journey 12).
@MainActor
final class GroupsTests: XCTestCase {
    private var dir: URL!
    private let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let churchID = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"
    private let bandID = "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"
    private let churchTeam = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let bandTeam = "7E0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let sunday = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    private var user: String { #"{"ageConfirmed16":true,"displayName":"Ruth Jansen","id":"\#(userID)"}"# }
    private var church: String { #"{"name":"New Life Church","id":"\#(churchID)","role":"member","country":"NL","kind":"church"}"# }
    private var band: String { #"{"name":"The Wanderers","id":"\#(bandID)","role":"member","country":"","kind":"band"}"# }

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-groups-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func model() -> (AccountModel, Store) {
        let store = Store(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store)
    }

    private func stubChurch(_ id: String, team: String, name: String, part: String, others: String = "") {
        StubServer.routes["GET churches/\(id)/members"] = (
            200, #"[{"teamIDs":["\#(team)"],"role":"member","displayName":"Ruth Jansen","userID":"\#(userID)","part":"\#(part)"}\#(others)]"#
        )
        StubServer.routes["GET churches/\(id)/teams"] = (200, #"[{"name":"\#(name)","archived":false,"memberIDs":["\#(userID)"],"id":"\#(team)"}]"#)
    }

    /// Ruth is in New Life Church, signed in; then she joins The Wanderers with a code.
    private func twoGroups() async throws -> (AccountModel, Store) {
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[\(church)]")
        stubChurch(churchID, team: churchTeam, name: "Sunday band", part: "Drums")
        stubChurch(
            bandID, team: bandTeam, name: "The Wanderers", part: "Drums",
            others:
                #",{"teamIDs":["\#(bandTeam)"],"role":"church_admin","displayName":"Sam Mulder","userID":"5A5A5A5A-4019-42AF-B2B2-5CA463ED2D9A","part":"Guitar"}"#
        )
        let (account, store) = model()
        await account.signInForTest(id: "ruth", name: "Ruth Jansen")
        XCTAssertEqual(store.groups.count, 1)
        // A song New Life's leader added, so the two groups' libraries differ.
        store.mutate {
            $0.customSongs.append(
                Song(
                    id: "11111111-1111-1111-1111-111111111111", title: "Great Is Thy Faithfulness", artist: "Chisholm", key: "D", time: "4/4", bpm: 72,
                    chordPro: "[D]Great is Thy [G]faithfulness"))
            $0.sync?.songVersions["11111111-1111-1111-1111-111111111111"] = 1
        }
        StubServer.routes["POST invites/K7Q4MD/accept"] = (200, band)
        StubServer.routes["GET churches"] = (200, "[\(church),\(band)]")
        let joined = await account.join(code: "K7Q-4MD")
        XCTAssertTrue(joined, account.failure ?? "")
        return (account, store)
    }

    /// Intent (PLS-492 change 15, answer member_song = own-song; PRD Q15: leaders and church admins add, members ask): a member's Add song in a
    /// one-group Library makes a song of their own, which is never queued for the server and stays through Sign out, keep my songs.
    func testAMembersAddSongInOneGroupIsTheirOwnSongAndIsNotSent() async throws {
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[\(church)]")
        stubChurch(churchID, team: churchTeam, name: "Sunday band", part: "Drums")
        let (account, store) = model()
        await account.signInForTest(id: "ruth", name: "Ruth Jansen")
        XCTAssertEqual(store.groups.count, 1)
        XCTAssertFalse(store.isLeader)
        let id = "22222222-2222-2222-2222-222222222222"
        XCTAssertTrue(store.add(Song(id: id, title: "My Song", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Mine")))
        XCTAssertEqual(store.state.customSongs.first { $0.id == id }?.own, true)
        XCTAssertFalse(store.outbox.contains(.song(id)))
        store.dropGroups()
        XCTAssertNotNil(store.state.customSongs.first { $0.id == id })
    }

    /// Intent (Plus, built and switched off, PRD 9: with the payment switch on, own songs past 30 need Plus, in a group or not): a one-group
    /// member's new song is their own, so Add song offers Plus at 30 of 30, the same check `add` makes, instead of opening an editor whose save
    /// is then dropped.
    func testAOneGroupMembersThirtyFirstOwnSongGetsThePlusOfferFromAddSong() async throws {
        Payments.enabled = true  // the 30-song limit exists only while payment is on (PLS-320)
        defer { Payments.enabled = false }
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[\(church)]")
        stubChurch(churchID, team: churchTeam, name: "Sunday band", part: "Drums")
        let (account, store) = model()
        await account.signInForTest(id: "ruth", name: "Ruth Jansen")
        XCTAssertFalse(store.isLeader)
        XCTAssertTrue(store.newSongIsMine)
        for n in 1...30 { XCTAssertTrue(store.add(Song(id: "m\(n)", title: "Mine \(n)", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La"))) }
        XCTAssertEqual(store.ownSongCount, 30)
        XCTAssertFalse(store.canAddNewSong, "Add song offers Plus")
        XCTAssertFalse(store.add(Song(id: "m31", title: "Mine 31", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")))
    }

    /// Intent (issue #1268, the owner's choice: "Home for everyone" and "Groups for everyone"): the tabs have one name each, whatever groups a
    /// person is in, while the values that launch routes and usage counts keep stay as they were.
    func testTheTabsHaveOneNameForEveryoneAndKeepTheirSavedValues() {
        XCTAssertEqual(AppSection.tabs.map(\.title), ["Home", "Library", "Tools", "Groups"])
        XCTAssertEqual(AppSection.tabs.map(\.rawValue), ["sunday", "library", "tools", "team"])
        XCTAssertEqual(AppSection.lineup.icon, "house")
    }

    func testJoiningASecondGroupKeepsTheFirst() async throws {
        let (_, store) = try await twoGroups()
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life Church", "The Wanderers"])
        XCTAssertEqual(store.churchName, "The Wanderers", "the group just joined is the open one")
        XCTAssertEqual(store.kind, .band)
        XCTAssertEqual(store.groups.map(\.summary), ["Church · 1 person · drums", "Band · 2 people · drums"])
    }

    func testNothingFromOneGroupShowsInTheOther() async throws {
        let (_, store) = try await twoGroups()
        let songID = "11111111-1111-1111-1111-111111111111"
        XCTAssertNil(store.state.customSongs.first { $0.id == songID }, "New Life's song is not in The Wanderers' open songs")
        XCTAssertEqual(store.post(.post, body: "New intro for Rising Sun").author, "Ruth Jansen")
        XCTAssertEqual(store.feed().count, 1)
        store.open(group: UUID(uuidString: churchID)!)
        XCTAssertEqual(store.churchName, "New Life Church")
        XCTAssertNotNil(store.state.customSongs.first { $0.id == songID })
        XCTAssertTrue(store.feed().isEmpty, "the band's note is not in the church feed")
        XCTAssertEqual(store.state.sync?.churchID.uuidString, churchID)
        store.open(group: UUID(uuidString: bandID)!)
        XCTAssertEqual(store.feed().map(\.body), ["New intro for Rising Sun"])
        XCTAssertNil(store.state.customSongs.first { $0.id == songID })
    }

    /// Intent (PLS-331): a day-before reminder names the songs of whichever group its date is in, the open one or a parked one; signed
    /// out, the phone keeps none of the groups' song titles.
    func testTheReminderKnowsTheSongsOfEveryGroupAndNoneOnceSignedOut() async throws {
        let (account, store) = try await twoGroups()
        store.mutate {
            $0.customSongs.append(
                Song(id: "22222222-2222-2222-2222-222222222222", title: "Rising Sun", artist: "", key: "E", time: "4/4", bpm: 120, chordPro: "[E]Rise"))
        }
        let titles = ReminderSongsFile.make(from: store).titles
        XCTAssertEqual(titles["22222222-2222-2222-2222-222222222222"], "Rising Sun", "The Wanderers' song, the open group")
        XCTAssertEqual(titles["11111111-1111-1111-1111-111111111111"], "Great Is Thy Faithfulness", "New Life's song, a parked group")
        account.signOut()
        XCTAssertEqual(ReminderSongsFile.make(from: store).titles, [:])
    }

    /// Intent (PLS-400 candidate 7): Add my services to Calendar wants every group's services, a parked group's from the dates sync keeps
    /// fresh for it, so a date removed or moved in the parked group changes its event instead of leaving a stale one.
    func testCalendarWantsTheOpenGroupsServicesAndTheParkedGroupsFreshDates() async throws {
        let (_, store) = try await twoGroups()
        let now = Date()
        let day = { (n: Double) in now.addingTimeInterval(n * 86_400) }
        let church = UUID(uuidString: churchID)!
        let me = store.me.key
        store.mutate {
            $0.services = [GroupDate(id: "gig-1", date: day(11), assignments: ["Drums": me])]
            $0.parked[self.churchID]?.dates = [
                GroupDateSummary(id: sunday, groupID: church, date: day(5), myPart: "Drums", myParts: ["Drums", "Keys"]),
                GroupDateSummary(id: "sun-2", groupID: church, date: day(12), myPart: nil),
            ]
        }
        func wanted() -> [CalendarEntry] {
            store.calendarGroups.flatMap { CalendarPlan.entries(services: $0.services, me: store.me.key, team: $0.team, now: now).values }.sorted {
                $0.start < $1.start
            }
        }
        XCTAssertEqual(
            wanted().map(\.title), ["Sunday band · Keys, Drums", "The Wanderers · Drums"],
            "both groups, the parked one from its dates, none for a date without a part")
        // The leader moves the parked group's date and takes the person off it: the sync answer replaces its dates.
        store.applyParkedDates([readDate(serverDate(sunday, team: churchTeam, at: day(6)))], to: church)
        XCTAssertEqual(wanted().map(\.title), ["The Wanderers · Drums"], "the parked group's stale snapshot is not used once it has fresh dates")
    }

    /// A group parked before sync listed its dates still counts for Calendar, and a sync answer with no dates takes its events away.
    func testParkingSeedsTheGroupsDatesAndAnEmptySyncAnswerRemovesThem() async throws {
        let (_, store) = try await twoGroups()
        let church = UUID(uuidString: churchID)!
        let now = Date()
        store.open(group: church)
        let me = store.me.key
        store.mutate { $0.services = [GroupDate(id: self.sunday, date: now.addingTimeInterval(5 * 86_400), assignments: ["Drums": me])] }
        store.open(group: UUID(uuidString: bandID)!)
        XCTAssertEqual(store.state.parked[churchID]?.dates.map(\.id), [sunday], "seeded from the schedule it held when parked")
        func wanted() -> [String] {
            store.calendarGroups.flatMap { CalendarPlan.entries(services: $0.services, me: store.me.key, team: $0.team, now: now).values.map(\.title) }
        }
        XCTAssertEqual(wanted(), ["Sunday band · Drums"])
        store.applyParkedDates([], to: church)
        XCTAssertEqual(wanted(), [], "every date deleted on the server: the event goes, no stale snapshot")
    }

    func testLineupListsEveryGroupsComingDatesSoonestFirstEachTaggedWithItsKind() async throws {
        let (_, store) = try await twoGroups()
        let now = Date(timeIntervalSince1970: 1_793_000_000)  // 26 Oct 2026
        let day = { (n: Double) in now.addingTimeInterval(n * 86_400) }
        let me = store.me.key
        store.mutate {
            $0.services = [GroupDate(id: "gig-1", date: day(11), assignments: ["Drums": me]), GroupDate(id: "gig-0", date: day(3))]
            $0.parked[self.churchID]?.dates = [
                GroupDateSummary(id: "sun-1", groupID: UUID(uuidString: self.churchID)!, date: day(5), myPart: nil),
                GroupDateSummary(id: "old", groupID: UUID(uuidString: self.churchID)!, date: day(-9), myPart: nil),
            ]
        }
        let dates = store.lineupDates(now: now)
        XCTAssertEqual(dates.map(\.date.id), ["gig-0", "sun-1", "gig-1"], "soonest first across both groups; a past date is not listed")
        XCTAssertEqual(dates.map(\.kindTag), ["Band", "Church", "Band"])
        XCTAssertEqual(dates.last?.subtitle, "The Wanderers · you: drums")
    }

    /// Intent (the captain: "see the last 2 sundays line up"): Home's Earlier list shows each group's last two dates before today, newest
    /// first across the groups; today's date and a group's older dates are left out of it, and "All earlier dates" holds them all.
    func testEarlierListsEachGroupsLastTwoDatesBeforeTodayNewestFirst() async throws {
        let (_, store) = try await twoGroups()
        let now = Date(timeIntervalSince1970: 1_793_000_000 + 3 * 3_600)  // 26 Oct 2026, after midnight
        let day = { (n: Double) in now.addingTimeInterval(n * 86_400) }
        let church = UUID(uuidString: churchID)!
        store.mutate {
            $0.services = [
                GroupDate(id: "gig-a", date: day(-2)), GroupDate(id: "gig-b", date: day(-9), kind: .rehearsal), GroupDate(id: "gig-c", date: day(-16)),
                GroupDate(id: "gig-now", date: Calendar.current.startOfDay(for: now).addingTimeInterval(3_600)), GroupDate(id: "gig-next", date: day(4)),
            ]
            $0.parked[self.churchID]?.dates = [
                GroupDateSummary(id: "sun-3", groupID: church, date: day(-23), myPart: nil, songs: 1),
                GroupDateSummary(id: "sun-2", groupID: church, date: day(-9), myPart: "Drums", songs: 5),
                GroupDateSummary(id: "sun-1", groupID: church, date: day(-3), myPart: nil, songs: 1),
                GroupDateSummary(id: "sun-next", groupID: church, date: day(5), myPart: nil),
            ]
        }
        let last2 = store.earlierDates(perGroup: 2, now: now)
        XCTAssertEqual(last2.map(\.date.id), ["gig-a", "sun-1", "sun-2", "gig-b"], "newest first, two per group, today and coming dates left out")
        XCTAssertEqual(
            store.earlierDates(now: now).map(\.date.id), ["gig-a", "sun-1", "sun-2", "gig-b", "gig-c", "sun-3"], "every earlier date of every group")
        XCTAssertEqual(last2[2].earlierSubtitle, "New Life Church · 5 songs · you: drums")
        XCTAssertEqual(last2[1].earlierSubtitle, "New Life Church · 1 song")
        XCTAssertEqual(store.lineupDates(now: now).map(\.date.id), ["gig-now", "gig-next", "sun-next"], "Coming up is unchanged")
    }

    func testEarlierMonthsCarryTheYearOnlyForAnotherYear() async throws {
        let (_, store) = try await twoGroups()
        let calendar = Calendar.current
        let thisYear = calendar.component(.year, from: .now)
        let church = UUID(uuidString: churchID)!
        func date(_ year: Int, _ month: Int, _ day: Int) -> Date { calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 10))! }
        store.mutate {
            $0.parked[self.churchID]?.dates = [
                GroupDateSummary(id: "a", groupID: church, date: date(thisYear, 3, 8), myPart: nil),
                GroupDateSummary(id: "b", groupID: church, date: date(thisYear, 3, 1), myPart: nil),
                GroupDateSummary(id: "c", groupID: church, date: date(thisYear - 1, 12, 7), myPart: nil),
            ]
        }
        let months = EarlierDatesScreen.months(store.earlierDates(now: date(thisYear, 4, 1)), thisYear: thisYear)
        XCTAssertEqual(months.map { $0.dates.map(\.date.id) }, [["a", "b"], ["c"]])
        XCTAssertFalse(months[0].title.contains("\(thisYear)"))
        XCTAssertTrue(months[1].title.contains("\(thisYear - 1)"))
    }

    /// Intent (PRD 7.3 screen 27: the card names the date's kind and shows my practice progress; today every band date says Gig):
    /// a rehearsal is named Rehearsal, a church service Sunday service, and an open group's progress counts its ready songs.
    func testLineupNamesEachDatesKindAndCountsMyReadySongs() async throws {
        let (_, store) = try await twoGroups()
        let now = Date(timeIntervalSince1970: 1_793_000_000)
        let day = { (n: Double) in now.addingTimeInterval(n * 86_400) }
        store.mutate {
            $0.services = [GroupDate(id: "reh-0", date: day(3), kind: .rehearsal)]
            $0.parked[self.churchID]?.dates = [
                GroupDateSummary(id: "sun-1", groupID: UUID(uuidString: self.churchID)!, date: day(5), myPart: nil, songs: 4, ready: 9)
            ]
        }
        let dates = store.lineupDates(now: now)
        XCTAssertEqual(dates.map(\.title), ["Rehearsal", "Sunday service"])
        XCTAssertEqual(dates.map(\.kind), [.rehearsal, .service])
        XCTAssertNil(dates[0].progress, "an empty setlist has no progress")
        XCTAssertEqual(dates[1].progress?.ready, 4, "ready never counts past the setlist")
        XCTAssertEqual(dates[1].progress?.songs, 4)
    }

    /// Intent (bug: GroupsUITests' test of both groups' dates failed on every Friday and Saturday, because the seed put the gig after that week's Sunday;
    /// PRD journey 12: "Home shows Friday's gig above Sunday's service"): the two-group state the UI tests and pictures launch with
    /// (`-plState groups=2`) lists the band's Friday gig first and New Life's Sunday service second, whatever day it is today.
    func testTheTwoGroupSeedListsFridaysGigAboveSundaysServiceOnEveryDayOfTheWeek() {
        let calendar = Calendar.current
        let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2))!
        for offset in 0..<7 {
            for hour in [8, 23] {
                let now = calendar.date(byAdding: DateComponents(day: offset, hour: hour), to: monday)!
                let today = "\(calendar.weekdaySymbols[calendar.component(.weekday, from: now) - 1]) \(hour):00"
                let store = Store(directory: dir.appendingPathComponent("\(offset)-\(hour)", isDirectory: true))
                store.seedTwoGroups(now: now)
                let dates = store.lineupDates(now: now)
                XCTAssertEqual(dates.count, 5, "three Wanderers dates and two New Life Sundays, \(today)")
                XCTAssertEqual(dates.prefix(2).map(\.date.id), ["gig-1", "sun-1"], "the gig comes before Sunday, \(today)")
                XCTAssertEqual(dates.prefix(2).map(\.kindTag), ["Band", "Church"], today)
                XCTAssertEqual(dates.prefix(2).map { calendar.component(.weekday, from: $0.date.date) }, [6, 1], "a Friday, then a Sunday, \(today)")
            }
        }
    }

    func testTheServersDatesForAGroupThatIsNotOpenReachLineup() async throws {
        let (account, store) = try await twoGroups()
        let sunday = "2099-11-08T10:00:00Z"
        StubServer.routes["GET churches/\(churchID)/sundays"] = (
            200,
            #"[{"id":"D1D1D1D1-4019-42AF-B2B2-5CA463ED2D9A","teamID":"\#(churchTeam)","serviceAt":"\#(sunday)","title":"","notes":"","scriptNote":"","songs":[],"roles":[{"userID":"\#(userID)","roleName":"Drums"}]}]"#
        )
        await account.refreshGroups()
        let dates = store.lineupDates()
        XCTAssertEqual(dates.map(\.group.church.name), ["New Life Church"])
        XCTAssertEqual(dates.first?.date.myPart, "Drums")
    }

    /// Intent (PLS-350): a tapped "Schedule changed" or "A post was reported" push opens the group it is about, found by the date it names
    /// or else by its team, even when that group is not the open one.
    func testATappedPushFindsTheGroupThatHoldsItsDateOrItsTeam() async throws {
        let (account, store) = try await twoGroups()
        let sunday = "D1D1D1D1-4019-42AF-B2B2-5CA463ED2D9A"
        StubServer.routes["GET churches/\(churchID)/sundays"] = (
            200,
            #"[{"id":"\#(sunday)","teamID":"\#(churchTeam)","serviceAt":"2099-11-08T10:00:00Z","title":"","notes":"","scriptNote":"","songs":[],"roles":[{"userID":"\#(userID)","roleName":"Drums"}]}]"#
        )
        await account.refreshGroups()
        XCTAssertEqual(store.churchName, "The Wanderers", "New Life Church is not the open group")

        // The server's payload, as its JSON encoder writes it; no team of this person's is named, so the date alone finds the group.
        let moved = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(#"{"kind":"moved","teamID":"5E5E5E5E-C4FA-45E4-A5F3-32083E14130E","sundayID":"\#(sunday)"}"#.utf8))
                as? [AnyHashable: Any])
        let date = PushDestination(userInfo: moved)
        XCTAssertEqual(store.group(holdingDate: date.date, team: date.team), UUID(uuidString: churchID))
        XCTAssertEqual(store.group(holdingDate: nil, team: UUID(uuidString: churchTeam)), UUID(uuidString: churchID), "a report names only its team")
        XCTAssertEqual(store.group(holdingDate: nil, team: UUID(uuidString: bandTeam)), UUID(uuidString: bandID), "the open group's team")
        XCTAssertNil(store.group(holdingDate: "5E5E5E5E-4019-42AF-B2B2-5CA463ED2D9A", team: UUID()), "nothing of this person's")
    }

    func testLeavingAKeepsYourOwnSongsAndTakesTheGroupAway() async throws {
        let (account, store) = try await twoGroups()
        store.addTarget = .mine
        XCTAssertTrue(store.add(Song(id: "mine-1", title: "Wayfaring Stranger", artist: "Trad", key: "Em", time: "4/4", bpm: 72, chordPro: "[Em]I'm a poor")))
        XCTAssertEqual(store.song("mine-1")?.own, true)
        StubServer.routes["POST churches/\(bandID)/leave"] = (204, "")
        StubServer.routes["GET churches"] = (200, "[\(church)]")
        let left = await account.leaveChurch()
        XCTAssertTrue(left, account.failure ?? "")
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life Church"])
        XCTAssertEqual(store.churchName, "New Life Church", "the other group opens")
        XCTAssertFalse(store.hasSeveralGroups)
        XCTAssertEqual(store.song("mine-1")?.title, "Wayfaring Stranger")
        XCTAssertNotNil(store.song("11111111-1111-1111-1111-111111111111"), "New Life's songs came back")
        XCTAssertTrue(store.feed().isEmpty, "the band's feed is gone from this device")
    }

    /// Leaves the open group; the server then lists `rest`.
    private func leave(_ id: String, rest: [String], _ account: AccountModel) async {
        StubServer.routes["POST churches/\(id)/leave"] = (204, "")
        StubServer.routes["GET churches"] = (200, "[\(rest.joined(separator: ","))]")
        let left = await account.leaveChurch(UUID(uuidString: id)!)
        XCTAssertTrue(left, account.failure ?? "")
    }
    private func leadBoth(_ store: Store) {
        store.mutate {
            $0.account?.church?.role = .leader
            $0.parked[churchID]?.church.role = .leader
        }
    }
    private let shenandoah = Song(
        id: "shenandoah", title: "Shenandoah", artist: "Trad", key: "D", time: "4/4", bpm: 72, chordPro: "[D]Oh Shenandoah")

    /// Intent (docs/ARCHITECTURE.md rule R30, "Leaving a group keeps every song of your own"): Mine was picked while there were two groups, and one
    /// was left before Save. The song went to the group that was left over, and off the phone with it.
    func testASongPickedForMineStaysMineWhenAGroupIsLeftBeforeSave() async throws {
        let (account, store) = try await twoGroups()
        leadBoth(store)
        store.addTarget = .mine
        let picked = store.addTarget
        await leave(bandID, rest: [church], account)
        XCTAssertTrue(store.add(shenandoah, to: picked))
        XCTAssertEqual(store.song("shenandoah")?.own, true)
        XCTAssertFalse(store.outbox.contains(.song("shenandoah")), "the group's server never hears of it")
        await leave(churchID, rest: [], account)
        XCTAssertEqual(store.song("shenandoah")?.chordPro, "[D]Oh Shenandoah")
    }

    /// Intent (R30): the group picked for a song was left before Save. The song is the person's own, never another group's.
    func testASongPickedForAGroupThatWasLeftBecomesMine() async throws {
        let (account, store) = try await twoGroups()
        leadBoth(store)
        await leave(bandID, rest: [church], account)
        XCTAssertTrue(store.add(shenandoah, to: .group(UUID(uuidString: bandID)!)))
        XCTAssertEqual(store.song("shenandoah")?.own, true)
        XCTAssertFalse(store.outbox.contains(.song("shenandoah")))
    }

    /// Intent (R30; PRD screen 10, "with two or more groups first asks Add to"): a leader of one group is not asked, and the song is the group's;
    /// the plus inside the library Mine is a pick, and the song is theirs.
    func testALeaderOfOneGroupAddsToItUnlessTheyPickMine() async throws {
        let (account, store) = try await twoGroups()
        leadBoth(store)
        await leave(bandID, rest: [church], account)
        store.addPick = nil
        XCTAssertEqual(store.addTarget, .group(UUID(uuidString: churchID)!))
        XCTAssertEqual(store.newSongGroup, UUID(uuidString: churchID))
        XCTAssertTrue(store.add(shenandoah))
        XCTAssertNil(store.song("shenandoah")?.own)
        XCTAssertTrue(store.outbox.contains(.song("shenandoah")))
        store.addTarget = .mine
        XCTAssertNil(store.newSongGroup, "the Songbook picks on that sheet are the person's own too")
        XCTAssertTrue(store.add(Song(id: "own", title: "Own", artist: "Ruth", key: "D", time: "4/4", bpm: 72, chordPro: "[D]Own")))
        XCTAssertEqual(store.song("own")?.own, true)
    }

    /// Intent (R30): with no group left a new song is the person's own, so the next group they join does not take it.
    func testASongSavedWithNoGroupLeftIsNotTakenByTheNextGroup() async throws {
        let (account, store) = try await twoGroups()
        await leave(bandID, rest: [church], account)
        await leave(churchID, rest: [], account)
        XCTAssertTrue(store.add(shenandoah))
        StubServer.routes["GET churches"] = (200, "[\(band)]")
        let joined = await account.join(code: "K7Q-4MD")
        XCTAssertTrue(joined, account.failure ?? "")
        XCTAssertEqual(store.song("shenandoah")?.own, true)
        await leave(bandID, rest: [], account)
        XCTAssertEqual(store.song("shenandoah")?.title, "Shenandoah")
    }

    /// Intent (R30): the share panel saves to Mine while the server has ended the sign-in. Signed in again, the song is still the person's own,
    /// and leaving their groups keeps it.
    func testASongSharedToMineWhileTheSignInIsEndedStaysMine() async throws {
        let (account, store) = try await twoGroups()
        account.signOut()
        XCTAssertEqual(store.state.session, .ended(user: UUID(uuidString: userID)!))
        try shareToMine(shenandoah, store)
        await account.signInForTest(id: "ruth", name: "Ruth Jansen")
        XCTAssertEqual(store.groups.count, 2, "both groups came back")
        await leave(bandID, rest: [church], account)
        await leave(churchID, rest: [], account)
        XCTAssertEqual(store.song("shenandoah")?.chordPro, "[D]Oh Shenandoah")
        XCTAssertEqual(store.song("shenandoah")?.own, true)
    }

    /// Intent (R30): the same for a person who has never signed in on this phone and leads the group their sign-in finds.
    func testASongSharedToMineBeforeTheFirstSignInStaysMine() async throws {
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[\(church.replacingOccurrences(of: "member", with: "leader"))]")
        stubChurch(churchID, team: churchTeam, name: "Sunday band", part: "Drums")
        let (account, store) = model()
        try shareToMine(shenandoah, store)
        await account.signInForTest(id: "ruth", name: "Ruth Jansen")
        XCTAssertEqual(store.groups.count, 1)
        XCTAssertFalse(store.outbox.contains(.song("shenandoah")), "the group's server never hears of it")
        await leave(churchID, rest: [], account)
        XCTAssertEqual(store.song("shenandoah")?.chordPro, "[D]Oh Shenandoah")
        XCTAssertEqual(store.song("shenandoah")?.own, true)
    }

    /// Intent (the review of the change for R30; `SongTagsUITests.testATagAddedInTheEditorFiltersAddFromLibrary`): the sample church, which no
    /// account holds, keeps a song written there, so its setlist takes the song.
    func testASongWrittenInTheSampleChurchCanJoinItsSetlist() {
        let (_, store) = model()
        store.setIdentity(.leader)
        XCTAssertTrue(store.add(shenandoah, to: .mine))
        XCTAssertNil(store.song("shenandoah")?.own)
        XCTAssertEqual(store.setlistSongID(for: "shenandoah"), "shenandoah")
    }

    /// The share panel hands the app a song saved to Mine, and the app picks it up.
    private func shareToMine(_ song: Song, _ store: Store) throws {
        let folder = dir.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try ShareHandOff.write(SharedSongFile(song: song, target: .mine, savedAt: Date(timeIntervalSince1970: 1)), in: folder)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1)
    }

    func testAnOnlyChurchAdminIsRefusedAndStaysInTheGroup() async throws {
        let (account, store) = try await twoGroups()
        StubServer.routes["POST churches/\(bandID)/leave"] = (409, #"{"error":true,"reason":"Hand over the church before leaving"}"#)
        let left = await account.leaveChurch()
        XCTAssertFalse(left)
        XCTAssertEqual(account.failure, "Hand over the church before leaving")
        XCTAssertEqual(store.groups.count, 2)
    }

    func testAddSongAsksWhereItGoesMineCountsTowardThirtyAGroupsDoesNot() async throws {
        Payments.enabled = true  // the 30-song limit exists only while payment is on (PLS-320)
        defer { Payments.enabled = false }
        let (_, store) = try await twoGroups()
        store.mutate {
            $0.account?.church?.role = .leader
            $0.parked[churchID]?.church.role = .leader
        }
        XCTAssertEqual(store.groupsToAddTo.map(\.church.name), ["New Life Church", "The Wanderers"])
        store.addTarget = .group(UUID(uuidString: churchID)!)
        XCTAssertTrue(store.add(Song(id: "church-song", title: "Be Thou My Vision", artist: "Trad", key: "D", time: "4/4", bpm: 70, chordPro: "[D]Be Thou")))
        XCTAssertEqual(store.churchName, "New Life Church", "the song went to the group picked")
        XCTAssertNil(store.song("church-song")?.own)
        XCTAssertEqual(store.ownSongCount, 0, "a group's song never counts")
        XCTAssertTrue(store.outbox.contains(.song("church-song")), "and it goes to the server")
        store.addTarget = .mine
        for n in 1...30 { XCTAssertTrue(store.add(Song(id: "m\(n)", title: "Mine \(n)", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La"))) }
        XCTAssertFalse(
            store.add(Song(id: "m31", title: "Mine 31", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")), "the 31st song of my own needs Plus")
        store.addTarget = .group(UUID(uuidString: bandID)!)
        XCTAssertTrue(
            store.add(Song(id: "band-song", title: "Rising Sun", artist: "Trad", key: "Am", time: "6/8", bpm: 76, chordPro: "[Am]There is a house")),
            "a song added to a group still saves")
    }

    /// Intent (PLS-492 plan, change 14): an import or a new song goes where the person picked when it started, not where a later plus tap left the store's target.
    func testASongAddedToTheTargetTakenAtStartIgnoresWhatALaterPlusTapLeft() async throws {
        let (_, store) = try await twoGroups()
        store.mutate {
            $0.account?.church?.role = .leader
            $0.parked[churchID]?.church.role = .leader
        }
        let picked = AddTarget.group(UUID(uuidString: bandID)!)
        store.addTarget = .mine  // the plus tapped again while the read ran
        XCTAssertTrue(
            store.add(
                Song(id: "band-import", title: "Rising Sun", artist: "Trad", key: "Am", time: "6/8", bpm: 76, chordPro: "[Am]There is a house"), to: picked))
        XCTAssertNil(store.song("band-import")?.own, "a group's song, not one of mine")
        XCTAssertEqual(store.churchName, "The Wanderers")
    }

    /// Intent (the review of this change): a song a teammate removed while its editor was open, saved again as a new song, goes back to the
    /// library it was in, not where the plus last pointed.
    func testARemovedSongSavedAsNewGoesBackToTheLibraryItWasIn() async throws {
        let (_, store) = try await twoGroups()
        store.mutate {
            $0.account?.church?.role = .leader
            $0.parked[churchID]?.church.role = .leader
        }
        store.open(group: UUID(uuidString: churchID)!)
        let groups = "11111111-1111-1111-1111-111111111111"
        store.addTarget = .mine
        let mine = Song(id: "mine-1", title: "Wayfaring Stranger", artist: "Trad", key: "Em", time: "4/4", bpm: 72, chordPro: "[Em]I'm a poor")
        XCTAssertTrue(store.add(mine))

        func saveAsNew(_ id: String, afterThePlusPointedAt pick: AddTarget) throws -> Song? {
            store.addTarget = pick
            var song = try XCTUnwrap(store.song(id))
            let target = store.editorTarget(editing: song, picked: nil)
            store.mutate { $0.customSongs.removeAll { $0.id == id } }
            song.id = "again-\(id)"
            XCTAssertTrue(store.add(song, to: target))
            return store.song(song.id)
        }
        let again = try saveAsNew(groups, afterThePlusPointedAt: .mine)
        XCTAssertNotNil(again)
        XCTAssertNil(again?.own, "the group's song is the group's again")
        XCTAssertTrue(store.outbox.contains(.song("again-\(groups)")), "and goes to the group")
        XCTAssertEqual(try saveAsNew("mine-1", afterThePlusPointedAt: .group(UUID(uuidString: bandID)!))?.own, true, "the person's own stays their own")
        XCTAssertEqual(store.churchName, "New Life Church", "the open group stays open")
    }

    /// Intent (R30): a leader of one group has the editor open on a song of their own, which their other device deletes. Saved as a new song it is
    /// still their own; it had become the group's, and left the phone with it.
    func testALeadersOwnSongDeletedElsewhereAndSavedAsNewStaysTheirs() async throws {
        let (account, store) = try await twoGroups()
        leadBoth(store)
        await leave(bandID, rest: [church], account)
        XCTAssertTrue(store.add(shenandoah, to: .mine))
        let song = try XCTUnwrap(store.song("shenandoah"))
        let target = store.editorTarget(editing: song, picked: nil)
        let opening = store.editorOpening(song)
        store.mergeOwnSongs([OwnSongDTO(id: song.id, body: "{}", updatedAt: Date(timeIntervalSinceNow: 60), deleted: true)])
        XCTAssertNil(store.song("shenandoah"), "the delete arrived")

        let draft = SongEditorDraft(song: song)
        let id = store.newSongID(ccli: draft.ccli, title: draft.title)
        store.addTarget = target
        store.saveAgain(draft.song(existing: nil, id: id), openedOn: opening)
        XCTAssertEqual(store.song(id)?.own, true)
        XCTAssertFalse(store.outbox.contains(.song(id)), "the group's server never hears of it")
        await leave(churchID, rest: [], account)
        XCTAssertEqual(store.song(id)?.title, "Shenandoah")
    }

    func testAddingMySongToAGroupGivesTheGroupItsOwnCopyAndMineStays() async throws {
        let (_, store) = try await twoGroups()
        store.mutate { $0.account?.church?.role = .leader }
        store.addTarget = .mine
        XCTAssertTrue(
            store.add(Song(id: "my-wayfaring", title: "Wayfaring Stranger", artist: "Trad", key: "Em", time: "4/4", bpm: 72, chordPro: "[Em]I'm a poor")))
        let longAgo = Date(timeIntervalSince1970: 1_600_000_000)
        store.mutate { state in
            for index in state.customSongs.indices where state.customSongs[index].id == "my-wayfaring" { state.customSongs[index].addedAt = longAgo }
        }
        let copied = Date()
        let copy = try XCTUnwrap(store.copyToGroup("my-wayfaring", group: UUID(uuidString: bandID)!))
        XCTAssertNil(copy.own)
        // Intent (PLS-765): Song.addedAt is when the song was added to its library, so the group's copy is new to the group today.
        XCTAssertGreaterThanOrEqual(
            try XCTUnwrap(store.song(copy.id)?.addedAt), copied.addingTimeInterval(-1), "the group's copy is listed first in its Recently added")
        XCTAssertEqual(store.song("my-wayfaring")?.addedAt, longAgo, "my own song keeps the day I added it")
        XCTAssertEqual(store.librarySongs.first { $0.song.id == copy.id }?.owner, .group("The Wanderers"))
        store.update(copy.id) { _ in }
        var edited = copy
        edited.key = "Dm"
        store.add(edited)
        XCTAssertEqual(store.song("my-wayfaring")?.key, "Em", "editing the band's copy never changes mine")
        XCTAssertEqual(store.librarySongs.first { $0.song.id == "my-wayfaring" }?.owner, .mine)
    }

    func testTheLibraryHoldsEverySongPersonCanSeeWithWhoseItIs() async throws {
        let (_, store) = try await twoGroups()
        XCTAssertNil(store.librarySongs.first { $0.song.id == "mighty-fortress" }, "Starter songs is off until the person turns it on")
        store.setShowStarterSongs(true)
        let owners = Dictionary(uniqueKeysWithValues: store.librarySongs.map { ($0.song.id, $0.owner) })
        XCTAssertEqual(owners["11111111-1111-1111-1111-111111111111"], .group("New Life Church"), "a parked group's songs are listed too")
        XCTAssertEqual(owners["mighty-fortress"], .starter)
        let order = store.librarySongs.map(\.owner)
        let firstStarter = try XCTUnwrap(order.firstIndex(of: .starter))
        XCTAssertFalse(order[firstStarter...].contains { $0 != .starter }, "every group's and own song comes before the first Songbook song")
        XCTAssertTrue(store.openLibrarySongs.drop { $0.owner != .starter }.allSatisfy { $0.owner == .starter }, "the open group's list is ordered the same way")
    }

    /// Intent (PLS-400, Sync round and the open group): a song edited in a parked group and not yet sent is not replaced by the server's
    /// copy at the next full sync, and Settings and sign-out count every group's waiting changes, not only the open group's.
    func testAParkedGroupsUnsentSongEditSurvivesTheNextSyncAndEveryGroupsWaitingChangesAreCounted() async throws {
        let (_, store) = try await twoGroups()
        let id = "11111111-1111-1111-1111-111111111111"
        let other = "22222222-2222-2222-2222-222222222222"
        let removed = "33333333-3333-3333-3333-333333333333"
        func dto(_ song: String, _ title: String, version: Int) -> SongDTO {
            SongDTO(
                id: UUID(uuidString: song)!, starter: false, title: title, artist: "", writers: "", copyright: "", publisher: "", ccliSongNumber: nil,
                chordpro: "[D]Line", key: "D", tempo: 72, timeSignature: "4/4", stageNote: "", feel: "", countIn: false, archived: false, version: version,
                deletedAt: nil)
        }
        XCTAssertEqual(store.waitingChangeCount, 0)
        store.mutate {
            $0.parked[churchID]?.songs = [
                Song(id: id, title: "Edited here", artist: "", key: "D", time: "4/4", bpm: 72, chordPro: "[D]Line"),
                Song(id: other, title: "Other", artist: "", key: "D", time: "4/4", bpm: 72, chordPro: "[D]Line"),
            ]
            $0.parked[churchID]?.sync = SyncState(churchID: UUID(uuidString: churchID)!)
            $0.parked[churchID]?.sync?.songVersions[id] = 1
            $0.parked[churchID]?.sync?.songVersions[removed] = 1
            $0.parked[churchID]?.sync?.move(.enqueue(.song(id)))
            $0.parked[churchID]?.sync?.move(.enqueue(.removeSong(removed)))
        }
        XCTAssertEqual(store.outbox.count, 0, "the open group has nothing waiting")
        XCTAssertEqual(store.waitingChangeCount, 2, "the parked group's changes count for Settings and sign-out")
        store.applyParkedSongs(
            [dto(id, "Server copy", version: 2), dto(other, "Other on server", version: 2), dto(removed, "Removed here", version: 2)],
            to: UUID(uuidString: churchID)!)
        let songs = Dictionary(uniqueKeysWithValues: try XCTUnwrap(store.state.parked[churchID]?.songs).map { ($0.id, $0.title) })
        XCTAssertEqual(songs[id], "Edited here", "the unsent edit stays")
        XCTAssertEqual(songs[other], "Other on server", "a song with nothing waiting takes the server's copy")
        XCTAssertNil(songs[removed], "a song removed here and not yet sent does not come back")
        XCTAssertEqual(store.state.parked[churchID]?.sync?.songVersions[id], 1, "and keeps the version its send is based on")
        XCTAssertEqual(store.state.parked[churchID]?.sync?.songVersions[other], 2)
    }

    func testTwoGroupsSurviveARelaunch() async throws {
        let (_, store) = try await twoGroups()
        let again = Store(directory: dir)
        XCTAssertEqual(again.groups.map(\.church.name), store.groups.map(\.church.name))
        XCTAssertNotNil(again.song("11111111-1111-1111-1111-111111111111"))
    }

    func testTheServerNoLongerListingAGroupTakesItOffThisDevice() async throws {
        let (account, store) = try await twoGroups()
        StubServer.routes["GET me"] = (200, user)
        StubServer.routes["GET churches"] = (200, "[\(church)]")
        StubServer.routes["GET churches/\(churchID)"] = (200, church)
        await account.restore()
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life Church"])
        XCTAssertEqual(store.churchName, "New Life Church")
    }

    /// Intent (PLS-492, waiting-outside-outbox): "Sign-out warns before it drops unsent away dates or an open conflict, and Settings stops
    /// saying Up to date while they wait."
    func testUnsentAwayDatesAndAnOpenSongQuestionCountAsWaitingWork() async throws {
        let (_, store) = try await twoGroups()
        XCTAssertEqual(store.waitingChangeCount, 0)
        let me = try XCTUnwrap(store.myUserID)
        store.mutate { $0.myAway = MyAway(userID: me, ranges: [], unsent: true) }
        XCTAssertEqual(store.waitingChangeCount, 1, "away dates changed here and not taken yet")
        let song = Song(id: "s", title: "Mine", artist: "", key: "D", time: "4/4", bpm: 72, chordPro: "[D]Line")
        store.mutate { $0.sync?.record(SongConflict(mine: song, theirs: song, theirsVersion: 2)) }
        XCTAssertEqual(store.waitingChangeCount, 2, "and a song question the person has not answered")
        store.mutate {
            $0.parked[churchID]?.sync = SyncState(churchID: UUID(uuidString: churchID)!)
            $0.parked[churchID]?.sync?.record(SongConflict(mine: song, theirs: song, theirsVersion: 2))
        }
        XCTAssertEqual(store.waitingChangeCount, 3, "and a song question still open in a parked group")
    }

    /// Intent (PLS-492, parked-archived-songs): "A date in another group keeps every song in its setlist after a sync, including songs a
    /// leader removed from the library." Library does not list that archived song. One no setlist here uses yet stays too, for a date that
    /// comes once the group is open (issue #1404).
    func testAParkedGroupKeepsItsArchivedSongsAndLibraryHidesThem() async throws {
        let (_, store) = try await twoGroups()
        let used = "44444444-4444-4444-4444-444444444444"
        let unused = "55555555-5555-5555-5555-555555555555"
        func dto(_ id: String) -> SongDTO {
            SongDTO(
                id: UUID(uuidString: id)!, starter: false, title: "Song \(id.prefix(2))", artist: "", writers: "", copyright: "", publisher: "",
                ccliSongNumber: nil,
                chordpro: "[D]Line", key: "D", tempo: 72, timeSignature: "4/4", stageNote: "", feel: "", countIn: false, archived: true, version: 3,
                deletedAt: nil)
        }
        store.mutate { $0.parked[churchID]?.lineups = ["date": Lineup(entries: [LineupEntry(songID: used)])] }
        store.applyParkedSongs([dto(used), dto(unused)], to: UUID(uuidString: churchID)!)
        let ids = (store.state.parked[churchID]?.songs ?? []).map(\.id)
        XCTAssertTrue(ids.contains(used), "the setlist plays it")
        XCTAssertTrue(ids.contains(unused), "a date still to come may play it")
        for id in [used, unused] {
            XCTAssertEqual(store.state.parked[churchID]?.sync?.songVersions[id], 3)
            XCTAssertFalse(store.librarySongs.contains { $0.song.id == id }, "no list offers an archived song")
        }
    }

    /// Intent (PLS-649, "Import a chord page shared from Safari or Chrome"): a song the picked group already holds is never saved over, whichever
    /// group is open in the app, and the pickup shows nothing, so it leaves the open group open. The fault: "held" was read for the open
    /// group, so a parked group's edited chart was replaced and a song the open group held never reached the group picked.
    func testASharedSongForAParkedGroupIsCheckedAgainstThatGroupAndLeavesTheOpenGroupOpen() async throws {
        let (_, store) = try await twoGroups()
        store.mutate {
            $0.account?.church?.role = .leader
            $0.parked[churchID]?.church.role = .leader
        }
        let newLife = UUID(uuidString: churchID)!
        let wanderers = UUID(uuidString: bandID)!
        XCTAssertEqual(store.state.account?.church?.id, wanderers, "the band is open and New Life is parked")
        let folder = dir.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let held = Song(
            id: "11111111-1111-1111-1111-111111111111", title: "Great Is Thy Faithfulness", artist: "Chisholm", key: "G", time: "4/4", bpm: 72,
            chordPro: "[G]A page's chart")
        try ShareHandOff.write(SharedSongFile(song: held, target: .group(newLife), savedAt: Date(timeIntervalSince1970: 1)), in: folder)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 0, "New Life holds it already")
        XCTAssertEqual(
            store.state.parked[churchID]?.songs.first { $0.id == held.id }?.chordPro, "[D]Great is Thy [G]faithfulness", "its chart is not written over")

        // The open group holds a song of the same title, so the same id, with its own chart: it is not New Life's and stays as it is.
        store.mutate {
            $0.customSongs.append(
                Song(id: "cho-new", title: "Be Thou My Vision", artist: "Trad", key: "A", time: "4/4", bpm: 70, chordPro: "[A]The band's chart"))
        }
        // An archived song of their own, which a setlist of theirs still plays: it is not New Life's either, and it stays as it is.
        store.mutate {
            $0.customSongs.append(
                {
                    var s = Song(id: "cho-archived", title: "Archived", artist: "", key: "C", time: "4/4", bpm: 80, chordPro: "[C]Mine")
                    s.own = true
                    s.archived = true
                    return s
                }())
        }
        let archived = Song(id: "cho-archived", title: "Archived", artist: "", key: "C", time: "4/4", bpm: 80, chordPro: "[C]A page")
        try ShareHandOff.write(SharedSongFile(song: archived, target: .group(newLife), savedAt: Date(timeIntervalSince1970: 1.5)), in: folder)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1, "New Life has no such song")
        XCTAssertEqual(store.state.customSongs.first { $0.id == "cho-archived" }?.chordPro, "[C]Mine", "their archived song is not written over")
        XCTAssertEqual(store.state.parked[churchID]?.songs.first { $0.title == "Archived" }?.chordPro, "[C]A page", "the page is New Life's")
        let fresh = Song(id: "cho-new", title: "Be Thou My Vision", artist: "Trad", key: "D", time: "4/4", bpm: 70, chordPro: "[D]Be Thou")
        try ShareHandOff.write(SharedSongFile(song: fresh, target: .group(newLife), savedAt: Date(timeIntervalSince1970: 2)), in: folder)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1)
        XCTAssertEqual(store.state.account?.church?.id, wanderers, "the group the person had open stays open")
        XCTAssertEqual(store.state.customSongs.first { $0.id == "cho-new" }?.chordPro, "[A]The band's chart", "the open group's own song is not written over")
        XCTAssertEqual(store.state.parked[churchID]?.songs.first { $0.title == "Be Thou My Vision" }?.chordPro, "[D]Be Thou", "the song is New Life's")
    }

    /// Intent (PLS-649, "a song the picked group already holds is never saved over"; docs/TECH-SPEC.md, "Delete or archive a song": a removed song
    /// is hidden from the library): a song a leader removed is not one the group holds, so a shared page of it is added, whether the group is
    /// open or not.
    func testASharedSongTheGroupRemovedIsAddedAgain() async throws {
        let (_, store) = try await twoGroups()
        store.mutate {
            $0.account?.church?.role = .leader
            $0.parked[churchID]?.church.role = .leader
            let removed = Song(
                id: "66666666-6666-6666-6666-666666666666", title: "Amazing Grace", artist: "John Newton", key: "G", time: "4/4", bpm: 80,
                credits: ["CCLI Song #22025"], chordPro: "[G]Amazing grace", archived: true)
            $0.customSongs.append(removed)
            $0.parked[churchID]?.songs.append(removed)
        }
        let folder = dir.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let page = Song(
            id: "ccli-22025", title: "Amazing Grace", artist: "John Newton", key: "G", time: "4/4", bpm: 80, credits: ["CCLI Song #22025"],
            chordPro: "[G]Amazing grace")
        for id in [churchID, bandID] {
            let target = ShareTarget.group(try XCTUnwrap(UUID(uuidString: id)))
            try ShareHandOff.write(SharedSongFile(song: page, target: target, savedAt: Date(timeIntervalSince1970: 1)), in: folder)
            XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1, "group \(id)")
        }
    }
}
