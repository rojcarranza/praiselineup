import Foundation

/// Everything one group owns on this phone besides who is in it: the one list that opening, parking, leaving and signing out all read.
/// A field added here is held per group, read through `ChurchState.currentRows`, and saved by `ChurchState.encode(to:)`, which lists every key by hand and so must be given the new one; `SessionTests` fails when `clearRows` skips a field or the saved file does.
/// Every group holds them the same way, in `ParkedGroup.rows` under `ChurchState.groups`; the fields of `ChurchState` that name them (`services`, `team`, `sync` and the rest) read and write the open group's.
struct GroupRows: Codable, Equatable {
    /// The group's songs (this person's own songs are not the group's and never move).
    var songs: [Song] = []
    var services: [Service]?
    var lineups: [String: Lineup]?
    /// This person's marks for each of the group's dates.
    var readyMarks = ReadyMarks()
    var teamBpm: [String: Int] = [:]
    var dismissedAnnouncement: String?
    var team: TeamState?
    var sync: SyncState?
    /// Teammates' shared drawings in this group.
    var sharedInk: [String: [InkLayer]] = [:]
    /// Teammates' shared typed notes in this group.
    var sharedLineNotes: [String: [LineNote]] = [:]
}

extension GroupRows {
    /// Every key keeps its name. A key a file from an earlier build lacks reads as its default. A field added to `GroupRows` must be read here too, or it is lost at the next save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        songs = try c.decode([Song].self, forKey: .songs)
        services = try c.decodeIfPresent([Service].self, forKey: .services)
        lineups = try c.decodeIfPresent([String: Lineup].self, forKey: .lineups)
        readyMarks = try c.decode(.readyMarks, default: ReadyMarks())
        teamBpm = try c.decode([String: Int].self, forKey: .teamBpm)
        dismissedAnnouncement = try c.decodeIfPresent(String.self, forKey: .dismissedAnnouncement)
        team = try c.decodeIfPresent(TeamState.self, forKey: .team)
        sync = try c.decodeIfPresent(SyncState.self, forKey: .sync)
        sharedInk = try c.decode(.sharedInk, default: [:])
        sharedLineNotes = try c.decode(.sharedLineNotes, default: [:])
    }
}

/// One group on this phone (PRD 6.2 L), open or not: who is in it and its rows, its songs, dates, lineups, ready marks, feed and where the server stands.
/// Dates of a parked group are refreshed by sync (`GET churches/{id}/sundays`), so Lineup lists them without opening the group.
/// A group is also parked, under the person it belongs to, when the server ends a session: its rows stay on the phone, hidden, and come
/// back when the same person signs in again.
struct ParkedGroup: Codable {
    var church: ChurchDTO
    var teamID: UUID?
    var teamName: String?
    var members: [MemberDTO] = []
    var inviteCode: String?
    /// The group's rows (`GroupRows`). A store saved before this held each of them beside the others; `init(from:)` reads both.
    var rows = GroupRows()
    /// The set from before marks were kept per date: read once at launch by `migrateLegacyReady`, then nil. Nothing writes it.
    var ready: Set<String>?
    var dates: [GroupDate] = []
    /// The person this group was parked for. nil on a store saved before: it then belongs to whoever is signed in.
    var owner: UUID?

    init(
        church: ChurchDTO, teamID: UUID? = nil, teamName: String? = nil, members: [MemberDTO] = [], inviteCode: String? = nil,
        songs: [Song] = [], services: [Service]? = nil, lineups: [String: Lineup]? = nil, readyMarks: ReadyMarks = ReadyMarks(), ready: Set<String>? = nil,
        teamBpm: [String: Int] = [:], dismissedAnnouncement: String? = nil, team: TeamState? = nil, sync: SyncState? = nil,
        dates: [GroupDate] = [], sharedInk: [String: [InkLayer]] = [:], owner: UUID? = nil
    ) {
        self.church = church
        self.teamID = teamID
        self.teamName = teamName
        self.members = members
        self.inviteCode = inviteCode
        rows = GroupRows(
            songs: songs, services: services, lineups: lineups, readyMarks: readyMarks, teamBpm: teamBpm,
            dismissedAnnouncement: dismissedAnnouncement, team: team, sync: sync, sharedInk: sharedInk)
        self.ready = ready
        self.dates = dates
        self.owner = owner
    }

    private enum Keys: String, CodingKey {
        case church, teamID, teamName, members, inviteCode, rows, ready, dates, owner
        // The rows as a store saved before `GroupRows` held them, each beside the others.
        case songs, services, lineups, readyMarks, teamBpm, dismissedAnnouncement, team, sync, sharedInk, sharedLineNotes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        church = try c.decode(ChurchDTO.self, forKey: .church)
        teamID = try c.decodeIfPresent(UUID.self, forKey: .teamID)
        teamName = try c.decodeIfPresent(String.self, forKey: .teamName)
        members = try c.decodeIfPresent([MemberDTO].self, forKey: .members) ?? []
        inviteCode = try c.decodeIfPresent(String.self, forKey: .inviteCode)
        ready = try c.decodeIfPresent(Set<String>.self, forKey: .ready)
        dates = try c.decodeIfPresent([GroupDate].self, forKey: .dates) ?? []
        owner = try c.decodeIfPresent(UUID.self, forKey: .owner)
        if let saved = try c.decodeIfPresent(GroupRows.self, forKey: .rows) {
            rows = saved
        } else {
            rows = GroupRows(
                songs: try c.decodeIfPresent([Song].self, forKey: .songs) ?? [],
                services: try c.decodeIfPresent([Service].self, forKey: .services),
                lineups: try c.decodeIfPresent([String: Lineup].self, forKey: .lineups),
                readyMarks: try c.decode(.readyMarks, default: ReadyMarks()),
                teamBpm: try c.decodeIfPresent([String: Int].self, forKey: .teamBpm) ?? [:],
                dismissedAnnouncement: try c.decodeIfPresent(String.self, forKey: .dismissedAnnouncement),
                team: try c.decodeIfPresent(TeamState.self, forKey: .team),
                sync: try c.decodeIfPresent(SyncState.self, forKey: .sync),
                sharedInk: try c.decode(.sharedInk, default: [:]),
                sharedLineNotes: try c.decode(.sharedLineNotes, default: [:]))
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(church, forKey: .church)
        try c.encodeIfPresent(teamID, forKey: .teamID)
        try c.encodeIfPresent(teamName, forKey: .teamName)
        try c.encode(members, forKey: .members)
        try c.encodeIfPresent(inviteCode, forKey: .inviteCode)
        try c.encode(rows, forKey: .rows)
        try c.encodeIfPresent(ready, forKey: .ready)
        try c.encode(dates, forKey: .dates)
        try c.encodeIfPresent(owner, forKey: .owner)
    }

