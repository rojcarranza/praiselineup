import Domain
import Foundation

/// The offline store's side of syncing (backend piece 6): every edit is saved here first and queued in the outbox; what the server
/// answers is merged back in. Nothing here touches the network (`SyncEngine` does), so every screen reads the store as before and
/// stage mode never waits for Wi-Fi. Without a church on the server (sample data, first run) none of this runs.
extension Store {
    /// Whether this device keeps a church that lives on the server.
    var isSynced: Bool { groupStore.isSynced }
    var outbox: Outbox { reading(.syncQueue) { $0.sync?.outbox ?? Outbox() } }
    var conflicts: [SongConflict] { reading(.syncQueue) { $0.sync?.conflicts ?? [] } }
    /// When the last sync round ended. Reading it follows `syncStamp`, which moves each round, so a page that shows it stays current.
    var lastSyncedAt: Date? {
        _ = syncStamp.rounds
        return reading(.syncBookkeeping) { $0.sync?.lastSyncedAt }
    }
    var lastRefusal: String? { reading(.syncQueue) { $0.sync?.lastRefusal } }
    var since: Date? { reading(.syncBookkeeping) { $0.sync?.since } }
    var myUserID: UUID? { contentState.account?.user.id }

    // MARK: Starting and stopping

    /// Called when the signed-in church is known. A different church starts a fresh copy; the same one keeps its outbox.
    func syncChurch(_ churchID: UUID, isLeader: Bool) {
        guard state.sync?.churchID != churchID else { return }
        mutate { state in
            state.clearRows(keepingTypedSongs: true)
            state.sync = SyncState(churchID: churchID)
        }
        // Songs typed on this device before there was a church go to it, when this person may add songs.
        if isLeader {
            let typedHere = state.customSongs.filter { $0.own != true }.map(\.id)
            for id in typedHere { enqueue(.song(id)) }
        }
    }

    // MARK: The outbox

    /// Queues a change for the server. The same change queued twice stays one entry, in its first place, unless that entry is being
    /// sent: its request was built before this edit, and the pull after it would put the server's older copy over the edit.
    func enqueue(_ op: OutboxOp) {
        // One that waits because its answer was lost moves too: made again, it is a new save (`UnansweredSave`).
        guard isSynced, !outbox.waiting.contains(op) || state.sync?.unanswered?.op == op else { return }
        mutate { $0.sync?.move(.enqueue(op)) }
        onOutboxChange?()
    }

    /// Queues a change that must go after every other: one already waiting gives up its earlier place.
    func enqueueLast(_ op: OutboxOp) {
        guard isSynced else { return }
        mutate {
            $0.sync?.move(.discard { $0 == op })
            $0.sync?.move(.enqueue(op))
        }
        onOutboxChange?()
    }

    /// Takes back a change still waiting. The one on its way is never taken back. Says whether there was one.
    @discardableResult
    func cancel(_ op: OutboxOp) -> Bool {
        guard outbox.waiting.contains(op) else { return false }
        mutate { $0.sync?.move(.discard { $0 == op }) }
        return true
    }

    /// Takes back the end of a leader's set still waiting on this date, and says which run it ended. The one on its way is never taken back.
    /// Two wait only when the older one's send stopped while the next run played; the older one stays, since the server may still hold that run.
    func takeBackLiveEnd(on date: String) -> LiveRun? {
        for case .liveEnd(date, let run) in outbox.waiting.reversed() {
            cancel(.liveEnd(date, run: run))
            return LiveRun(name: run)
        }
        return nil
    }

    /// Starts the next waiting change and answers it, or nil when none waits (or this device has no church).
    func beginSending() -> OutboxOp? {
        guard isSynced else { return nil }
        mutate { $0.sync?.move(.begin) }
        guard let op = outbox.sending else { return nil }
        if case .post(let id) = op { mutate { $0.movePost(id, .sendStarted) } }
        // A new event's first save may reach the server without the answer reaching the phone: remember it was started.
        if case .event(let id) = op, !GroupEvent.isServerID(id) {
            mutate { state in
                state.sync?.firstSave(.start(.event, key: id), for: id)
                state.moveEvent(id, .sendStarted)
            }
        }
        return op
    }

