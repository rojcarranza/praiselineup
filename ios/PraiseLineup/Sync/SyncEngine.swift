import Foundation
import Observation

/// Sends the outbox and fetches what changed (backend piece 6, tech spec 6). The store is always the source the screens read; this only
/// moves it to and from the server: queued changes go first, in order, then one `/changes` call. A full refresh adds the members, the
/// other groups' dates, the starter library, the feed, the blocks and the away dates, and for a leader who cannot make a date and the open reports.
/// A full refresh runs on launch, on returning to the app, on pull-to-refresh, Sync now, a push (piece 7), a group switch and every
/// 5 minutes. In between, every half minute while the app is open (so a ready mark reaches the leader within a minute) and shortly
/// after a change is queued, a light round sends the queue and asks only for changes.
@Observable
@MainActor
final class SyncEngine {
    private let store: ChurchStore
    private let account: AccountModel
    private(set) var status = SyncStatus()
    /// How long the loop waits between rounds while the app is open.
    var interval: Duration = .seconds(30)
    /// How long a light round may stand in for a full refresh while the app is open.
    var fullInterval: Duration = .seconds(300)
    /// How long a change waits for more changes before it is sent.
    static let editPause: Duration = .seconds(1.5)
    private let clock: any AppClock
    private var lastFull: Duration?
    private var current: Task<Void, Never>?
    private var scheduled: Task<Void, Never>?
    /// The server answered 404 to away dates: it does not have them yet, so only a full round asks it again.
    private var awayMissing = false
    /// Whether this round dropped a change the server refused, so its refusal line stays.
    private var refusedInRound = false

    init(store: ChurchStore, account: AccountModel, clock: any AppClock = SystemClock()) {
        self.store = store
        self.account = account
        self.clock = clock
        store.onOutboxChange = { [weak self] in self?.flushSoon() }
    }

    private var api: APIClient { account.api }

    /// Rounds until cancelled: the foreground loop. It starts on opening and on returning, so its first round is full.
    func run() async {
        var full = true
        while !Task.isCancelled {
            await sync(full: full || isFullDue)
            full = false
            try? await clock.sleep(for: interval)
        }
    }

    /// The server's saved versions of a group song, newest first, each the song as it stands now with that version's chart. `notOnServer`
    /// for a Just me or typed-here song, and for an answer the server sent but refused or that cannot be read, which the sheet answers from
    /// this device; `unreachable` only when the server was not reached, so the sheet says so and offers Try again instead of saying no versions exist.
    func serverRevisions(of songID: String) async -> ServerVersions {
        guard ChurchState.isServerID(songID), let song = store.song(songID), store.state.account?.church != nil else { return .notOnServer }
        let list: [RevisionDTO]
        do { list = try await api.value(.get, "\(churchPath)/songs/\(songID)/revisions") } catch {
            return (error as? APIError)?.isOffline == false ? .notOnServer : .unreachable
        }
        return .list(list.sorted { $0.version > $1.version }.map { dto in
            var version = song
            version.chordPro = dto.chordpro
            return SongRevision(date: dto.savedAt, song: version, number: dto.version)
        })
    }

    /// A short pause so a burst of edits (a slider, typing) goes as one round.
    private func flushSoon() {
        scheduled?.cancel()
        scheduled = Task {
            try? await clock.sleep(for: Self.editPause)
            if !Task.isCancelled { await sync(full: isFullDue) }
        }
    }

    private var isFullDue: Bool { lastFull.map { clock.now - $0 >= fullInterval } ?? true }

    /// One round: send what is queued, then fetch. Asked while a round runs, it waits for that one and then runs its own, so
    /// a caller that returns can count on everything queued before the call having been sent.
    func syncNow() async { await sync(full: true) }

    /// A light round: send the queue and ask only for changes.
    func syncLight() async { await sync(full: false) }