    // The rows by their old names, so the code that reads a parked group's songs or sync row is unchanged.
    var songs: [Song] {
        get { rows.songs }
        set { rows.songs = newValue }
    }
    var services: [Service]? {
        get { rows.services }
        set { rows.services = newValue }
    }
    var lineups: [String: Lineup]? {
        get { rows.lineups }
        set { rows.lineups = newValue }
    }
    var readyMarks: ReadyMarks {
        get { rows.readyMarks }
        set { rows.readyMarks = newValue }
    }
    var teamBpm: [String: Int] {
        get { rows.teamBpm }
        set { rows.teamBpm = newValue }
    }
    var dismissedAnnouncement: String? {
        get { rows.dismissedAnnouncement }
        set { rows.dismissedAnnouncement = newValue }
    }
    var team: TeamState? {
        get { rows.team }
        set { rows.team = newValue }
    }
    var sync: SyncState? {
        get { rows.sync }
        set { rows.sync = newValue }
    }
    var sharedInk: [String: [InkLayer]] {
        get { rows.sharedInk }
        set { rows.sharedInk = newValue }
    }
    var sharedLineNotes: [String: [LineNote]] {
        get { rows.sharedLineNotes }
        set { rows.sharedLineNotes = newValue }
    }
}

/// One coming date of one group, as Lineup lists it.
struct GroupDate: Codable, Hashable, Identifiable {
    var id: String
    var groupID: UUID
    var date: Date
    /// The part this person plays on that date, if they have one.
    var myPart: String?
    /// Every part this person plays on that date, in the server's order.
    var myParts: [String] = []
    /// What the date is; nil is the group's usual kind, which depends on the group and so has no default of its own.
    var kind: DateKind?
    /// How many songs its setlist holds and how many of them this person has marked ready (nil: not known yet).
    var songs: Int?
    var ready: Int?
}

extension GroupDate {
    /// A field added to `GroupDate` must be read here too: a field left out still compiles, then is lost at the next launch and save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        groupID = try c.decode(UUID.self, forKey: .groupID)
        date = try c.decode(Date.self, forKey: .date)
        myPart = try c.decodeIfPresent(String.self, forKey: .myPart)
        myParts = try c.decode(.myParts, default: [])
        kind = try c.decodeIfPresent(DateKind.self, forKey: .kind)
        songs = try c.decodeIfPresent(Int.self, forKey: .songs)
        ready = try c.decodeIfPresent(Int.self, forKey: .ready)
    }
}

/// A group this person is in, open or parked.
struct GroupInfo: Identifiable, Hashable {
    var church: ChurchDTO
    var members: Int
    var myPart: String?
    var isOpen: Bool
    var id: UUID { church.id }
    var words: GroupWords { GroupWords(kind: church.kind) }
    /// "Band · 4 people · drums" or "Church · Sunday band · drums", as Groups lists it.
    var summary: String {
        // A group this phone has not read the members of yet has none listed: no count is better than "0 people".
        let size = members == 0 ? nil : String(localized: "\(members) people")
        return [church.kind == .band ? String(localized: "Band") : String(localized: "Church"), size, myPart.map { plRoleText($0).lowercased() }].compactMap {
            $0
        }.joined(separator: " · ")
    }
}

/// A date on Lineup with the group it belongs to.
struct LineupDate: Identifiable, Hashable {
    var group: GroupInfo
    var date: GroupDate
    var id: String { "\(group.id)-\(date.id)" }
    /// What the date is: the kind the date carries, else the group's usual one (a band's gig, a church's service).
    var kind: DateKind { (date.kind ?? DateKind.allowed(in: group.church.kind)[0]) }
    var title: String { kind == .service && group.church.kind == .church ? String(localized: "Sunday service") : kind.title }
    /// "2 of 5 songs ready"; nil when the setlist is empty or not known.
    var progress: (ready: Int, songs: Int)? {
        guard let songs = date.songs, songs > 0 else { return nil }
        return (min(date.ready ?? 0, songs), songs)
    }
    var kindTag: String { group.church.kind == .band ? String(localized: "Band") : String(localized: "Church") }
    /// "Riverside · 5 songs · you: keys", under a past date; the song count is left out when this phone does not know it.
    var earlierSubtitle: String {
        [group.church.name, date.songs.map { String(localized: "\($0) songs") }, date.myPart.map { String(localized: "you: \(plRoleText($0).lowercased())") }]
            .compactMap { $0 }.joined(separator: " · ")
    }
    var subtitle: String {
        [group.church.name, date.myPart.map { String(localized: "you: \(plRoleText($0).lowercased())") }].compactMap { $0 }.joined(separator: " · ")
    }
}

extension ChurchState {
    /// The group the store's reads and writes go to: the group `inGroup` is running on, else the open one.
    var currentGroupID: UUID? { focus ?? openGroupID }
    private var currentKey: String? { currentGroupID?.uuidString }

    /// The current group's rows, or the loose rows while there is no group. The one place the fields below read and write.
    var currentRows: GroupRows {
        get { currentKey.flatMap { groups[$0]?.rows } ?? looseRows }
        _modify {
            if let key = currentKey, groups[key] != nil { yield &groups[key]!.rows } else { yield &looseRows }
        }
    }

    var services: [Service]? {
        get { currentRows.services }
        _modify { yield &currentRows.services }
    }
    var lineups: [String: Lineup]? {
        get { currentRows.lineups }
        _modify { yield &currentRows.lineups }
    }
    var readyByDate: ReadyMarks {
        get { currentRows.readyMarks }
        _modify { yield &currentRows.readyMarks }
    }
    var teamBpm: [String: Int] {
        get { currentRows.teamBpm }
        _modify { yield &currentRows.teamBpm }
    }
    var dismissedAnnouncement: String? {
        get { currentRows.dismissedAnnouncement }
        _modify { yield &currentRows.dismissedAnnouncement }
    }
    var team: TeamState? {
        get { currentRows.team }
        _modify { yield &currentRows.team }
    }
    var sync: SyncState? {
        get { currentRows.sync }
        _modify { yield &currentRows.sync }
    }
    var sharedInk: [String: [InkLayer]] {
        get { currentRows.sharedInk }
        _modify { yield &currentRows.sharedInk }
    }
    var sharedLineNotes: [String: [LineNote]] {
        get { currentRows.sharedLineNotes }
        _modify { yield &currentRows.sharedLineNotes }
    }