    /// The server has the change on its way. It is taken off as itself: sending it can rename what it names, and a change queued while it
    /// was on its way stays.
    func finishSending() { mutate { $0.sync?.move(.finish) } }

    /// The send stopped and the change was not taken (offline, a server fault, update required): it waits again, where `Outbox.after` puts it.
    func sendStopped() { mutate { $0.sync?.move(.offline) } }

    /// The server refused the change on its way for good (this person may not, or it is gone): drop it and say so. The pull asks only for what
    /// changed since the last one, so `since` is cleared and the next pull reads the whole group once, which brings the server's copy back.
    /// The refusal line stays until a round ends with nothing refused (`clearRefusal`).
    func refuseSending(because message: String) {
        switch outbox.sending {
        case .publish(let id)?:
            let current = state.currentServiceID(id)
            mutate { $0.setlistEvent(.publishRefused, for: current) }
        case .lineup(let id)?:
            lineupRefused(state.currentServiceID(id))
        case .post(let id)?:
            // The post stays on its author's feed, marked, with Try again and Delete.
            mutate { $0.movePost(id, .refused(message)) }
        case .removeSong(let id)?:
            showAgain(id)
        case .song(let id)?:
            // A song save that archives is a removal a setlist used.
            if song(id)?.archived == true { showAgain(id) }
        case .removePost(let id)?:
            // The server still has the post, so the feed shows it again.
            mutate { $0.team?.removed.remove(id) }
        case .event(let id)?:
            // An event deleted while its first save was on the way has nothing left to delete. One without a server id stays
            // on its leader's Schedule, marked, with Edit and Delete: when an earlier send did reach the server, the pull lists that copy
            // beside it. One with a server id goes back to the server's copy with the pull.
            mutate {
                $0.sync?.firstSave(.refused(message), for: id)
                if !GroupEvent.isServerID(id) { $0.moveEvent(id, .refused(message)) }
            }
        default:
            break
        }
        mutate {
            $0.sync?.move(.refuse)
            $0.noteRefusal(message)
        }
    }

    /// The server refused part of the change on its way for good, and the rest still goes: it is said at once, since the next request may find
    /// no connection.
    func partRefused(because message: String) { mutate { $0.noteRefusal(message) } }

    /// A new song or date was refused, by the server or by the phone itself: it stays here, marked Not sent (`SyncState.refusedDates`,
    /// `refusedSongs`). Told where it is sent and not by the change on its way, as an event's is (`refuseSending`), because a setlist sends its
    /// new date and its new songs first.
    func firstSaveRefused(_ id: String, because message: String) { mutate { $0.sync?.firstSave(.refused(message), for: id) } }

    /// The server refused an edit of a date's setlist for good. A newer edit waiting to go carries the whole setlist, so its publish still goes.
    func lineupRefused(_ id: String) {
        if !outbox.waiting.contains(.lineup(id)) { holdPublish(of: id) }
    }

    /// The server refused these words of a date for good. The script note and the link are what a publish shows the team, so one waiting is
    /// held, unless the refused words were edited again since: those still go, before it.
    func dateRefused(_ change: DateChange, for id: String) {
        dateHeard(change, for: id)
        let lost = change.words.intersection([.scriptNote, .link]).subtracting(state.sync?.unsentDateWords[id] ?? [])
        if !lost.isEmpty { holdPublish(of: id) }
    }

    /// Takes back a publish waiting behind an edit the server refused. It would say the team has the edit, and could show them another
    /// leader's that nobody published.
    private func holdPublish(of id: String) {
        guard cancel(.publish(id)) else { return }
        mutate { $0.setlistEvent(.publishRefused, for: id) }
    }

    /// A removal the server refused: the song shows in the library again, unless a setlist plays it (then it stays archived).
    private func showAgain(_ id: String) {
        guard !isUsed(id), let i = state.customSongs.firstIndex(where: { $0.id == id }) else { return }
        mutate { $0.customSongs[i].archived = nil }
    }

    /// A round ended with nothing refused: the line in Settings that says a change was not taken goes.
    func clearRefusal() {
        guard state.sync?.lastRefusal != nil else { return }
        mutate { $0.sync?.lastRefusal = nil }
    }