    private func sync(full: Bool) async {
        // A seeded test state (`-plState groups=2`) has no session on any server: a round would be refused and sign it out.
        guard store.isSynced, !LaunchState.current.hasNoServer else { return }
        while let busy = current { await busy.value }
        // The round clears `current` itself, before it completes, so a waiter that wakes never sees a finished round and spins.
        let round = Task { await self.round(full: full); self.current = nil }
        current = round
        await round.value
    }

    private func round(full: Bool) async {
        status.after(.roundStarted)
        refusedInRound = false
        do {
            // A blocked group holds its unsent changes: only the server's list can say the block is over, so ask that and nothing else.
            if store.openGroupBlocked {
                try await account.refreshGroupList()
                if store.openGroupBlocked { status.after(.roundEnded(.idle)); return }
            }
            try await flush()
            try await sendAway(full: full)
            if full {
                await account.refreshMembers()
                await account.refreshGroups()
            }
            try await pull(full: full)
            if full { lastFull = clock.now }
            if !refusedInRound { store.clearRefusal() }
            status.after(.roundEnded(.idle))
        } catch let error as APIError {
            if error.isUnauthorized { account.signOut(); status.after(.roundEnded(.idle)) }
            else if error.isGroupBlocked { store.openGroupRefused(); status.after(.roundEnded(.idle)) }
            else if error.isUpdateRequired { status.after(.roundEnded(.updateRequired(error.minimumAppVersion))) }
            else { status.after(.roundEnded(error.isOffline ? .offline : .failed(error.message))) }
        } catch {
            status.after(.roundEnded(.failed(error.localizedDescription)))
        }
    }

    // MARK: Sending

    /// Sends the queue in order. Offline, a server fault or a "update the app" answer stops it with the rest kept; a refusal drops just that change. A blocked group's answer is no refusal of the change: the queue is held.
    private func flush() async throws {
        var attempts = 0
        while attempts < 500, let op = store.beginSending() {
            attempts += 1
            do {
                try await send(op)
                store.finishSending()
            } catch let error as APIError where !error.isOffline && !error.isUnauthorized && !error.isUpdateRequired && !error.isGroupBlocked && (400..<500).contains(error.status ?? 0) {
                refusedInRound = true
                store.refuseSending(because: error.message)
            } catch {
                store.sendStopped()
                throw error
            }
        }
    }

    private var churchPath: String { "churches/\(store.state.account?.church?.id.uuidString ?? "")" }