    /// This person's own songs and the current group's, as one list. Writing it sends each song back to where it belongs: an own song to the
    /// person's, any other to the current group's (or the loose rows').
    var customSongs: [Song] {
        get { ownSongs + currentRows.songs }
        set {
            ownSongs = newValue.filter { $0.own == true }
            currentRows.songs = newValue.filter { $0.own != true }
        }
    }

    /// Replaces the song with this id in the list it lives in; false when there is none.
    mutating func replaceCustomSong(_ song: Song) -> Bool {
        if let i = ownSongs.firstIndex(where: { $0.id == song.id }) {
            ownSongs[i] = song
        } else if let i = currentRows.songs.firstIndex(where: { $0.id == song.id }) {
            currentRows.songs[i] = song
        } else {
            return false
        }
        return true
    }

    /// Adds a song to the list it belongs to, an own song to the person's.
    mutating func appendCustomSong(_ song: Song) {
        if song.own == true { ownSongs.append(song) } else { currentRows.songs.append(song) }
    }

    /// Changes each song in place, own songs first, without building the joined list.
    mutating func updateCustomSongs(_ change: (inout Song) -> Void) {
        for i in ownSongs.indices { change(&ownSongs[i]) }
        for i in currentRows.songs.indices { change(&currentRows.songs[i]) }
    }

    /// A song of this person's own or of the current group's, found without building the list.
    func customSong(_ id: String) -> Song? { ownSongs.first { $0.id == id } ?? currentRows.songs.first { $0.id == id } }

    /// The person and the current group's own fields, as `AccountSnapshot` has always held them together.
    var account: AccountSnapshot? {
        get { snapshot(of: currentKey) }
        set { setAccount(newValue) }
    }

    /// The same for the open group, whichever group `inGroup` is running on; what church.json saves.
    var openAccount: AccountSnapshot? { snapshot(of: openGroupID?.uuidString) }

    private func snapshot(of key: String?) -> AccountSnapshot? {
        guard var account = person else { return nil }
        if let key, let group = groups[key] {
            account.church = group.church
            account.teamID = group.teamID
            account.teamName = group.teamName
            account.members = group.members
            account.inviteCode = group.inviteCode
        }
        return account
    }

    /// Takes the person and the group fields apart. A church that is new here becomes a group, and takes the loose rows when no group was
    /// open (songs typed before a sign-in found a group; `syncChurch` then clears what the group should not keep). Which group is open
    /// follows the church; a snapshot with none leaves every group's rows where they are, and none is open.
    private mutating func setAccount(_ new: AccountSnapshot?) {
        guard var account = new else {
            person = nil
            if focus == nil { openGroup(nil) }
            return
        }
        let church = account.church
        let (teamID, teamName, members, inviteCode) = (account.teamID, account.teamName, account.members, account.inviteCode)
        account.church = nil
        account.teamID = nil
        account.teamName = nil
        account.members = []
        account.inviteCode = nil
        person = account
        guard let church else {
            if focus == nil { openGroup(nil) }
            return
        }
        let key = church.id.uuidString
        var group = groups[key] ?? ParkedGroup(church: church, owner: account.user.id)
        // Loose rows belong to the first group to open, and to a group listed with no rows of its own when they are its own: a file
        // saved after a session ended by a build that kept the rows at the top level (`sync.churchID` names the group).
        let listedEmpty = group.rows.sync == nil && looseRows.sync?.churchID == church.id
        if openGroupID == nil, focus == nil, groups[key] == nil || listedEmpty {
            group.rows = looseRows
            looseRows = GroupRows(team: TeamState())
        }
        group.church = church
        group.teamID = teamID
        group.teamName = teamName
        group.members = members
        group.inviteCode = inviteCode
        // A group listed but never opened has no feed yet; an open one always has one.
        if group.rows.team == nil { group.rows.team = TeamState() }
        groups[key] = group
        if focus == nil { openGroup(church.id) }
    }

    /// The open group's rows leave this phone: its songs, dates, lineups, marks, feed, sync row and shared notes. Songs this person made
    /// for themselves stay. `team` is what the feed shows next: the sample feed after leaving for good, an empty one while another group opens.
    /// `keepingTypedSongs`: songs typed on this phone before there was a group stay, for the group a sign-in finds to take (`syncChurch`).
    mutating func clearRows(team next: TeamState = TeamState(), keepingTypedSongs: Bool = false) {
        let kept = keepingTypedSongs ? currentRows.songs.filter { sync?.songVersions[$0.id] == nil } : []
        let ready = currentRows.readyMarks
        currentRows = GroupRows(songs: kept)
        readyByDate = ready
        readyEvent(.cleared)
        team = next
    }

    /// Sets the open group aside before another opens (or the session ends): its dates are listed from its schedule for Lineup and Calendar,
    /// and a change on its way does not stay on its way as if it were still being sent: it waits again. Opening another group while a
    /// round sends it (`keepingSend`) leaves it on its way: the round owns the group and finishes or refuses it there.
    mutating func setAsideOpenGroup(keepingSend: Bool = false) {
        guard let id = openGroupID, var group = groups[id.uuidString] else { return }
        if !keepingSend { group.rows.sync?.move(.offline) }
        let me = PersonKey.account(group.owner ?? person?.user.id ?? UUID())
        group.dates = (group.rows.services ?? []).compactMap { service in
            let parts = service.roles(of: me, in: group.church.parts)
            return GroupDate(id: service.id, groupID: group.church.id, date: service.date, myPart: parts.first, myParts: parts, kind: service.kind)
        }
        groups[id.uuidString] = group
    }

    /// The groups that are not the current one, by church id: what a person sees listed beside the open group, kept with their rows.
    var parked: [String: ParkedGroup] {
        get { groups.filter { $0.key != currentKey } }
        set {
            var all = newValue
            if let key = currentKey, let group = groups[key] { all[key] = group }
            groups = all
        }
    }