    /// A pull whose answer was taken and whose round ended: the next one may ask only for what changed (`SyncState.readsOnlyChanges`).
    func recordSync(at date: Date, since: Date?) {
        // Only the sync bookkeeping area changes: a reader of `state` is not registered for it, so no screen but Settings' sync line is redrawn (PLS-567).
        mutate {
            $0.sync?.lastSyncedAt = date
            $0.sync?.removedSongsRead = true
            // No `since` means a date was left out of the answer, and that one still holds what an older app kept.
            guard let since else { return }
            $0.sync?.since = since
            $0.sync?.plannedValuesRead = true
        }
        syncStamp.rounds += 1
    }

    // MARK: People and this Sunday

    /// The name a person reads for a key: a member's current name, or the name of a person without the app or of the sample band. nil for
    /// a member no longer in the group.
    func name(of person: PersonKey) -> String? { contentState.name(of: person) }

    /// The name a person reads for a part of a date. The server keeps only the id of a member who left, so a date that has started says that
    /// somebody served; on one still to come the part is free (nil).
    func name(of person: PersonKey, on date: Date) -> String? {
        name(of: person) ?? (date < PLClock.now ? String(localized: "Former member") : nil)
    }

    /// The line under a teammate's name on the feed: their church role.
    func role(of person: PersonKey) -> String? {
        switch person {
        case .name(let name): isSynced ? nil : SampleTeam.role(of: name).map(plRoleText)
        case .account(let id): contentState.account?.members.first { $0.userID == id }.map { plRoleText($0.role.detail(in: kind, part: $0.part)) }
        }
    }

    /// Everyone the leader can put on a service: the church's members when there is a church, else the sample band.
    /// Members come first, by account, then the people who serve without the app, by name.
    var assignablePeople: [Member] {
        guard isSynced else { return SampleGroup.people + SampleGroup.extraPeople.map { Member(name: $0, role: "") } }
        let members = people
        let names = Set(members.map(\.name))
        return members + peopleWithoutApp.map(\.displayName).filter { !names.contains($0) }.map { Member(name: $0, role: "") }
    }

    /// People who serve without the app and have no member linked yet.
    var peopleWithoutApp: [PersonDTO] { contentState.peopleWithoutApp }