    private func send(_ op: OutboxOp) async throws {
        switch op {
        case .song(let id):
            // A song save for a person's own song was queued only by an earlier version's Save for team (PLS-487): it is dropped unsent.
            guard store.song(id)?.own != true else { return }
            try await sendSong(id)
        case .prefs(let id):
            guard ChurchState.isServerID(id) else { return }
            let _: PrefDTO = try await api.value(.put, "\(churchPath)/songs/\(id)/prefs", body: store.state.prefBody(store.prefs(id)))
        case .sunday(let id): try await sendSunday(id)
        case .lineup(let id): _ = try await sendLineup(id)
        case .roles(let id):
            let sid = ChurchState.isServerID(id) ? id : try await sendSunday(id)
            guard let service = store.state.services?.first(where: { $0.id == sid }) else { return }
            let roles = service.assignments.compactMap { role, person -> RoleAssignmentDTO? in
                switch person {
                case .account(let user): store.state.name(of: user) == nil ? nil : RoleAssignmentDTO(userID: user, roleName: role)
                case .name(let name):
                    if let person = store.state.personID(of: name) { RoleAssignmentDTO(personID: person, roleName: role) }
                    else { store.state.linkedMember(of: name).map { RoleAssignmentDTO(userID: $0, roleName: role) } }
                }
            }
            try await api.run(.put, "\(churchPath)/sundays/\(sid)/roles", body: RolesBody(roles: roles))
        case .publish(let id):
            let sid = ChurchState.isServerID(id) ? id : try await sendLineup(id)
            let dto: SundayDTO = try await api.value(.post, "\(churchPath)/sundays/\(sid)/publish")
            store.adoptLineupIDs(dto, for: sid)
            store.serverPublished(sid)
        case .tempo(let id, let songID):
            guard let (sid, lineupSongID, entry) = try await lineupSong(id, songID) else { return }
            let bpm = entry.bpm ?? store.song(songID)?.bpm
            guard let bpm else { return }
            let _: LineupSongDTO = try await api.value(.put, "\(churchPath)/sundays/\(sid)/songs/\(lineupSongID)/tempo", body: TempoBody(tempo: bpm))
        case .ready(let id, let songID):
            guard let (sid, lineupSongID, _) = try await lineupSong(id, songID) else { return }
            if store.isReady(songID, on: id) {
                try await api.run(.put, "\(churchPath)/sundays/\(sid)/songs/\(lineupSongID)/ready")
            } else {
                try await api.run(.delete, "\(churchPath)/sundays/\(sid)/ready/\(lineupSongID)")
            }
        case .parts: try await api.run(.put, "\(churchPath)/parts", body: PartsBody(parts: store.parts))
        case .post(let id): try await sendPost(id)
        case .praying, .keep: return
        case .removeService(let id):
            let sid = store.state.currentServiceID(id)
            guard ChurchState.isServerID(sid) else { return }
            do { try await api.run(.delete, "\(churchPath)/sundays/\(sid)") } catch let error as APIError where error.status == 404 { return }
        case .removePost(let id):
            guard ChurchState.isServerID(id) else { return }
            try await api.run(.delete, "\(churchPath)/posts/\(id)")
        case .report(let id):
            guard ChurchState.isServerID(id) else { return }
            try await api.run(.post, "\(churchPath)/posts/\(id)/report", body: ReportPostBody(reason: nil))
        case .resolveReport(let id):
            // A report the server no longer has needs no decision.
            do { try await api.run(.patch, "\(churchPath)/reports/\(id)", body: ResolveReportBody()) } catch let error as APIError where error.status == 404 { return }
        case .block(let person):
            guard let uid = person.account else { return }
            try await api.run(store.isBlocked(person) ? .put : .delete, "blocks/\(uid.uuidString)")
        case .ink(let id): try await sendInk(id)
        case .lineNote(let id): try await sendLineNotes(id)
        case .removeSong(let id): try await sendRemoveSong(id)
        case .cantMake(let id): try await sendCantMake(id)
        case .event(let id): try await sendEvent(id)
        case .removeEvent(let id):
            guard ChurchEvent.isServerID(id) else { return }
            do { try await api.run(.delete, "\(churchPath)/events/\(id)") } catch let error as APIError where error.status == 404 { return }
        case .liveEnd(let id):
            let sid = store.state.currentServiceID(id)
            guard ChurchState.isServerID(sid) else { return }
            // No position, a route this server does not have, or a leader no longer allowed to end it (403, 404, 409) is the end already,
            // and not a refusal worth a line in Settings.
            do { try await api.run(.delete, "\(churchPath)/sundays/\(sid)/live") } catch let error as APIError where [403, 404, 409].contains(error.status ?? 0) { return }
        }
    }

    /// Creates a church event or saves a change to it, from the store as it stands now. A new one goes with its local id as the key, so a first
    /// save the phone gave up on is answered with the event the server already has instead of making a second; the local id then becomes the
    /// server's. An event the server no longer has (404) is dropped here too.
    private func sendEvent(_ id: String) async throws {
        guard let event = store.state.sync?.events?.first(where: { $0.id == id }) ?? store.state.sync?.eventsLeaving?[id] else { return }
        if event.isOnServer {
            do {
                let _: ChurchEventDTO = try await api.value(.patch, "\(churchPath)/events/\(id)", body: ChurchEventPatch(event: event))
            } catch let error as APIError where error.status == 404 {
                store.dropChurchEvent(id)
            }
            return
        }
        let body = ChurchEventBody(title: event.title, startsAt: event.startsAt, endsAt: event.endsAt, place: event.place, note: event.note, clientID: event.id)
        let dto: ChurchEventDTO = try await api.value(.post, "\(churchPath)/events", body: body)
        store.applyEventSaved(dto, replacing: id)
    }