    /// The groups this person can see besides the current one: a group belongs to the person it was saved for, and while nobody is signed in
    /// (a session the server ended) none shows. Their rows stay on the phone, hidden, until the same person signs in again.
    var visibleParked: [String: ParkedGroup] {
        guard let me = person?.user.id else { return [:] }
        return parked.filter { $0.value.owner == nil || $0.value.owner == me }
    }
}

extension ChurchStore {
    /// Every group's schedule for Add my services to Calendar: the open group's and each parked group's, so opening another group
    /// takes none of the first group's events away.
    var calendarGroups: [CalendarGroup] {
        // A parked group's schedule is the dates sync keeps fresh for it (its saved services are a snapshot from when it was parked).
        let parkedGroups = state.visibleParked.values.sorted { $0.church.id.uuidString < $1.church.id.uuidString }.map { group in
            CalendarGroup(
                services: group.dates.compactMap { date -> Service? in
                    // A date saved before `myParts` was kept has an empty list and its one part in `myPart`.
                    let parts = date.myParts.isEmpty ? date.myPart.map { [$0] } ?? [] : date.myParts
                    guard !parts.isEmpty else { return nil }
                    return Service(id: date.id, date: date.date, assignments: Dictionary(parts.map { ($0, me.key) }, uniquingKeysWith: { first, _ in first }))
                }, team: group.teamName ?? SampleChurch.teamName,
                events: group.church.kind == .church ? (group.sync?.events ?? []) : [], church: group.church.name,
                renamedKeys: CalendarGroup.keys(services: group.sync?.renamedServices, events: group.sync?.renamedEvents))
        }
        let open = CalendarGroup(
            services: services, team: teamName, events: churchEvents, church: churchName,
            renamedKeys: CalendarGroup.keys(services: state.sync?.renamedServices, events: state.sync?.renamedEvents))
        return [open] + parkedGroups
    }

    /// The parked group that holds this group song, nil for a song of the open group, a person's own song or one no group holds.
    func parkedGroup(holdingSong id: String) -> UUID? {
        guard state.song(id) == nil else { return nil }
        return state.visibleParked.values.first { $0.songs.contains { $0.id == id } || $0.rows.sync?.catalog.contains { $0.id == id } == true }?.church.id
    }

    /// Queues a change about a song to the group the song belongs to: a tempo, drawing or note on a parked group's song waits in that
    /// group's outbox, and goes to that group's address, never the open group's.
    func enqueue(_ op: OutboxOp, forSong id: String) {
        if let group = parkedGroup(holdingSong: id) {
            inGroup(group) { $0.enqueue(op) }
            onOutboxChange?()
        } else {
            enqueue(op)
        }
    }

    /// Every group this person is in: the open one and the parked ones, by name.
    var groups: [GroupInfo] {
        var all: [GroupInfo] = []
        if let account = state.account, let church = account.church {
            all.append(
                GroupInfo(church: church, members: account.members.count, myPart: account.members.first { $0.userID == account.user.id }?.part, isOpen: true))
        }
        for group in state.visibleParked.values {
            let me = state.account?.user.id
            all.append(GroupInfo(church: group.church, members: group.members.count, myPart: group.members.first { $0.userID == me }?.part, isOpen: false))
        }
        return all.sorted { $0.church.name.localizedCaseInsensitiveCompare($1.church.name) == .orderedAscending }
    }

    /// Two or more groups: Lineup and Groups take the first and fourth tab (PRD 7.2).
    var hasSeveralGroups: Bool { groups.count >= 2 }

    /// Opens another group of this person's: only the id of the open group moves, no row does.
    func open(group id: UUID) {
        guard let account = state.account, account.church?.id != id, let group = state.visibleParked[id.uuidString] else { return }
        setAccount(
            AccountSnapshot(
                user: account.user, church: group.church, teamID: group.teamID, teamName: group.teamName, members: group.members, inviteCode: group.inviteCode))
    }

    /// The group a tapped push is about: the one that holds its date, else the one whose team it names; nil when neither is this person's.
    func group(holdingDate date: String?, team: UUID?) -> UUID? {
        let parked = Array(state.visibleParked.values)
        if let date {
            if let open = state.account?.church?.id, (state.services ?? []).contains(where: { $0.id == date }) { return open }
            if let group = parked.first(where: { ($0.services ?? []).contains { $0.id == date } || $0.dates.contains { $0.id == date } }) {
                return group.church.id
            }
        }
        guard let team else { return nil }
        if let account = state.account, account.teamID == team, let open = account.church?.id { return open }
        return parked.first { $0.teamID == team }?.church.id
    }

    // MARK: Lineup

    /// Every group's coming dates, soonest first, each with its group (PRD screen 27). Dates before today are not listed.
    func lineupDates(now: Date = PLClock.now) -> [LineupDate] {
        reading(.lineups, .groups, .practice, .songs) { _ in untracked { builtLineupDates(now: now) } }
    }

    private func builtLineupDates(now: Date) -> [LineupDate] {
        let start = Calendar.current.startOfDay(for: now)
        return allGroupDates().filter { $0.date.date >= start }.sorted { ($0.date.date, $0.group.church.name) < ($1.date.date, $1.group.church.name) }
    }

    /// The dates before today, newest first, for Lineup's Earlier list and its "All earlier dates" page. `perGroup` keeps only each group's
    /// latest few. A removed date is not on the schedule, so it never shows.
    func earlierDates(perGroup: Int? = nil, now: Date = PLClock.now) -> [LineupDate] {
        reading(.lineups, .groups, .practice, .songs) { _ in untracked { builtEarlierDates(perGroup: perGroup, now: now) } }
    }

    private func builtEarlierDates(perGroup: Int?, now: Date) -> [LineupDate] {
        let start = Calendar.current.startOfDay(for: now)
        var all = allGroupDates().filter { $0.date.date < start }
            .sorted { $0.date.date != $1.date.date ? $0.date.date > $1.date.date : $0.group.church.name < $1.group.church.name }
        if let perGroup {
            var seen: [UUID: Int] = [:]
            all = all.filter {
                seen[$0.group.id, default: 0] += 1
                return seen[$0.group.id]! <= perGroup
            }
        }
        return all
    }