    /// Whether this name can go to a new person: it is not empty and no member or other person has it.
    func canAddPerson(_ name: String, excluding: String? = nil) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let nameLower = name.lowercased()
        let excludingLower = excluding?.lowercased()
        return !name.isEmpty && name.count <= 80
            && !assignablePeople.contains {
                $0.name.lowercased() == nameLower && $0.name.lowercased() != excludingLower
            }
    }

    func applyPerson(_ dto: PersonDTO, renamedFrom old: String? = nil) {
        mutate { state in
            state.applyPeople([dto])
            if let old, old != dto.displayName { state.renameAssignments(from: .name(old), to: .name(dto.displayName)) }
        }
    }

    func removePerson(_ person: PersonDTO) {
        mutate { state in
            state.markRemoved(person)
            state.clearAssignments(of: .name(person.displayName))
        }
    }

    /// A leader linked the person to a member: the member now holds every date the person did, and the person leaves the list.
    func linked(_ dto: PersonDTO, toMember member: UUID, was old: String) {
        mutate { state in
            state.applyPeople([dto])
            state.renameAssignments(from: .name(old), to: .account(member))
        }
    }

    /// A service's leader by first name; before there is a church a service with none set falls to the sample leader, and on the server it stays nil.
    func leaderFirstName(of service: GroupDate) -> String? {
        let name = service.member(for: DateRole.leader.rawValue).flatMap(name(of:)) ?? (isSynced ? nil : SampleGroup.scriptNote.from)
        return name?.split(separator: " ").first.map(String.init)
    }

    /// Who this person tells when they can't make a service: its leader by first name, or "the leader" when none is set or they lead it themselves.
    func leaderToTell(about service: GroupDate) -> String {
        myRoles(in: service).contains(DateRole.leader.rawValue)
            ? String(localized: "the leader") : leaderFirstName(of: service) ?? String(localized: "the leader")
    }

    /// The newest announcement on the feed, for This Sunday's banner; the sample one before there is a church.
    var announcement: (id: String, from: String, text: String)? {
        guard isSynced else { return (SampleGroup.announcementID, SampleGroup.announcement.from, SampleGroup.announcement.text) }
        return feed().first { $0.kind == .announcement }.map { ($0.id, authorName(of: $0), $0.body) }
    }

    /// Closed means this post id: the same words posted again are a new announcement and show.
    var showsAnnouncement: Bool { announcement.map { !team.closedAnnouncements.contains($0.id) } ?? false }
    func dismissAnnouncement() {
        if let id = announcement?.id {
            mutate {
                var t = $0.team ?? TeamState()
                t.closedAnnouncements.insert(id)
                $0.team = t
            }
        }
    }

    // MARK: Merging what the server said

    /// The server's copy of a song just saved; a new song's local id becomes the server's.
    func applySaved(_ dto: SongDTO, replacing localID: String) {
        let named = songsNamedByKey()
        mutate { $0.applySaved(dto, replacing: localID) }
        if localID != dto.id.uuidString { songIDChanged(localID, to: dto.id.uuidString) }
        followKeyNames(from: named)
    }

    /// The one place a song's id change reaches what the state does not hold: Listen's device keys and a recording playing under the old id.
    private func songIDChanged(_ old: String, to new: String) {
        DeviceKeys.renameSong(from: old, to: new, in: listenDefaults)
        onSongRenamed?(old, new)
    }

    /// `body` is what this send carries, kept with the key: it tells an edit made here since from another leader's (`applySongSaved`).
    func songClientID(for localID: String, sending body: SongBody) -> String { firstSaveKey(.song, for: localID, song: body) }
    func sundayClientID(for localID: String) -> String { firstSaveKey(.sunday, for: localID) }

    /// The key a new song's or Sunday's first save goes with, saved before it is sent, so a send repeated after a timeout or a kill says it is the same save.
    private func firstSaveKey(_ kind: FirstSave.Kind, for localID: String, song: SongBody? = nil) -> String {
        let key = state.sync?.firstSaves[localID]?.key ?? UUID().uuidString
        mutate { $0.sync?.firstSave(.start(kind, key: key, song: song), for: localID) }
        return key
    }

    /// The server's answer to a new song's first save. A save sent again is answered with the song the server holds, so words edited here
    /// since the first send go as a change, and so does taking it out of the library here. Where nobody edited it here, other words are another
    /// leader's: they are taken without asking.
    func applySongSaved(_ dto: SongDTO, replacing localID: String) {
        let mine = song(localID)
        let body = mine.map { state.songBody($0, baseVersion: nil) }
        // Read from the phone's own songs: a retired starter song is archived in the app itself, and a church that uses one lists it.
        let removedHere = state.customSong(localID)?.archived == true
        let unedited = body.map { state.sync?.firstSaves[localID]?.isUnedited($0) == true } ?? true
        applySaved(dto, replacing: localID)
        // A removal queued as a delete follows this answer by itself; one that archives the song has only this save to carry it.
        let stillListed = removedHere && !dto.archived && !state.hasPending(.removeSong(dto.id.uuidString))
        guard let mine, let body, stillListed || !body.isSaved(in: dto) else { return }
        let id = dto.id.uuidString
        if unedited {
            // The person's own marks sit on the chart as it was.
            reconcileMarks(id, since: mine.chordPro)
        } else {
            let named = songsNamedByKey()
            mutate { $0.keepEdit(mine, over: dto) }
            enqueue(.song(id))
            followKeyNames(from: named)
        }
    }

    /// A bundled hymn becomes a church song when a lineup first uses it (the server's starter library has no seed data yet).
    func markAdopted(_ bundledID: String) { mutate { $0.sync?.adopted.insert(bundledID) } }

    /// A catalog song never stands in the starter library: a non-empty list here replaces the Songbook the app carries.
    func applyStarters(_ dtos: [SongDTO]) {
        let songs = dtos.filter { $0.deletedAt == nil && ($0.licensor ?? "").isEmpty }.map { dto -> Song in
            var s = state.song(from: dto)
            s.starter = true
            return s
        }
        let charts = chartsNow()
        mutate { $0.sync?.starters = songs }
        matchMarks(since: charts)
    }

    /// The licensed catalog songs the server sent the open church; nil when it sent none (`SavedState.applyCatalog`).
    func applyCatalog(_ dtos: [SongDTO]?, switchOn: Bool, now: Date = Date()) {
        let charts = chartsNow()
        mutate { $0.applyCatalog(dtos, switchOn: switchOn, now: now) }
        matchMarks(since: charts)
    }

    /// The server took the keys of a date's songs from this phone, which has not read the date since.
    func keysSent(on date: String) {
        let date = state.currentServiceID(date)
        mutate { $0.sync?.keysSentUnread.insert(date) }
    }

    func songSent(_ body: SongBody, for id: String) { mutate { $0.sync?.songSent(body, for: id) } }

    func takeOwnSave(_ dto: SongDTO) -> Bool {
        var own = false
        mutate { own = $0.takeOwnSave(dto) }
        return own
    }

    func recordConflict(mine: Song, theirs: SongDTO) {
        let named = songsNamedByKey()
        mutate { $0.recordConflict(mine: mine, theirs: theirs) }
        followKeyNames(from: named)
    }

    /// The person picked: Theirs drops my edit; Mine is sent as a change on the version they were shown, and when a leader deleted the song
    /// meanwhile it comes back as a new song, with what this person put on the old one. Answers the new song's id then, for the page that is
    /// open on the old one (`AppNav.answer`), and nil for any other answer.
    @discardableResult
    func resolve(_ conflict: SongConflict, choosing choice: SongConflict.Choice) -> String? {
        let newID = newSongID(ccli: nil, title: conflict.mine.title)
        var queued: String?
        let named = songsNamedByKey()
        mutate { queued = $0.resolve(songID: conflict.id, choosing: choice, newID: newID) }
        reconcileMarks(queued ?? conflict.id)
        guard let queued else { return nil }
        enqueue(.song(queued))
        followKeyNames(from: named)
        // The chords go after the song: this person's other device, still on the teammate's chart, would match them to it and send back what
        // is left. A new song's go once its first save is answered (`renameSong`).
        let mine = prefs(queued)
        if SavedState.isServerID(queued), mine.isUnsent(.marks) || mine.isUnsent(.addedChords) { enqueueLast(.prefs(queued)) }
        return queued == conflict.id ? nil : queued
    }

    @discardableResult
    func applyChanges(_ changes: ChangesDTO, catalog: [SongDTO]? = nil) -> Bool {
        let charts = chartsNow()
        let named = songsNamedByKey()
        var leftOutDate = false
        let waiting = outbox.count
        mutate { leftOutDate = $0.applyChanges(changes, catalog: catalog) }
        followKeyNames(from: named)
        matchMarks(since: charts)
        // A corrected key name gave this phone the dates' keys to send.
        if outbox.count > waiting { onOutboxChange?() }
        return leftOutDate
    }
    /// Whether the group's whole date list is still to be read; it then counts as asked for.
    @discardableResult
    func askForDateList() -> Bool {
        guard let list = state.sync?.dateList, list != .read else { return false }
        mutate { $0.sync?.dateList(.asked) }
        return true
    }
    func applyDateList(_ dtos: [DateDTO]) { mutate { $0.applyDateList(dtos) } }
    /// The whole of `/changes` for a group that is not open: its songs, and what a corrected key name among them does to the dates and keys held
    /// here (`KeyCorrection`). A change waiting there is sent before the group opens, so it takes the name now.
    func applyParkedChanges(_ answer: ChangesDTO, to id: UUID) {
        // Opened while the answer was on its way: sync reads it from here on.
        guard state.parked[id.uuidString] != nil else { return }
        // Hardly any read brings a corrected name, and each write below saves everything on the phone.
        guard inGroup(id, { group in answer.songs.contains { group.state.movesKeyName($0) } }) == true else {
            return applyParkedSongs(answer.songs, to: id)
        }
        var moves: [String: KeyNameMove] = [:]
        inGroup(id) { $0.mutate { moves = $0.readKeyNames(of: answer.songs) } }
        applyParkedSongs(answer.songs, to: id)
        inGroup(id) { $0.mutate { $0.takeKeyNames(moves, inWhole: answer) } }
    }
    /// The server's whole date list for a group that is not open. The group's own rows take it, as the open group's do, and Home's list is made
    /// from them, so opening the group offline shows what Home showed (issue #1510).
    /// A list with a catalog song's key that may count from another name than the one held here waits: the round reads the name with it.
    func applyParkedDates(_ dtos: [DateDTO], to id: UUID) {
        guard inGroup(id, { $0.state.bringsOtherCatalogKeys(in: dtos) }) != true else { return }
        inGroup(id) { $0.applyDateList(dtos) }
        mutate { state in
            let me = state.person?.user.id
            state.parked[id.uuidString]?.listDates(for: me)
        }
    }

    /// The server said who is in a group, and in `AccountModel.read` what this person may do there: its date list is due again (`DateList`).
    func groupRead(_ id: UUID) { inGroup(id) { $0.mutate { $0.sync?.dateList(.groupRead) } } }

    func applyEventList(_ dtos: [GroupEventDTO]) { mutate { $0.applyEventList(dtos) } }
    func applyFeed(_ posts: [PostDTO], blocks: [BlockDTO]?) { mutate { $0.applyFeed(posts, blocks: blocks) } }
    func applyReports(_ reports: [ReportDTO]) { mutate { $0.applyReports(reports) } }
    func renameSong(_ old: String, to new: String) {
        mutate { $0.renameSong(old, to: new) }
        songIDChanged(old, to: new)
    }
    func currentSongID(_ id: String) -> String { songStore.currentSongID(id) }
    /// Removes a date for good (a leader's choice, no undo): it leaves the schedule now, and the delete is queued so a sync cannot bring it back.
    /// A date the server never heard of is only dropped, unless its first save is being sent right now, which then needs the delete after it.
    func removeService(_ id: String) {
        let id = state.currentServiceID(id)
        guard holdsDate(id) else { return }
        // A first save that was started may have reached the server without the answer reaching the phone: it goes on, and the delete follows it.
        let started = !SavedState.isServerID(id) && (outbox.sending == .sunday(id) || state.sync?.firstSaveStarted(id) == true)
        mutate { state in
            // Before there is a church the schedule is the sample one, which is not stored until it changes.
            if state.services == nil && !state.isSynced { state.services = SampleGroup.schedule }
            if started, let service = state.services?.first(where: { $0.id == id }) {
                state.sync?.firstSave(.start(.sunday, key: UUID().uuidString), for: id)
                state.sync?.firstSave(.deletedHere(.sunday(service)), for: id)
            }
            if !started { state.sync?.firstSave(.dropped, for: id) }
            state.removeService(id, keepingFirstSave: started)
        }
        if SavedState.isServerID(id) || started {
            if started, !outbox.contains(.sunday(id)) { enqueue(.sunday(id)) }
            enqueue(.removeService(id))
        }
    }
    func renameService(_ old: String, to new: String) {
        mutate { $0.renameService(old, to: new) }
        DeviceKeys.renameDate(from: old, to: new, in: listenDefaults)
    }
    /// The server's answer to a new date's first save. A save sent again is answered with the date the server holds, so the words edited here
    /// since the first send go as a change. The others are another leader's where they differ, and are taken now and not left to the pull:
    /// the setlist goes before it, and must not name a set they removed.
    func applyDateSaved(_ dto: DateDTO, replacing localID: String) {
        let id = dto.id.uuidString
        let editedHere = state.sync?.firstSaves[localID]?.dateWords ?? []
        // Still listed under the local id, the date's calendar event would be taken away and written again, without the alerts and notes the
        // person gave it.
        defer { mutate { $0.listParkedDates() } }
        renameService(localID, to: id)
        guard let date = state.services?.first(where: { $0.id == id }) else { return }
        let differing = state.sundayBody(date).words(otherThan: DateBody(dto))
        mutate {
            $0.takeDateWords(differing.subtracting(editedHere), from: dto)
            $0.sync?.dateEdited(differing.intersection(editedHere), for: id)
        }
        guard !differing.isDisjoint(with: editedHere) else { return }
        enqueue(.sunday(id))
        // A link or a note taken after the publish would wait on the server for the next one.
        if outbox.contains(.publish(id)) { enqueueLast(.publish(id)) }
    }
    func renamePost(_ old: String, to new: String) { mutate { $0.renamePost(old, to: new) } }
    /// The server took a publish: the team now sees the songs, or, when an edit made since asked for another, the songs as they were before it.
    func serverPublished(_ serviceID: String) {
        let another = outbox.waiting.contains(.publish(serviceID))
        mutate { $0.setlistEvent(another ? .earlierPublished : .serverPublished, for: serviceID) }
    }
    func dateHeard(_ change: DateChange, for id: String) { mutate { $0.dateHeard(change, for: id) } }
    /// Takes the server's sets for a date, unless they were changed here meanwhile, and its songs' places. Says whether the setlist may fit
    /// the date now.
    func takePlaces(from dto: DateDTO) -> Bool {
        let id = dto.id.uuidString
        let setsWait = state.sync?.unsentDateWords[id]?.contains(.sets) == true
        let before = state.lineup(for: id)
        mutate {
            if !setsWait { $0.takeDateWords([.sets], from: dto) }
            $0.takeSongPlaces(from: dto)
        }
        return setsWait || state.lineup(for: id) != before
    }

    /// Who has a part on a date, as a save names them (`SavedState.partsToSend`).
    func partsToSend(_ serviceID: String, onServer: DateDTO? = nil) -> [RoleAssignmentDTO]? {
        savedService(serviceID).map { state.partsToSend(of: $0, onServer: onServer) }
    }

    /// The group's whole lists of members and of people without the app, as the server has them now.
    func takeWhoIsLeft(members: [MemberDTO], people: [PersonDTO], in group: UUID) {
        applyMembers(members, to: group)
        mutate { $0.takeAllPeople(people) }
    }
    func adoptLineupIDs(_ d: DateDTO, for serviceID: String) { mutate { $0.adoptLineupIDs(d, for: serviceID) } }
    func refreshMyReady() { mutate { $0.refreshMyReady() } }
    /// The server took this person's ready mark. `/changes` repeats it, but only to a group that is open, and a group that is not open has its
    /// marks read again from what is kept here whenever its date list is taken.
    func serverTookReady(_ ready: Bool, for lineupSongID: String) {
        guard let me = account?.user.id.uuidString else { return }
        mutate { $0.sync?.readyMarks[lineupSongID, default: [:]][me] = ready }
    }

    // MARK: Can't make it

    /// Whether this person told the leader they cannot make the date.
    func cantMake(_ service: GroupDate) -> Bool { contentState.cantMake(service.id) }
    /// For a leader: the members who told them they cannot make the date.
    func unavailable(_ service: GroupDate) -> [PersonKey] { contentState.unavailable(service.id) }

    /// Tells the leader this person cannot make a published date, or takes that back. Queued, so it goes when there is a connection.
    func setCantMake(_ cantMake: Bool, for service: GroupDate) {
        let id = state.currentServiceID(service.id)
        guard isSynced, holdsDate(id) else { return }
        mutate { state in
            var marks = state.sync?.cantMake ?? []
            if cantMake { marks.insert(id) } else { marks.remove(id) }
            state.sync?.cantMake = marks
        }
        enqueue(.cantMake(id))
    }

    /// The server refused to take the notice (the date is gone, or not published): the mark is not true, so it goes.
    func dropCantMake(_ id: String) { mutate { $0.sync?.cantMake.remove(id) } }
    func applyUnavailable(_ dtos: [UnavailableDTO], for serviceID: String) { mutate { $0.applyUnavailable(dtos, for: serviceID) } }
}

extension Store {
    /// The groups, the open one and each parked one of this person, that hold changes waiting to be sent.
    var groupsWithWaitingChanges: [UUID] {
        var ids: [UUID] = []
        if let open = state.account?.church?.id, state.sync?.outbox.isEmpty == false, !openGroupBlocked { ids.append(open) }
        for (key, group) in state.visibleParked where group.sync?.outbox.isEmpty == false && !group.church.blocked {
            if let id = UUID(uuidString: key) { ids.append(id) }
        }
        return ids
    }

    /// The parked groups of this person that still show a change the server refused, since nothing was read there after it (`noteRefusal`).
    var parkedGroupsShowingRefusals: [UUID] {
        state.visibleParked.filter { !$1.church.blocked && $1.sync?.lastRefusal != nil && $1.sync?.since == nil }.keys.compactMap(UUID.init(uuidString:))
    }
}