    /// Sends a song's drawings as song notes, one note a layer: a new layer is created, a changed one patched, one erased to nothing deleted.
    /// A layer whose note the server no longer has is created again; a layer a leader shared first deletes the note that named no lineup song.
    /// Before creating a note, the song's notes are read once: a first send the phone gave up on may have made it, and then it is taken over
    /// rather than made twice.
    private func sendInk(_ songID: String) async throws {
        guard ChurchState.isServerID(songID) else { return }
        let notesPath = "\(churchPath)/songs/\(songID)/notes"
        func gone(_ error: Error) -> Bool { (error as? APIError)?.status == 404 }
        var existing: [NoteDTO]?
        for layer in store.inkLayers(songID) {
            let (key, capo, lyricsOnly) = (layer.key, layer.capo, layer.lyricsOnly)
            if let old = layer.replacesNoteID {
                do { try await api.run(.delete, "\(churchPath)/notes/\(old)") } catch where gone(error) {}
                store.clearInkReplacement(for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
            }
            if layer.groups.isEmpty {
                var noteID = layer.noteID
                if noteID == nil {
                    // An erased layer with no note id may have a first post that went out before the erase, or that the phone gave up on.
                    if existing == nil { existing = try await api.value(.get, notesPath) }
                    let me = store.myUserID
                    noteID = existing?.first(where: { $0.authorID == me && InkLayer.note(in: $0.body).map { $0.key == key && $0.capo == capo && $0.lyricsOnly == lyricsOnly } == true })?.id.uuidString
                }
                if let noteID {
                    do { try await api.run(.delete, "\(churchPath)/notes/\(noteID)") } catch where gone(error) {}
                }
                store.forgetInkNote(for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
                continue
            }
            guard let body = layer.noteBody else { continue }
            var noteID = layer.noteID
            var bound = layer.lineupSongID
            if noteID == nil {
                if existing == nil { existing = try await api.value(.get, notesPath) }
                let me = store.myUserID
                if let mine = existing?.first(where: { $0.authorID == me && InkLayer.note(in: $0.body).map { $0.key == key && $0.capo == capo && $0.lyricsOnly == lyricsOnly } == true }) {
                    noteID = mine.id.uuidString
                    bound = mine.lineupSongID?.uuidString
                }
            }
            let lineupSongID = bound ?? store.thisSundayLineupSongID(songID)
            let shared = layer.shared == true && lineupSongID != nil
            if let id = noteID, !(shared && bound != lineupSongID) {
                do {
                    let dto: NoteDTO = try await api.value(.patch, "\(churchPath)/notes/\(id)", body: NoteBody(body: body, shared: shared))
                    store.recordInkNote(dto, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
                    continue
                } catch where gone(error) {}
            } else if let id = noteID {
                // Found a note of this view that names no lineup song while the layer is shared: only a new note can name one.
                do { try await api.run(.delete, "\(churchPath)/notes/\(id)") } catch where gone(error) {}
            }
            let dto: NoteDTO = try await api.value(.post, notesPath, body: NoteBody(lineupSongID: lineupSongID.flatMap { UUID(uuidString: $0) }, body: body, shared: shared))
            store.recordInkNote(dto, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
        }
    }

    /// Sends a song's typed notes as song notes, one note each: a new one is created, a changed one patched, a deleted one deleted. A note
    /// whose server copy is gone is created again. A note a leader shared first deletes the copy that named no lineup song, since only a new
    /// note can name one. Before creating or deleting a note the server has no id for here, the song's notes are read once: a first send the
    /// phone gave up on may have made it, and then it is taken over rather than made twice, or deleted rather than left behind.
    private func sendLineNotes(_ songID: String) async throws {
        guard ChurchState.isServerID(songID) else { return }
        let notesPath = "\(churchPath)/songs/\(songID)/notes"
        func gone(_ error: Error) -> Bool { (error as? APIError)?.status == 404 }
        var existing: [NoteDTO]?
        for note in store.rawLineNotes(songID) {
            let (section, line) = (note.section, note.line)
            if let old = note.replacesNoteID {
                do { try await api.run(.delete, "\(churchPath)/notes/\(old)") } catch where gone(error) {}
                store.clearLineNoteReplacement(for: songID, section: section, line: line)
            }
            var noteID = note.noteID
            var bound = note.lineupSongID
            if noteID == nil {
                if existing == nil { existing = try await api.value(.get, notesPath) }
                let me = store.myUserID
                if let mine = existing?.first(where: { $0.authorID == me && InkLayer.note(in: $0.body) == nil && $0.sectionIndex == section && $0.lineIndex == line }) {
                    noteID = mine.id.uuidString
                    bound = mine.lineupSongID?.uuidString
                }
            }
            if note.deleted == true {
                if let noteID {
                    do { try await api.run(.delete, "\(churchPath)/notes/\(noteID)") } catch where gone(error) {}
                }
                store.forgetLineNoteCopy(for: songID, section: section, line: line)
                continue
            }
            let lineupSongID = bound ?? store.thisSundayLineupSongID(songID)
            let shared = note.shared == true && lineupSongID != nil
            if let id = noteID, !(shared && bound != lineupSongID) {
                do {
                    let dto: NoteDTO = try await api.value(.patch, "\(churchPath)/notes/\(id)", body: NoteBody(body: note.text, shared: shared))
                    store.recordLineNote(dto, for: songID, section: section, line: line)
                    continue
                } catch where gone(error) {}
            } else if let id = noteID {
                do { try await api.run(.delete, "\(churchPath)/notes/\(id)") } catch where gone(error) {}
            }
            let dto: NoteDTO = try await api.value(.post, notesPath, body: NoteBody(lineupSongID: lineupSongID.flatMap { UUID(uuidString: $0) },
                                                                                     sectionIndex: section, lineIndex: line, body: note.text, shared: shared))
            store.recordLineNote(dto, for: songID, section: section, line: line)
        }
    }

    /// Tells the leaders this person cannot make a published date, or takes that back, as the mark stands now. A refused notice (the date
    /// is gone or not published) drops the mark, since it is not true on the server.
    private func sendCantMake(_ id: String) async throws {
        let sid = store.state.currentServiceID(id)
        guard ChurchState.isServerID(sid) else { return }
        let path = "\(churchPath)/sundays/\(sid)/unavailable"
        let saying = store.state.cantMake(sid)
        do {
            try await api.run(saying ? .put : .delete, path)
        } catch let error as APIError where !error.isOffline && !error.isUnauthorized && !error.isUpdateRequired && (400..<500).contains(error.status ?? 0) {
            if saying { store.dropCantMake(sid) }
            throw error
        }
    }

    /// For a leader: reads who cannot make each of the next published dates, for the Schedule. Only leaders may read it, and a date that
    /// has gone or answers anything else is left as it was.
    private func pullUnavailable() async {
        guard store.state.account?.church?.role.isLeader == true else { return }
        let churchID = store.state.account?.church?.id
        let cutoff = Date.now.addingTimeInterval(-86_400)
        let dates = (store.state.services ?? []).filter { $0.lineup.teamSees && $0.date >= cutoff && ChurchState.isServerID($0.id) }.prefix(8)
        for service in dates {
            guard let list: [UnavailableDTO] = try? await api.value(.get, "\(churchPath)/sundays/\(service.id)/unavailable"),
                  store.state.account?.church?.id == churchID else { continue }
            store.applyUnavailable(list, for: service.id)
        }
    }

    /// For a leader: reads the open reports on the group's posts, for the review list on Members. Only leaders may read them; an answer
    /// that does not come keeps the list as it was.
    private func pullReports() async {
        guard store.state.account?.church?.role.isLeader == true else { return }
        let churchID = store.state.account?.church?.id
        guard let reports: [ReportDTO] = try? await api.value(.get, "\(churchPath)/reports"), store.state.account?.church?.id == churchID else { return }
        store.applyReports(reports)
    }

    /// Sends this person's away dates when they changed here (PLS-327): the whole list, which the server keeps as sent, so sending it
    /// again changes nothing. A server without away dates (404) keeps the list unsent until a full round finds them; any other refusal
    /// brings the server's copy back, so this phone shows what the leaders see.
    private func sendAway(full: Bool) async throws {
        guard store.awayUnsent, full || !awayMissing else { return }
        let ranges = store.myAway
        do {
            let kept: [AwayRange] = try await api.value(.put, "me/away", body: AwayBody(dates: ranges))
            awayMissing = false
            store.awaySent(ranges, kept: kept)
        } catch let error as APIError where error.status == 404 {
            awayMissing = true
        } catch let error as APIError where !error.isOffline && !error.isUnauthorized && !error.isUpdateRequired && (400..<500).contains(error.status ?? 0) {
            refusedInRound = true
            store.awayRefused(because: error.message)
            if let uid = store.myUserID, let mine: [AwayRange] = try? await api.value(.get, "me/away") { store.adoptMyAway(mine, for: uid) }
        }
    }

    /// Reads this person's away dates, so a change made on another phone shows here, and for a leader the group's members', for the
    /// rota (PLS-327). A server without away dates leaves both as they were.
    private func pullAway() async {
        let churchID = store.state.account?.church?.id
        let groupPath = "\(churchPath)/away"
        if !store.awayUnsent, let uid = store.myUserID, let mine: [AwayRange] = try? await api.value(.get, "me/away") { store.adoptMyAway(mine, for: uid) }
        guard store.state.account?.church?.role.isLeader == true else { store.clearGroupAway(); return }
        guard let list: [MemberAwayDTO] = try? await api.value(.get, groupPath), store.state.account?.church?.id == churchID else { return }
        store.applyGroupAway(list)
    }

    /// Deletes a group song on the server. A song a date's lineup uses answers 409: it is archived instead, so it leaves the library and keeps playing there.
    private func sendRemoveSong(_ id: String) async throws {
        guard ChurchState.isServerID(id) else { store.finishRemovingSong(id); return }
        do {
            try await api.run(.delete, "\(churchPath)/songs/\(id)")
            store.finishRemovingSong(id)
        } catch let error as APIError where error.status == 404 {
            store.finishRemovingSong(id)
        } catch let error as APIError where error.isConflict {
            guard var song = store.song(id), let version = store.state.sync?.songVersions[id] else { store.finishRemovingSong(id); return }
            song.archived = true
            do {
                let dto: SongDTO = try await api.value(.put, "\(churchPath)/songs/\(id)", body: store.state.songBody(song, baseVersion: version))
                store.applySaved(dto, replacing: id)
            } catch let again as APIError where again.isConflict { store.finishRemovingSong(id) }
        }
    }

    /// Saves a song: new ones are created (their local id becomes the server's), changed ones are sent with the version they were
    /// built on. A newer version on the server (409) keeps both and asks the person. A first save the phone gave up on may have reached
    /// the server: sent again with its key, it is answered with what the server stored, which an edit made since has overtaken.
    private func sendSong(_ id: String) async throws {
        guard let song = store.song(id) else { return }
        // Only a leader changes a group's songs: say so, so the change is refused here and not finished as if the server had it.
        guard store.state.account?.church?.role.isLeader == true else {
            throw APIError(status: 403, message: String(localized: "Only a leader can change the group's songs."))
        }
        let bundled = SampleChurch.bundled.contains { $0.id == id } && !store.state.customSongs.contains { $0.id == id }
        if ChurchState.isServerID(id), let version = store.state.sync?.songVersions[id] {
            do {
                let dto: SongDTO = try await api.value(.put, "\(churchPath)/songs/\(id)", body: store.state.songBody(song, baseVersion: version))
                store.applySaved(dto, replacing: id)
            } catch let error as APIError where error.isConflict {
                guard let data = error.body, let conflict = APIClient.decode(SongConflictDTO.self, from: data) else { throw error }
                store.recordConflict(mine: song, theirs: conflict.server)
            }
            return
        }
        var body = store.state.songBody(song, baseVersion: nil)
        // A bundled song a lineup uses becomes an ordinary church song, listed in the church's library, even one of the eight retired starter songs.
        if bundled { body.source = "public_domain"; body.archived = nil }
        body.clientID = store.songClientID(for: id)
        let dto: SongDTO = try await api.value(.post, "\(churchPath)/songs", body: body)
        let mine = store.song(id)
        if bundled { store.markAdopted(id) }
        store.applySaved(dto, replacing: id)
        if let mine, !store.state.songBody(mine, baseVersion: nil).isSaved(in: dto) { store.keepEdit(mine, over: dto) }
        if store.state.prefs[dto.id.uuidString] != nil { store.enqueue(.prefs(dto.id.uuidString)) }
    }

    /// Creates a new Sunday on the server or changes its date, script note and link. Answers the Sunday's server id. A first save the
    /// phone gave up on may have reached the server: sent again with its key, it is answered with what the server stored, which an edit
    /// made since has overtaken.
    @discardableResult
    private func sendSunday(_ id: String) async throws -> String {
        guard let service = store.state.services?.first(where: { $0.id == id }) ?? store.state.sync?.sundaysLeaving?[id] else { return id }
        var body = store.state.sundayBody(service)
        if ChurchState.isServerID(id) {
            let _: SundayDTO = try await api.value(.patch, "\(churchPath)/sundays/\(id)", body: body)
            return id
        }
        guard let teamID = store.state.account?.teamID else { throw APIError(status: 400, message: String(localized: "This church has no team yet.")) }
        body.teamID = teamID
        body.clientID = store.sundayClientID(for: id)
        let dto: SundayDTO = try await api.value(.post, "\(churchPath)/sundays", body: body)
        let sid = dto.id.uuidString
        store.renameService(id, to: sid)
        if let now = store.state.services?.first(where: { $0.id == sid }), !store.state.sundayBody(now).isSaved(in: dto) { store.enqueue(.sunday(sid)) }
        return sid
    }

    /// Saves the lineup as ordered; every song in it is a church song on the server first. A song of the leader's own goes as the group's
    /// copy of it, never as itself (PLS-517). An own song the swap could not copy is not sent either: its id is no server id, so the
    /// body leaves it out, and the server's setlist goes without it until a later save can copy it, while the phone keeps it.
    /// Answers the Sunday's server id.
    /// While the phone holds the setlist as published, the save says `keepPublished`: every edit that makes it a draft has already done
    /// so on the phone, so what is left is a tweak (a tempo or key saved for the team from a chart, songs moved by a removed set), which
    /// the server then keeps published, with no second publish. Any other save leaves it out, and the server makes the setlist a draft too.
    @discardableResult
    private func sendLineup(_ id: String) async throws -> String {
        let sid = ChurchState.isServerID(id) ? id : try await sendSunday(id)
        store.swapOwnSongsForGroupCopies(in: sid)
        for entry in store.state.lineup(for: sid).entries
        where !ChurchState.isServerID(entry.songID) && store.song(entry.songID)?.own != true { try await sendSong(entry.songID) }
        let songs = store.state.lineup(for: sid).entries.compactMap { e -> LineupSongBody? in
            guard let song = UUID(uuidString: e.songID) else { return nil }
            return LineupSongBody(id: e.lineupSongID.flatMap { UUID(uuidString: $0) }, songID: song, setIndex: e.set ?? 0, key: e.key, tempo: e.bpm, timeSignature: e.time, notes: ReferenceLink.serverNotes(note: e.note, links: e.links))
        }
        let keep = store.state.services?.first { $0.id == sid }?.lineup.keepsPublishedOnSend == true
        let body = LineupBody(songs: songs, keepPublished: keep ? true : nil)
        let dto: SundayDTO = try await api.value(.put, "\(churchPath)/sundays/\(sid)/songs", body: body)
        store.adoptLineupIDs(dto, for: sid)
        return sid
    }

    /// A song's place in a server Sunday, saving the lineup first when the server does not know it yet.
    private func lineupSong(_ id: String, _ songID: String) async throws -> (String, String, LineupEntry)? {
        var sid = id
        func entry(_ sunday: String) -> LineupEntry? { store.state.lineup(for: sunday).entries.first { $0.songID == songID } }
        if !ChurchState.isServerID(sid) || entry(sid)?.lineupSongID == nil { sid = try await sendLineup(id) }
        guard let found = entry(sid), let lineupSongID = found.lineupSongID else { return nil }
        return (sid, lineupSongID, found)
    }

    private func sendPost(_ id: String) async throws {
        guard !ChurchState.isServerID(id), let post = store.post(id), let teamID = store.state.account?.teamID else { return }
        let wire = SongRequestWire.outgoing(post.kind, body: post.body)
        let dto: PostDTO = try await api.value(.post, "\(churchPath)/teams/\(teamID.uuidString)/posts",
                                               body: PostBody(kind: wire.kind, body: wire.body, clientID: id))
        store.renamePost(id, to: dto.id.uuidString)
    }

    // MARK: Fetching

    /// Asks for what changed in the open group. The answer belongs to the group that was open when the request went out; if the person
    /// opened another group while it was away, it is dropped (the next round asks again), never put into the group that is open now.
    private func pull(full: Bool) async throws {
        let churchID = store.state.account?.church?.id
        func stillOpen() -> Bool { store.state.account?.church?.id == churchID }
        var path = "\(churchPath)/changes"
        if let since = store.since { path += "?since=\(APIClient.iso(since))" }
        let changes: ChangesDTO = try await api.value(.get, path)
        guard stillOpen() else { return }
        store.applyChanges(changes)
        // Once per group: a phone that dropped its past dates before they were kept reads them back, so Lineup can show them.
        if full, store.state.sync?.pastDatesRead != true, let sundays: [SundayDTO] = try? await api.value(.get, "\(churchPath)/sundays"), stillOpen() {
            store.applyDateHistory(sundays)
        }
        // Once per church: a phone that pulled before it knew events reads the ones added since, which `/changes` will not send again.
        if full, store.kind == .church, store.state.sync?.eventsRead != true,
           let events: [ChurchEventDTO] = try? await api.value(.get, "\(churchPath)/events"), stillOpen() {
            store.applyEventList(events)
        }
        if full {
            let starters: [SongDTO] = try await api.value(.get, "starter-songs")
            guard stillOpen() else { return }
            store.applyStarters(starters)
        }
        if full, let teamID = store.state.account?.teamID {
            let posts: [PostDTO] = try await api.value(.get, "\(churchPath)/teams/\(teamID.uuidString)/posts")
            let blocks: [BlockDTO]? = try? await api.value(.get, "blocks")
            guard stillOpen() else { return }
            store.applyFeed(posts, blocks: blocks)
        }
        if full {
            await pullUnavailable()
            await pullReports()
            await pullAway()
        }
        store.recordSync(at: .now, since: changes.serverTime)
    }
}

/// How the last sync round ended, kept apart from whether a round is running now, so a round never hides the Update the app banner or
/// the Offline line while it runs. `after(_:)` is the one function that moves it; `SyncEngine` moves it only through that,
/// and everything else can only read it.
struct SyncStatus: Equatable {
    /// `updateRequired` carries the oldest app version the server still serves, when it named one.
    enum Outcome: Equatable { case idle, offline, updateRequired(String?), failed(String) }
    enum Event: Equatable { case roundStarted, roundEnded(Outcome) }

    /// How the last round ended; idle before the first round ends.
    private(set) var outcome: Outcome = .idle
    private(set) var isRunning = false

    mutating func after(_ event: Event) {
        switch event {
        case .roundStarted: isRunning = true
        case .roundEnded(let ended): outcome = ended; isRunning = false
        }
    }
}

/// What asking the server for a song's versions answered.
enum ServerVersions: Equatable {
    case list([SongRevision])
    case notOnServer
    case unreachable
}