    /// Every date of every group this person is in, the open group's from its own rows and a parked group's from the list kept for Lineup.
    private func allGroupDates() -> [LineupDate] {
        var all: [LineupDate] = []
        for group in groups {
            let dates: [GroupDate]
            if group.isOpen {
                dates = (state.services ?? []).map { service in
                    let songs = state.lineup(for: service.id).entries.compactMap { song($0.songID) }
                    return GroupDate(
                        id: service.id, groupID: group.id, date: service.date, myPart: myPart(in: service), kind: service.kind,
                        songs: songs.count, ready: state.readyMarks.count(of: songs.map(\.id), on: service.id))
                }
            } else {
                dates = state.visibleParked[group.id.uuidString]?.dates ?? []
            }
            all += dates.map { LineupDate(group: group, date: $0) }
        }
        return all
    }

    private func myPart(in service: Service) -> String? {
        let roles = myRoles(in: service)
        return roles.isEmpty ? nil : roles.joined(separator: " and ")
    }

    /// Unsent work in every group: the open one's and each parked group's queued changes and song questions still open, and this
    /// person's away dates changed here and not taken yet. Settings and the sign-out warning read this one count.
    var waitingChangeCount: Int {
        state.queue.count + conflicts.count + (awayUnsent ? 1 : 0)
            + state.visibleParked.values.reduce(0) { $0 + ($1.sync?.outbox.count ?? 0) + ($1.sync?.conflicts.count ?? 0) }
    }

    func applyDates(_ dates: [GroupDate], to id: UUID) { mutate { $0.parked[id.uuidString]?.dates = dates } }

    /// The members the server listed for a group, open or parked. Answers that name a group other than the open one belong to
    /// whichever it was when the request was made, so they go to that group's own rows.
    func applyMembers(_ members: [MemberDTO], to id: UUID) {
        mutate { state in
            // A teammate whose name changed keeps their parts, posts and blocks, which name them by account (PLS-587).
            let members = state.account.map { members.naming($0.user) } ?? members
            if state.account?.church?.id == id {
                state.account?.members = members
            } else {
                state.parked[id.uuidString]?.members = members
            }
        }
    }

    /// A group's new name from the server, for the open group or a parked one. A band's one team carries the band's name, so it is
    /// renamed with it, as the server does.
    func renameGroup(_ id: UUID, to name: String) {
        mutate { state in
            if state.account?.church?.id == id {
                if state.account?.church?.kind == .band, state.account?.teamName == state.account?.church?.name { state.account?.teamName = name }
                state.account?.church?.name = name
            } else if let group = state.parked[id.uuidString] {
                if group.church.kind == .band, group.teamName == group.church.name { state.parked[id.uuidString]?.teamName = name }
                state.parked[id.uuidString]?.church.name = name
            }
        }
    }

    /// A person the server took out of a group leaves its member list here at once; the next refresh reads the server's own list.
    func removeMember(_ userID: UUID, from id: UUID) {
        mutate { state in
            if state.account?.church?.id == id {
                state.account?.members.removeAll { $0.userID == userID }
            } else {
                state.parked[id.uuidString]?.members.removeAll { $0.userID == userID }
            }
        }
    }

    /// The songs the server lists for a group that is not open, so Library shows them without opening the group. An open group keeps
    /// its own rows (sync owns them); a group that has left the list is ignored.
    func applyParkedSongs(_ dtos: [SongDTO], to id: UUID) {
        mutate { state in
            guard state.parked[id.uuidString] != nil else { return }
            // An archived song stays while one of this group's setlists plays it, as applyChanges keeps it for the open group.
            let usedHere = Set((state.parked[id.uuidString]?.lineups ?? [:]).values.flatMap { $0.entries.map(\.songID) })
            let live = dtos.filter { !$0.starter && $0.deletedAt == nil && (!$0.archived || usedHere.contains($0.id.uuidString)) }
            // A song this person changed or removed in the parked group and has not sent yet stays as they left it (and keeps its version).
            let unsent = Set(
                (state.parked[id.uuidString]?.sync?.outbox ?? []).compactMap { op -> String? in
                    switch op {
                    case .song(let song), .removeSong(let song): song
                    default: nil
                    }
                })
            let held = (state.parked[id.uuidString]?.songs ?? []).filter { unsent.contains($0.id) }
            var songs = live.filter { !unsent.contains($0.id.uuidString) }.map { state.song(from: $0) }
            songs += held
            var sync = state.parked[id.uuidString]?.sync ?? SyncState(churchID: id)
            let kept = sync.songVersions.filter { unsent.contains($0.key) }
            sync.songVersions = Dictionary(live.map { ($0.id.uuidString, $0.version) }, uniquingKeysWith: { $1 }).merging(kept) { _, mine in mine }
            state.parked[id.uuidString]?.songs = songs
            state.parked[id.uuidString]?.sync = sync
        }
    }

    // MARK: Server's list

    /// What `GET churches` says: a group the server no longer lists leaves this device; one it lists that this device has not seen is
    /// parked empty until it is opened.
    func reconcileGroups(_ churches: [ChurchDTO]) {
        let ids = Set(churches.map(\.id))
        let lostOpen = state.account?.church.map { !ids.contains($0.id) } ?? false
        mutate { state in
            if lostOpen { state.forgetOpenGroup() }
            for id in (state.parked).keys where UUID(uuidString: id).map({ !ids.contains($0) }) ?? true {
                state.parked[id] = nil
                state.groupGuide[id] = nil
            }
            for church in churches.map { state.keepingLook($0) } {
                if state.account?.church?.id == church.id {
                    state.account?.church?.handle(.listed(blocked: church.blocked))
                    continue
                }
                if state.parked[church.id.uuidString] != nil {
                    state.parked[church.id.uuidString]?.church = church
                    continue
                }
                var all = state.parked
                all[church.id.uuidString] = ParkedGroup(church: church, owner: state.account?.user.id)
                state.parked = all
            }
            state.move(.groupsRead(hasGroups: !churches.isEmpty))
        }
        // The person was taken out of the open group but is in others: the next one opens, as when they leave it themselves.
        if lostOpen, let next = groups.first { open(group: next.id) }
    }

    /// The owner blocked the open group: its rows and unsent changes stay here, and nothing is sent until the server's list says it is open again.
    var openGroupBlocked: Bool { state.account?.church?.blocked == true }

    /// A route under the open group answered that it is blocked, before the list said so.
    func openGroupRefused() {
        guard state.account?.church != nil, !openGroupBlocked else { return }
        mutate { $0.account?.church?.handle(.refused) }
    }

    /// This person left a group, or the server no longer lists it: its rows leave this device. Their own songs and settings stay.
    func removeGroup(_ id: UUID) {
        if state.account?.church?.id == id {
            leaveSync()
            mutate { $0.forgetOpenGroup() }
            if let next = groups.first { open(group: next.id) }
        } else {
            mutate { $0.parked[id.uuidString] = nil }
        }
        mutate { $0.groupGuide[id.uuidString] = nil }
    }
}

extension ChurchState {
    /// The open group is gone from the server: its rows leave, and the account stays without a church.
    mutating func forgetOpenGroup() {
        guard let church = account?.church else { return }
        groupGuide[church.id.uuidString] = nil
        clearRows(team: TeamState(posts: SampleTeam.posts(now: PLClock.now)))
        // What stays on the phone with no group is what clearing left: the sample feed, no dates, no songs of a group.
        looseRows = currentRows
        groups[church.id.uuidString] = nil
        openGroup(nil)
        move(.lostOpenGroup)
    }
}

// MARK: Library and Add song

/// Where Add song puts a new song.
enum AddTarget: Hashable {
    case mine
    case group(UUID)
}

extension ChurchStore {
    /// Adds a song to the target a run or editor took when it started. `add(_:)` reads the store's own target, so it is set just before the save.
    @discardableResult
    func add(_ song: Song, to target: AddTarget) -> Bool {
        addTarget = target
        return add(song)
    }
}

extension ChurchStore {
    /// The songs this phone lists, the open group's, this person's own and the starter songs, each with its owner (PRD screen 10).
    var openLibrarySongs: [LibrarySong] { reading(.songs, .groups) { _ in untracked { builtOpenLibrarySongs } } }

    private var builtOpenLibrarySongs: [LibrarySong] {
        let open = state.account?.church?.name ?? ""
        let openID = state.account?.church?.id
        return state.listedSongs.map { song -> LibrarySong in
            let mine = song.own == true
            let group = !mine && !song.starter && !song.isCatalog
            let owner: LibraryOwner = mine ? .mine : song.starter ? .starter : song.isCatalog ? .catalog : .group(open)
            return LibrarySong(song: song, owner: owner, groupID: group ? openID : nil)
        }.ownFirst()
    }

    /// Every song this person can see, across all their groups, each with its owner (PRD screen 10). Songs of a group that is not open show as
    /// the group last saved them. The licensed catalog is one list for every church, so a catalog song shows once, from whichever church
    /// group holds it first.
    var librarySongs: [LibrarySong] { reading(.songs, .groups) { _ in untracked { builtLibrarySongs } } }

    private var builtLibrarySongs: [LibrarySong] {
        var all = openLibrarySongs
        var listed = Set(all.map(\.song.id))
        let now = PLClock.now
        for group in state.visibleParked.values.sorted(by: { $0.church.name < $1.church.name }) {
            all += group.songs.filter { $0.archived != true }.map { LibrarySong(song: $0, owner: .group(group.church.name), groupID: group.church.id) }
            let catalog = (group.rows.sync?.catalog ?? []).filter { $0.archived != true && $0.licence?.isRunning(at: now) != false && !listed.contains($0.id) }
            all += catalog.map { LibrarySong(song: $0, owner: .catalog, groupID: nil) }
            listed.formUnion(catalog.map(\.id))
        }
        return all.ownFirst()
    }

    /// The groups a new song can go to: the ones this person leads, since only a leader adds to a group's library.
    var groupsToAddTo: [GroupInfo] { groups.filter { $0.church.role.isLeader } }

    /// Gives a group its own copy of a song of this person's (PRD L): the copy is the group's, and the original stays Mine. The original
    /// keeps a link to the copy, so a setlist of that group plays this copy when the song is picked again (PLS-517).
    @discardableResult
    func copyToGroup(_ songID: String, group id: UUID) -> Song? {
        guard let original = state.customSongs.first(where: { $0.id == songID && $0.own == true }) else { return nil }
        guard let copy = addGroupCopy(of: original, group: id) else { return nil }
        mutate { state in
            guard let i = state.customSongs.firstIndex(where: { $0.id == songID && $0.own == true }) else { return }
            state.customSongs[i].groupCopies = (state.customSongs[i].groupCopies ?? [:]).merging([id.uuidString: copy.id]) { _, new in new }
            state.customSongs[i].changedAt = Self.now()
        }
        return copy
    }

    /// Adds a copy of a song as the group's own: an id of its own, no owner mark, no links to other copies and never a Songbook song, so
    /// the group can edit or delete it and the server sends it to every member. Add song's target is left as it was. nil when `add`
    /// refuses it (the limit).
    func addGroupCopy(of song: Song, group id: UUID) -> Song? {
        let previous = addTarget
        addTarget = .group(id)
        defer { addTarget = previous }
        var copy = song
        copy.id = "copy-\(UUID().uuidString.prefix(8).lowercased())"
        copy.starter = false
        copy.own = nil
        copy.groupCopies = nil
        return add(copy) ? copy : nil
    }

    /// The open group's copy of a song of this person's, while the group still lists it; nil for any other song.
    func groupCopy(of songID: String) -> Song? {
        guard let group = state.account?.church?.id, let own = state.customSongs.first(where: { $0.id == songID && $0.own == true }),
            let linked = own.groupCopies?[group.uuidString]
        else { return nil }
        let id = state.currentSongID(linked)
        return state.customSongs.first { $0.id == id && $0.own != true && $0.archived != true }
    }

    /// The song a date's setlist in the open group plays for `songID`. A song of this person's own never goes into a group's setlist
    /// itself, or the setlist's sync would make it the group's (PLS-517): it plays as the group's copy, the one made before or a new
    /// one, as Add to a group makes. Any other song plays as itself. nil only when no copy can be made.
    func setlistSongID(for songID: String) -> String? {
        guard state.customSongs.contains(where: { $0.id == songID && $0.own == true }) else { return songID }
        if let copy = groupCopy(of: songID) { return copy.id }
        guard let group = state.account?.church?.id else { return nil }
        return copyToGroup(songID, group: group)?.id
    }

    /// Add from library in a date's setlist editor: every song not yet in the setlist. A song of this person's own whose group's copy
    /// is listed, or already in the setlist, is left out: the group's copy stands for it.
    func setlistChoices(besides lineup: Lineup) -> [Song] {
        songs.filter { song in !lineup.contains(song.id) && (song.own != true || groupCopy(of: song.id) == nil) }
    }

    /// A date's setlist the open group's server is about to receive: each song of this person's own in it is swapped for the group's
    /// copy, so the song is never sent to the group as a song of the group's (PLS-517). A setlist saved by an earlier version can hold one.
    /// A song the setlist then holds twice keeps its first place; that is the only entry the swap removes. An own song no copy can be
    /// made for stays in the setlist on the phone, as it was, and the next save of the setlist tries the copy again. A copy made here
    /// goes with the setlist's save, which sends every song the server does not know yet, so its own queued save is dropped rather
    /// than sent a second time.
    func swapOwnSongsForGroupCopies(in serviceID: String) {
        let serviceID = state.currentServiceID(serviceID)
        let lineup = state.lineup(for: serviceID)
        guard lineup.entries.contains(where: { entry in state.customSongs.contains { $0.id == entry.songID && $0.own == true } }) else { return }
        let songsBefore = Set(state.customSongs.map(\.id))
        var swapped = lineup
        var seen = Set<String>()
        swapped.entries = lineup.entries.compactMap { entry in
            var entry = entry
            let id = setlistSongID(for: entry.songID) ?? entry.songID
            guard seen.insert(id).inserted else { return nil }
            entry.songID = id
            return entry
        }
        let made = Set(state.customSongs.map(\.id)).subtracting(songsBefore)
        mutate { state in
            var lineups = state.lineups ?? [:]
            lineups[serviceID] = swapped
            state.lineups = lineups
            state.sync?.move(.discard { op in made.contains { op == .song($0) } })
        }
    }
}

// MARK: Pictures and tests

extension ChurchStore {
    #if DEBUG || PL_SPEED
        /// Ruth Jansen, a drummer in New Life Church (open) and in The Wanderers, a band (parked), with coming dates in both, a song of her own and
        /// one song in each group. PRD 7.9's story; `-plState groups=2` runs it. New Life's Sundays follow the band's first gig, so Lineup shows
        /// Friday's gig above Sunday's service (PRD journey 12) whatever day of the week it runs.
        func seedTwoGroups(now: Date = PLClock.now, repro: String? = nil) {
            let me = UUID(uuidString: "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A")!
            let churchID = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
            let bandID = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
            let churchTeam = UUID(uuidString: "3B0481C8-C4FA-45E4-A5F3-32083E14130E")!
            let bandTeam = UUID(uuidString: "7E0481C8-C4FA-45E4-A5F3-32083E14130E")!
            let calendar = Calendar.current
            /// The first `weekday` after the day of `after` (today unless given), `weeks` weeks on.
            func next(_ weekday: Int, hour: Int, minute: Int = 0, weeks: Int = 0, after: Date? = nil) -> Date {
                let start = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
                let day =
                    calendar.nextDate(after: calendar.startOfDay(for: after ?? now), matching: DateComponents(weekday: weekday), matchingPolicy: .nextTime)
                    ?? start
                let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
                return calendar.date(byAdding: .day, value: 7 * weeks, to: at) ?? at
            }
            // Test seed: `repro=leads` makes this person the leader of both groups, so Add song offers each as a place to add to (PLS-1204).
            let role: ServerRole = repro == "leads" ? .leader : .member
            let newLife = ChurchDTO(id: churchID, name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: role, kind: .church)
            let wanderers = ChurchDTO(id: bandID, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: role, kind: .band)
            let sam = UUID()
            let anna = UUID()
            // Test seed: `repro=same-name` names this person and a second member of New Life "Member", as the server names everyone whose
            // sign-in carried no name (PLS-587): the second plays keys on the coming Sunday, and each has a post on the feed.
            let sameName = repro == "same-name"
            let other = UUID(uuidString: "0DDD0DDD-4019-42AF-B2B2-5CA463ED2D9A")!
            let myName = sameName ? "Member" : "Ruth Jansen"
            let user = UserDTO(id: me, displayName: myName, ageConfirmed16: true)
            var churchMembers = [
                MemberDTO(userID: anna, displayName: "Anna Visser", role: .leader, teamIDs: [churchTeam], part: "Keys"),
                MemberDTO(userID: me, displayName: myName, role: .member, teamIDs: [churchTeam], part: "Drums"),
            ]
            if sameName { churchMembers.append(MemberDTO(userID: other, displayName: "Member", role: .member, teamIDs: [churchTeam], part: "Keys")) }
            let bandMembers = [
                MemberDTO(userID: sam, displayName: "Sam Mulder", role: .churchAdmin, teamIDs: [bandTeam], part: "Guitar"),
                MemberDTO(userID: UUID(), displayName: "Lotte Smit", role: .member, teamIDs: [bandTeam], part: "Vocals"),
                MemberDTO(userID: UUID(), displayName: "Bram de Wit", role: .member, teamIDs: [bandTeam], part: "Bass"),
                MemberDTO(userID: me, displayName: myName, role: .member, teamIDs: [bandTeam], part: "Drums"),
            ]
            let churchSong = Song(
                id: "11111111-1111-1111-1111-111111111111", title: "Great Is Thy Faithfulness", artist: "Thomas Chisholm", key: "D", time: "4/4", bpm: 72,
                chordPro: "{start_of_verse: Verse 1}\n[D]Great is Thy [G]faithfulness, O God my [D]Father\n{end_of_verse}")
            let bandSong = Song(
                id: "22222222-2222-2222-2222-222222222222", title: "House of the Rising Sun", artist: "Traditional", key: "Am", time: "6/8", bpm: 76,
                chordPro: "{start_of_verse: Verse 1}\nThere is a [Am]house in New [C]Orleans\n{end_of_verse}")
            let mine = Song(
                id: "own-wayfaring", title: "Wayfaring Stranger (my version)", artist: "Traditional", key: "Em", time: "4/4", bpm: 72,
                chordPro: "{start_of_verse: Verse 1}\nI'm a [Em]poor wayfaring [Am]stranger\n{end_of_verse}", own: true)
            var sync = SyncState(churchID: churchID)
            sync.songVersions[churchSong.id] = 1
            var band = ParkedGroup(church: wanderers, teamID: bandTeam, teamName: "The Wanderers", members: bandMembers)
            band.songs = [bandSong]
            let gig = next(6, hour: 20, minute: 30)
            band.dates = [
                GroupDate(id: "gig-1", groupID: bandID, date: gig, myPart: "Drums", kind: .gig, songs: 6, ready: 2),
                GroupDate(id: "reh-1", groupID: bandID, date: next(3, hour: 19, minute: 30, weeks: 1), myPart: "Drums", kind: .rehearsal, songs: 4, ready: 0),
                GroupDate(id: "gig-2", groupID: bandID, date: next(7, hour: 18, weeks: 2), myPart: "Drums", kind: .gig, songs: 0, ready: 0),
            ]
            band.services = [
                Service(id: "gig-1", date: gig, assignments: ["Drums": .account(me)], kind: .gig, place: "The Rusty Anchor"),
                Service(id: "reh-1", date: band.dates[1].date, kind: .rehearsal),
                Service(id: "gig-2", date: band.dates[2].date, kind: .gig),
            ]
            band.sync = SyncState(churchID: bandID)
            band.sync?.songVersions[bandSong.id] = 1
            var sundays = [
                Service(
                    id: "sun-1", date: next(1, hour: 10, after: gig),
                    assignments: sameName ? ["Drums": .account(me), "Keys": .account(other)] : ["Drums": .account(me)]),
                Service(id: "sun-2", date: next(1, hour: 10, weeks: 1, after: gig)),
            ]
            // Test seed: `repro=church-*` puts New Life's Sunday today at 10:00 with nobody assigned, so it tops Lineup
            // as in the report; `church-songs` gives it one song, `church-missing` one song id the library does not hold.
            var lineups: [String: Lineup]?
            if let repro, repro.hasPrefix("church") {
                sundays[0] = Service(id: "sun-1", date: calendar.date(bySettingHour: 10, minute: 0, second: 0, of: now) ?? now)
                if repro == "church-songs" { lineups = ["sun-1": Lineup(entries: [LineupEntry(songID: churchSong.id)])] }
                if repro == "church-missing" { lineups = ["sun-1": Lineup(entries: [LineupEntry(songID: "33333333-3333-3333-3333-333333333333")])] }
                if repro == "church-serving" { sundays[0].assignments = ["Drums": .account(me)] }
            }
            let feed =
                sameName
                ? TeamState(posts: [
                    Post(
                        id: "0DDD0001-4019-42AF-B2B2-5CA463ED2D9A", kind: .post, author: "Member", authorKey: .account(other), body: "See you Sunday",
                        createdAt: now.addingTimeInterval(-3_600)),
                    Post(
                        id: "0DDD0002-4019-42AF-B2B2-5CA463ED2D9A", kind: .post, author: "Member", authorKey: .account(me), body: "Thank you all for tonight",
                        createdAt: now.addingTimeInterval(-7_200)),
                ]) : nil
            mutate {
                $0.justMe = true
                $0.account = AccountSnapshot(user: user, church: newLife, teamID: churchTeam, teamName: "Sunday band", members: churchMembers)
                $0.customSongs = [churchSong, mine]
                $0.sync = sync
                $0.services = sundays
                $0.lineups = lineups
                $0.parked = [bandID.uuidString: band]
                if let feed { $0.team = feed }
            }
        }
    #endif

    #if DEBUG
        /// `earlier=1`: three past Sundays of New Life Church, each with a song, and a past gig of The Wanderers, so Lineup's Earlier list has
        /// something to show. Run after `seedTwoGroups`.
        func seedEarlierDates(now: Date = PLClock.now) {
            let calendar = Calendar.current
            func last(_ weekday: Int, hour: Int, minute: Int = 0, weeks: Int = 0) -> Date {
                let day =
                    calendar.nextDate(
                        after: calendar.startOfDay(for: now), matching: DateComponents(weekday: weekday), matchingPolicy: .nextTime, direction: .backward)
                    ?? now
                let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
                return calendar.date(byAdding: .day, value: -7 * weeks, to: at) ?? at
            }
            let bandID = "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"
            let me = PersonKey.account(UUID(uuidString: "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A")!)
            let past = (0..<3).map { Service(id: "sun-past-\($0 + 1)", date: last(1, hour: 10, weeks: $0), assignments: $0 == 0 ? ["Drums": me] : [:]) }
            let gig = Service(id: "gig-past-1", date: last(6, hour: 20, minute: 30), assignments: ["Drums": me], kind: .gig, place: "The Rusty Anchor")
            mutate {
                $0.services = ($0.services ?? []) + past
                var lineups = $0.lineups ?? [:]
                for service in past { lineups[service.id] = Lineup(entries: [LineupEntry(songID: "11111111-1111-1111-1111-111111111111")]) }
                $0.lineups = lineups
                if var band = $0.parked[bandID] {
                    band.services = (band.services ?? []) + [gig]
                    band.lineups = [gig.id: Lineup(entries: [LineupEntry(songID: "22222222-2222-2222-2222-222222222222")])]
                    band.dates += [GroupDate(id: gig.id, groupID: UUID(uuidString: bandID)!, date: gig.date, myPart: "Drums", kind: .gig, songs: 1, ready: 0)]
                    $0.parked[bandID] = band
                }
            }
        }
    #endif

    #if DEBUG
        /// `lastused=1` (after `earlier=1`): this person leads New Life Church, whose last service used Great Is Thy Faithfulness and whose
        /// third-last used "Wayfaring Stranger (my version)", so the setlist editor for the next Sunday shows one amber and one grey mark.
        func seedLastUsed() {
            mutate {
                $0.account?.church?.role = .leader
                $0.lineups?["sun-past-3"] = Lineup(entries: [LineupEntry(songID: "own-wayfaring")])
            }
        }
    #endif
}

extension ChurchStore {
    /// The groups, the open one and each parked one of this person, that hold changes waiting to be sent.
    var groupsWithWaitingChanges: [UUID] {
        var ids: [UUID] = []
        if let open = state.account?.church?.id, state.sync?.outbox.isEmpty == false, !openGroupBlocked { ids.append(open) }
        for (key, group) in state.visibleParked where group.sync?.outbox.isEmpty == false && !group.church.blocked {
            if let id = UUID(uuidString: key) { ids.append(id) }
        }
        return ids
    }
}
