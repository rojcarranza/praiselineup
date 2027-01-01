import ChordKit
import Domain
import Foundation
import Observation
import StarterSongs

/// Sends the outbox and fetches what changed (backend piece 6, tech spec 6). The store is always the source the screens read; this only
/// moves it to and from the server: queued changes go first, in order, then one `/changes` call. A full refresh adds the members, the
/// other groups' dates, the starter library, the feed, the blocks and the away dates, and for a leader who cannot make a date and the open reports.
/// A full refresh runs on launch, on returning to the app, on pull-to-refresh, Sync now, a push (piece 7), a group switch and every
/// 5 minutes. In between, every half minute while the app is open (so a ready mark reaches the leader within a minute) and shortly
/// after a change is queued, a light round sends the queue and asks only for changes.
@Observable
@MainActor
final class SyncEngine {
    private let store: Store
    private let account: AccountModel
    private(set) var status = SyncStatus()
    /// True for a seeded test church (`AppDependencies` sets it at start-up): it has no session on any server, so no round runs.
    var hasNoServer = false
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
    /// True from a change being queued until its round starts: the pause before the round counts as work still to do (`AppActivity`).
    private(set) var isFlushPending = false
    /// The server answered 404 to away dates: it does not have them yet, so only a full round asks it again.
    private var awayMissing = false
    /// The same for the settings on the starter songs the app carries.
    private var starterPrefsMissing = false
    /// Whether this round dropped a change the server refused, so its refusal line stays.
    private var refusedInRound = false
    /// Whether the licensed catalog is switched on for a group (`SongLicence.switchKey`, read from `AppStatusModel`): Library lists the
    /// catalog only while it is. Off until the app wires it.
    var catalogSwitch: (UUID) -> Bool = { _ in false }

    init(store: Store, account: AccountModel, clock: any AppClock = SystemClock()) {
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
        // The versions are asked of the group the song belongs to, which is not the open group for a song of a parked group.
        guard SavedState.isServerID(songID), let song = store.song(songID),
            let group = store.parkedGroup(holdingSong: songID) ?? store.account?.church?.id
        else { return .notOnServer }
        let list: [RevisionDTO]
        do { list = try await api.value(.get, "churches/\(group.uuidString)/songs/\(songID)/revisions") } catch {
            return (error as? APIError)?.isOffline == false ? .notOnServer : .unreachable
        }
        return .list(
            list.sorted { $0.version > $1.version }.map { dto in
                var version = song
                version.chordPro = dto.chordpro
                return SongRevision(date: dto.savedAt, song: version, number: dto.version)
            })
    }

    /// A short pause so a burst of edits (a slider, typing) goes as one round.
    private func flushSoon() {
        scheduled?.cancel()
        isFlushPending = true
        // Weak through the pause: a strong hold kept a finished test's engine alive, and its round then ran in the test after it.
        scheduled = Task { [weak self, clock] in
            try? await clock.sleep(for: Self.editPause)
            guard !Task.isCancelled, let self else { return }
            isFlushPending = false
            await sync(full: isFullDue)
        }
    }

    private var isFullDue: Bool { lastFull.map { clock.now - $0 >= fullInterval } ?? true }

    /// One round: send what is queued, then fetch. Asked while a round runs, it waits for that one and then runs its own, so
    /// a caller that returns can count on everything queued before the call having been sent.
    func syncNow() async { await sync(full: true) }

    /// A light round: send the queue and ask only for changes.
    func syncLight() async { await sync(full: false) }

    /// One round: the group it is for, the sign-in it started with, and whether it is a full refresh.
    private struct Round {
        let group: UUID
        let signIn: String?
        let full: Bool
    }

    private func sync(full: Bool) async {
        // A seeded test state (`-plState groups=2`) has no session on any server: a round would be refused and sign it out.
        guard store.isSynced, !hasNoServer, let group = store.account?.church?.id else { return }
        let signIn = api.token()
        while let busy = current { await busy.value }
        // The round clears `current` itself, before it completes, so a waiter that wakes never sees a finished round and spins.
        let round = Task {
            await self.round(Round(group: group, signIn: signIn, full: full))
            self.current = nil
        }
        current = round
        await round.value
    }

    private func scope(_ id: UUID, in round: Round) -> GroupScope {
        GroupScope(store: store, id: id) { [api] in api.token() == round.signIn }
    }

    /// The round keeps the group that was open when it started: what it sends, asks for and writes belongs to that group, whichever group is
    /// open when the server answers. After it, every other group's waiting changes go too, so a change made in a group and left by opening
    /// another still reaches its team.
    private func round(_ round: Round) async {
        status.after(.roundStarted)
        refusedInRound = false
        let own = scope(round.group, in: round)
        do {
            // A blocked group holds its unsent changes: only the server's list can say the block is over, so ask that and nothing else.
            if own.on({ $0.openGroupBlocked }) == true {
                try await account.refreshGroupList()
                if own.on({ $0.openGroupBlocked }) == true {
                    try await flushOthers(in: round)
                    status.after(.roundEnded(.idle))
                    return
                }
            }
            try await flush(own)
            try await sendAway(full: round.full)
            try await sendStarterPrefs(store.starterPrefsToSend(), full: round.full)
            if round.full {
                await account.refreshMembers()
                await account.refreshGroups()
            }
            if own.on({ _ in true }) == true {
                let waited = store.starterPrefsAwaitingRead
                try await pull(own, full: round.full)
                // Only those that waited for this read (`applyStarterPrefs`): a change made while the round is on its way goes with the next.
                try await sendStarterPrefs(store.starterPrefsToSend().filter { waited.contains($0.id) }, full: false)
                // A round whose sign-in left wrote nothing, so the next person's full refresh is still due.
                if round.full, api.token() == round.signIn { lastFull = clock.now }
            } else {
                // The person is not in this round's group any more, as the list of groups just said: asking about it would only fail, and
                // the group that is open now has not been read.
                lastFull = nil
            }
            try await flushOthers(in: round)
            if !refusedInRound { own.on { $0.clearRefusal() } }
            status.after(.roundEnded(.idle))
        } catch let error as APIError {
            if error.isUnauthorized {
                account.signOut()
                status.after(.roundEnded(.idle))
            } else if error.isGroupBlocked {
                own.on { $0.openGroupRefused() }
                // A block on this group holds only this group's changes: the others still go.
                do { try await flushOthers(in: round) } catch {
                    PLLog.sync.error("The other groups' changes were not sent: \(PLLog.describe(error), privacy: .public)")
                }
                status.after(.roundEnded(.idle))
            } else if error.isUpdateRequired {
                status.after(.roundEnded(.updateRequired(error.minimumAppVersion)))
            } else {
                status.after(.roundEnded(error.isOffline ? .offline : .failed(error.message)))
            }
        } catch is SignInChanged {
            status.after(.roundEnded(.idle))
        } catch {
            status.after(.roundEnded(.failed(error.localizedDescription)))
        }
    }

    // MARK: Sending

    /// Sends every other group's waiting changes. What goes wrong there (offline, a server fault, a refusal, a block) ends only that group's
    /// send, with its changes kept: it never changes how the round of the group the person is in ended. Only a sign-out or an update the app
    /// needs stops the round, as it does anywhere. Library shows the songs of every group, so one whose change was refused is read again here
    /// and not first when it is opened.
    private func flushOthers(in round: Round) async throws {
        let waiting = store.groupsWithWaitingChanges
        for id in waiting + store.parkedGroupsShowingRefusals.filter({ !waiting.contains($0) }) where id != round.group {
            do {
                try await flush(scope(id, in: round), countsForRound: false)
                if store.parkedGroupsShowingRefusals.contains(id) { try await pullClosed(scope(id, in: round)) }
                // This round's group is one they are no longer in, and this one opened in its place: nothing was read there yet.
                if store.account?.church?.id == id { try await pull(scope(id, in: round), full: false) }
            } catch let error as APIError
                where error.isUnauthorized || error.isUpdateRequired
            { throw error } catch let error as APIError where error.isGroupBlocked { scope(id, in: round).on { $0.openGroupRefused() } } catch {
                continue
            }
        }
    }

    /// Sends the group's queue in order. Offline, a server fault or a "update the app" answer stops it with the rest kept; a refusal drops just that change. A blocked group's answer is no refusal of the change: the queue is held.
    /// Every step acts on this group's rows, wherever the group is by then.
    private func flush(_ g: GroupScope, countsForRound: Bool = true) async throws {
        var attempts = 0
        var readCatalog = false
        while attempts < 500 {
            // The dates' keys follow a corrected name out, so they are read right before it goes: a key a teammate saved meanwhile is corrected,
            // not taken back (KeyNameCorrection.tla, TeammatesKeyStays).
            if g.on({ $0.state.sendsCorrectedNameNext }) == true, try await !canRead(g) { return }
            // A key on a catalog song may count from a name the owner corrected since, so the name is read before the first one goes. The
            // server puts right a key that a later correction crosses (`songVersion`).
            if !readCatalog, g.on({ $0.state.sendsCatalogKeyNext }) == true {
                guard try await canRead(g, needsCatalog: true) else { return }
                readCatalog = true
            }
            guard let op = g.on({ $0.beginSending() }) ?? nil else { break }
            attempts += 1
            do {
                do { try await send(op, in: g) } catch let error as APIError where error.refusesChange && op.waitsWhileOutOfGroup {
                    throw try await refusal(error, in: g)
                }
                account.reads.changed(.songs(g.id), .events(g.id), .dates(g.id))
                // The group's parts are in its record.
                if op == .parts { account.reads.changed(.record(g.id)) }
                g.on { $0.finishSending() }
            } catch is OutOfGroup {
                g.on { $0.sendStopped() }
                return
            } catch let error as APIError where error.refusesChange {
                if countsForRound { refusedInRound = true }
                g.on { $0.refuseSending(because: error.message) }
            } catch {
                g.on { $0.sendStopped() }
                throw error
            }
        }
    }

    /// Reads the group before a change that counts from what the server holds now. False when the server has no such group for this person
    /// (404): the changes stay, and the round goes on to the list of groups, which takes the group off the phone. A round that ended here
    /// would end here each time, and the phone would keep a group its person was taken out of.
    private func canRead(_ g: GroupScope, needsCatalog: Bool = false) async throws -> Bool {
        do { try await pull(g, full: false, needsCatalog: needsCatalog) } catch let error as APIError where error.status == 404 { return false }
        return true
    }

    /// The same answer once it is known to refuse the change. Ask before anything of the change is dropped here: the server answers 404 to every
    /// change of a person who is out of the group, and that throws `OutOfGroup`, so the change stays whole. The group is read once an answer.
    private func refusal(_ error: APIError, in g: GroupScope) async throws -> APIError {
        guard error.status == 404, !error.isFromInsideGroup else { return error }
        guard try await canRead(g) else { throw OutOfGroup() }
        var known = error
        known.isFromInsideGroup = true
        return known
    }

    private func send(_ op: OutboxOp, in g: GroupScope) async throws {
        let path = g.path
        // Only an earlier version queued a change of a song of the person's own (PLS-487), or what they made of it: it is dropped unsent.
        if let id = op.songKept, g.on({ $0.state.isOwnSong(id) }) != false { return }
        switch op {
        case .song(let id): try await sendSong(id, in: g)
        case .prefs(let id):
            guard SavedState.isServerID(id), let (sent, body) = g.on({ ($0.prefs(id), $0.state.prefBody($0.prefs(id), of: id)) }), sent.unsent != nil
            else { return }
            do {
                let _: PrefDTO = try await api.value(.put, "\(path)/songs/\(id)/prefs", body: body)
                g.on { $0.prefsSettled(id, sent) }
            } catch let error as APIError where error.refusesChange {
                let known = try await refusal(error, in: g)
                g.on { $0.prefsRefused(id, sent) }
                throw known
            }
        case .sunday(let id): try await sendSunday(id, in: g)
        case .lineup(let id): _ = try await sendLineup(id, in: g)
        case .roles(let id):
            let sid = SavedState.isServerID(id) ? id : try await sendSunday(id, in: g)
            guard let roles = g.on({ $0.partsToSend(sid) }) ?? nil else { return }
            do { try await g.save(.put, "\(path)/sundays/\(sid)/roles", body: RolesBody(roles: roles), by: api) } catch let error as APIError
                where error.mayNameWhatIsGone
            {
                // Another leader removed a member who has a part, or somebody without the app has joined: this phone reads who is there now,
                // and for a date that keeps somebody gone, whether another leader has taken them off it.
                let (members, people) = try await whoIsLeft(in: g)
                g.on { $0.takeWhoIsLeft(members: members, people: people, in: g.id) }
                var left = g.on { $0.partsToSend(sid) } ?? nil
                if g.on({ s in left?.contains(where: s.state.isGone) }) == true {
                    let date: DateDTO = try await api.value(.get, "\(path)/sundays/\(sid)")
                    left = g.on { $0.partsToSend(sid, onServer: date) } ?? nil
                }
                guard let left, Set(left) != Set(roles) else { throw error }
                try await g.save(.put, "\(path)/sundays/\(sid)/roles", body: RolesBody(roles: left), by: api)
            }
        case .publish(let id):
            let sid = SavedState.isServerID(id) ? id : try await sendLineup(id, in: g)
            let (dto, _): (DateDTO, UnansweredSave?) = try await g.save(.post, "\(path)/sundays/\(sid)/publish", by: api)
            g.on {
                $0.adoptLineupIDs(dto, for: sid)
                $0.serverPublished(sid)
            }
        case .tempo(let id, let songID):
            try await sendToSong(id, songID, in: g) { date, lineupSongID, entry in
                let bpm = entry.bpm ?? g.on({ $0.song(songID)?.bpm }) ?? nil
                guard let bpm else { return }
                let _: (LineupSongDTO, UnansweredSave?) = try await g.save(.put, "\(date)/songs/\(lineupSongID)/tempo", body: TempoBody(tempo: bpm), by: api)
            }
        case .key(let id, let songID):
            try await sendToSong(id, songID, in: g) { date, lineupSongID, entry in
                // An older app queued the song's own key as no key.
                let key = entry.key ?? g.on({ $0.song(songID)?.key }) ?? nil
                guard let key else { return }
                // This route refuses a key written with ♭ or ♯, and a refused change is dropped.
                guard let named = g.on({ $0.state.serverKey(key, of: songID) }) else { return }
                let body = KeyBody(key: KeyNames.chordPro(named), songVersion: g.on { $0.state.catalogVersion(of: songID) } ?? nil)
                let (dto, again): (LineupSongDTO, UnansweredSave?) = try await g.save(.put, "\(date)/songs/\(lineupSongID)/key", body: body, by: api)
                g.on { store in
                    if let sent = again?.savedKey { store.mutate { $0.followKeyName(of: songID, on: id, sent: sent, held: dto.key) } }
                    store.keysSent(on: id)
                }
            }
        case .ready(let id, let songID):
            try await sendToSong(id, songID, in: g) { date, lineupSongID, _ in
                let ready = g.on({ $0.isReady(songID, on: id) }) == true
                if ready {
                    try await api.run(.put, "\(date)/songs/\(lineupSongID)/ready")
                } else {
                    try await api.run(.delete, "\(date)/ready/\(lineupSongID)")
                }
                g.on { $0.serverTookReady(ready, for: lineupSongID) }
            }
        case .parts: try await g.sendParts(by: api)
        case .post(let id): try await sendPost(id, in: g)
        case .praying, .keep: return
        case .removeService(let id):
            guard let sid = g.on({ $0.state.currentServiceID(id) }), SavedState.isServerID(sid) else { return }
            do { try await api.run(.delete, "\(path)/sundays/\(sid)") } catch let error as APIError where error.status == 404 { return }
        case .removePost(let id):
            guard SavedState.isServerID(id) else { return }
            do { try await api.run(.delete, "\(path)/posts/\(id)") } catch let error as APIError where error.isNotFound { return }
        case .report(let id):
            guard SavedState.isServerID(id) else { return }
            try await api.run(.post, "\(path)/posts/\(id)/report", body: ReportPostBody(reason: nil))
        case .resolveReport(let id):
            // A report the server no longer has needs no decision.
            do { try await api.run(.patch, "\(path)/reports/\(id)", body: ResolveReportBody()) } catch let error as APIError where error.status == 404 {
                return
            }
        case .block(let person):
            guard let uid = person.account else { return }
            let blocked = g.on { $0.isBlocked(person) } ?? false
            try await api.run(blocked ? .put : .delete, "blocks/\(uid.uuidString)")
        case .ink(let id): try await sendInk(id, in: g)
        case .lineNote(let id): try await sendLineNotes(id, in: g)
        case .removeSong(let id): try await sendRemoveSong(id, in: g)
        case .cantMake(let id): try await sendCantMake(id, in: g)
        case .event(let id): try await g.sendEvent(id, by: api) { try await self.refusal($0, in: g) }
        case .removeEvent(let id):
            guard GroupEvent.isServerID(id) else { return }
            do { try await api.run(.delete, "\(path)/events/\(id)") } catch let error as APIError where error.status == 404 { return }
        case .liveEnd(let id, let run):
            guard let sid = g.on({ $0.state.currentServiceID(id) }), SavedState.isServerID(sid) else { return }
            // No position, a route this server does not have, or a leader no longer allowed to end it (403, 404, 409) is the end already,
            // and not a refusal worth a line in Settings. A blocked group's 403 says nothing about the set, so the end waits.
            let end = "\(path)/sundays/\(sid)/live" + (run.map { "?run=\($0)" } ?? "")
            do { try await api.run(.delete, end) } catch let error as APIError
                where !error.isGroupBlocked && [403, 404, 409].contains(error.status ?? 0)
            { return }
        }
    }

    /// Who is in the group now; read again when the person changed that on this phone meanwhile.
    private func whoIsLeft(in g: GroupScope) async throws -> (members: [MemberDTO], people: [PersonDTO]) {
        let asked = account.reads.ask()
        let members: [MemberDTO] = try await api.value(.get, "\(g.path)/members")
        let people: [PersonDTO] = try await api.value(.get, "\(g.path)/people")
        return account.reads.keep([.members(g.id), .people(g.id)], asked: asked) ? (members, people) : try await whoIsLeft(in: g)
    }

    /// Sends a song's drawings as song notes, one note a layer (see `sendNoteCopies`). A layer's note is the one this person wrote in that key,
    /// capo and view, whose body is a drawing.
    private func sendInk(_ songID: String, in g: GroupScope) async throws {
        let kind = NoteCopyKind<InkLayer>(
            rows: g.on({ $0.inkToSend(songID) }) ?? [],
            isCopy: { [g] layer, note in
                guard let copy = InkLayer(note: note, author: nil) else { return false }
                return g.on { store in store.named([copy], on: songID).contains { $0.matches(layer) } } == true
            },
            body: { $0.noteBody },
            place: { _ in (nil, nil) },
            clearReplacement: { [g] layer in g.on { $0.clearInkReplacement(for: songID, sent: layer) } },
            record: { [g] layer, dto in g.on { $0.recordInkNote(dto, for: songID, sent: layer) } },
            forget: { [g] layer in g.on { $0.forgetInkNote(for: songID, sent: layer) } })
        try await sendNoteCopies(kind, songID: songID, in: g)
    }

    /// Sends a song's typed notes as song notes, one note each (see `sendNoteCopies`). A note's copy is the one this person wrote at its place
    /// whose body is not a drawing.
    private func sendLineNotes(_ songID: String, in g: GroupScope) async throws {
        let kind = NoteCopyKind<LineNote>(
            rows: g.on({ $0.rawLineNotes(songID) }) ?? [],
            isCopy: { note, server in InkLayer.note(in: server.body) == nil && server.sectionIndex == note.section && server.lineIndex == note.line },
            body: { $0.text },
            place: { ($0.section, $0.line) },
            clearReplacement: { [g] note in g.on { $0.clearLineNoteReplacement(for: songID, section: note.section, line: note.line) } },
            record: { [g] note, dto in g.on { $0.recordLineNote(dto, for: songID, sent: note) } },
            forget: { [g] note in g.on { $0.forgetLineNoteCopy(for: songID, section: note.section, line: note.line) } })
        try await sendNoteCopies(kind, songID: songID, in: g)
    }

    /// The one loop for a song's drawings and typed notes: a new row is created, a changed one patched, an erased one deleted. A row left as the
    /// server last took it stays out, since the person may have changed it on another device this one has not read from. A row whose
    /// server copy is gone is created again; one a leader shared first deletes the copy that named no lineup song, since only a new note can
    /// name one. Before creating or deleting a note the phone has no id for, the song's notes are read once: a first send the phone gave up on
    /// may have made it, and then it is taken over rather than made twice, or deleted rather than left for the next pull to bring back.
    private func sendNoteCopies<Row: NoteCopyRow>(_ kind: NoteCopyKind<Row>, songID: String, in g: GroupScope) async throws {
        guard SavedState.isServerID(songID) else { return }
        let notesPath = "\(g.path)/songs/\(songID)/notes"
        func gone(_ error: Error) -> Bool { (error as? APIError)?.status == 404 }
        var existing: [NoteDTO]?
        for row in kind.rows where row.waits {
            if let old = row.replacesNoteID {
                do { try await api.run(.delete, "\(g.path)/notes/\(old)") } catch  where gone(error) {}
                kind.clearReplacement(row)
            }
            var noteID = row.noteID
            var bound = row.lineupSongID
            func findCopy() async throws {
                if existing == nil { existing = try await api.value(.get, notesPath) }
                let me = store.myUserID
                let mine = existing?.first { $0.authorID == me && kind.isCopy(row, $0) }
                noteID = mine?.id.uuidString
                if let mine { bound = mine.lineupSongID?.uuidString }
            }
            if noteID == nil { try await findCopy() }
            if row.isErased {
                if let noteID {
                    do { try await api.run(.delete, "\(g.path)/notes/\(noteID)") } catch  where gone(error) {}
                }
                kind.forget(row)
                continue
            }
            guard let body = kind.body(row) else { continue }
            func send(on lineupSongID: String?) async throws -> NoteDTO {
                let shared = row.isShared && lineupSongID != nil
                while let id = noteID, !(shared && bound != lineupSongID) {
                    do { return try await api.value(.patch, "\(g.path)/notes/\(id)", body: NoteBody(body: body, shared: shared)) } catch
                        where gone(error)
                    {
                        // The person's other device took it away, and may have made another in its place.
                        existing = nil
                        try await findCopy()
                        if noteID == id { noteID = nil }
                    }
                }
                if let id = noteID { do { try await api.run(.delete, "\(g.path)/notes/\(id)") } catch  where gone(error) {} }
                let place = kind.place(row)
                return try await api.value(
                    .post, notesPath,
                    body: NoteBody(
                        lineupSongID: lineupSongID.flatMap { UUID(uuidString: $0) },
                        sectionIndex: place.section, lineIndex: place.line, body: body, shared: shared))
            }
            let lineupSongID = bound ?? (g.on({ $0.nextDateLineupSongID(songID) }) ?? nil)
            do { kind.record(row, try await send(on: lineupSongID)) } catch let error as APIError where error.mayNameWhatIsGone {
                // Another leader took the song out of the setlist: the server keeps a note there as a private one of the song, and so does this. A
                // member reads the song there until that edit is published, though no note can stand on it any more.
                guard let named = lineupSongID, case let now = try await placeNow(of: songID, was: named, in: g) else { throw error }
                kind.record(row, try await send(on: now == named ? nil : now))
            }
        }
    }

    /// The place a song has now in the setlist that held it at this one; nil when another leader took it out.
    private func placeNow(of songID: String, was lineupSongID: String, in g: GroupScope) async throws -> String? {
        guard let id = g.on({ $0.state.date(holding: lineupSongID) }) ?? nil else { return nil }
        do {
            let songs = try await readPlaces(of: id, in: g).date.songs
            return songs.contains { $0.id.uuidString == lineupSongID } ? lineupSongID : songs.first { $0.songID.uuidString == songID }?.id.uuidString
        } catch let error as APIError where error.isNotFound { return nil }
    }

    /// Tells the leaders this person cannot make a published date, or takes that back, as the mark stands now. A refused notice (the date
    /// is gone or not published) drops the mark, since it is not true on the server. In a blocked group the notice waits, and so does the mark.
    private func sendCantMake(_ id: String, in g: GroupScope) async throws {
        guard let sid = g.on({ $0.state.currentServiceID(id) }), SavedState.isServerID(sid) else { return }
        let path = "\(g.path)/sundays/\(sid)/unavailable"
        let saying = g.on { $0.state.cantMake(sid) } ?? false
        do {
            try await api.run(saying ? .put : .delete, path)
        } catch let error as APIError where error.refusesChange {
            let known = try await refusal(error, in: g)
            if saying { g.on { $0.dropCantMake(sid) } }
            throw known
        }
    }

    /// For a leader: reads who cannot make each of the next published dates, for the Schedule. Only leaders may read it, and a date that
    /// has gone or answers anything else is left as it was.
    private func pullUnavailable(_ g: GroupScope) async {
        guard g.on({ $0.account?.church?.role.isLeader }) == true else { return }
        let cutoff = Date.now.addingTimeInterval(-86_400)
        let dates =
            g.on { $0.publishedServerDates(since: cutoff) } ?? []
        for id in dates {
            guard let list: [UnavailableDTO] = try? await api.value(.get, "\(g.path)/sundays/\(id)/unavailable") else { continue }
            g.on { $0.applyUnavailable(list, for: id) }
        }
    }

    /// For a leader: reads the open reports on the group's posts, for the review list on Members. Only leaders may read them; an answer
    /// that does not come keeps the list as it was.
    private func pullReports(_ g: GroupScope) async {
        guard g.on({ $0.account?.church?.role.isLeader }) == true,
            let reports: [ReportDTO] = try? await api.value(.get, "\(g.path)/reports")
        else { return }
        g.on { $0.applyReports(reports) }
    }

    /// Sends this person's away dates when they changed here (PLS-327): the whole list, which the server keeps as sent, joined first with the
    /// one it holds now, so a change made on another phone since stays. A server without away dates (404) keeps the list unsent until a full round finds them; any other refusal
    /// brings the server's copy back, so this phone shows what the leaders see.
    private func sendAway(full: Bool) async throws {
        guard store.awayUnsent, full || !awayMissing, let me = store.myUserID else { return }
        do {
            store.joinMyAway(try await api.value(.get, "me/away"), for: me)
            // The same list already, or somebody else's sign-in by now.
            guard store.awayUnsent, store.myUserID == me else {
                awayMissing = false
                return
            }
            let ranges = store.myAway
            let kept: [AwayRange] = try await api.value(.put, "me/away", body: AwayBody(dates: ranges))
            awayMissing = false
            store.awaySent(ranges, kept: kept, by: me)
        } catch let error as APIError where error.status == 404 {
            awayMissing = true
        } catch let error as APIError where error.refusesChange {
            refusedInRound = true
            store.awayRefused(because: error.message, by: me)
            if let uid = store.myUserID, let mine: [AwayRange] = try? await api.value(.get, "me/away") { store.adoptMyAway(mine, for: uid) }
        }
    }

    /// Sends this person's settings on the starter songs the app carries that changed here: the server keeps one row per person and song
    /// for all their groups, and each group's `/changes` brings it to their other devices. A server without them (404) keeps them unsent
    /// until a full round finds them; a refusal drops that song's change, as it does a group song's.
    private func sendStarterPrefs(_ songs: [(id: String, prefs: SongPrefs)], full: Bool) async throws {
        guard full || !starterPrefsMissing else { return }
        for (id, sent) in songs {
            do {
                let _: StarterPrefDTO = try await api.value(.put, "me/starter-prefs/\(id)", body: store.state.prefBody(sent))
                starterPrefsMissing = false
                store.starterPrefSettled(id, sent)
            } catch let error as APIError where error.status == 404 {
                starterPrefsMissing = true
                return
            } catch let error as APIError where error.refusesChange {
                refusedInRound = true
                store.starterPrefRefused(id, sent, because: error.message)
            }
        }
    }

    /// The licensed catalog, on every full refresh of a church (PLS-310), whatever its `licensed-catalog` switch says: with the switch off
    /// the server still sends the catalog songs a date of the church holds, so a new phone plays that date (PLS-731), and Library lists a
    /// catalog song only while the switch is on (`SavedState.applyCatalog`). A band never asks. A server without the route (404) sends
    /// none (nil).
    private func readCatalog(_ g: GroupScope) async throws -> [SongDTO]? {
        guard g.on({ $0.kind == .church }) == true else { return nil }
        do { return try await api.value(.get, "\(g.path)/catalog-songs") } catch let error as APIError where error.isNotFound { return nil }
    }

    /// Asks for what changed, and for the catalog on a full refresh or where the answer holds a catalog song's key: the key counts from a name
    /// that only the catalog has (`SavedState+CatalogKeys`). A name corrected between the two requests would put one of them before the
    /// correction and the other after, so both are asked again until the version stays. `catalog` is nil where it was not read. A read that
    /// fails keeps what the phone holds, unless a key needs it: then the round stops, as it does for `/changes`.
    private func readChanges(_ g: GroupScope, at path: String, full: Bool, needsCatalog: Bool) async throws -> (changes: ChangesDTO, catalog: [SongDTO]??) {
        var changes: ChangesDTO = try await api.value(.get, path)
        let brings = g.on { $0.state.bringsCatalogKeys(changes) } == true
        guard full || needsCatalog || brings else { return (changes, nil) }
        var catalog: [SongDTO]?
        do { catalog = try await readCatalog(g) } catch {
            if needsCatalog || brings { throw error }
            return (changes, nil)
        }
        var versions = g.on { $0.state.catalogVersions } ?? [:]
        // A song this phone never held matters only where the answer holds a key on it.
        func changedMeanwhile(_ read: [SongDTO]) -> Bool {
            let withKeys = changes.songsWithKeys
            return read.contains { song in versions[song.id.uuidString].map { $0 != song.version } ?? withKeys.contains(song.id.uuidString) }
        }
        while let read = catalog, changedMeanwhile(read) {
            for song in read { versions[song.id.uuidString] = song.version }
            changes = try await api.value(.get, path)
            catalog = try await readCatalog(g)
        }
        return (changes, .some(catalog))
    }

    /// Whether the owner saved a catalog song since this phone took it, which may have corrected its key's name.
    private func isCatalogSaved(_ g: GroupScope) async throws -> Bool {
        guard let catalog = try await readCatalog(g) else { return false }
        return g.on { SavedState.isCatalogSaved(catalog, since: $0.state.catalogVersions) } == true
    }

    /// Reads a group that is not open, whose dates Home shows from a list of their own.
    private func pullClosed(_ g: GroupScope, needsCatalog: Bool = false) async throws {
        try await pull(g, full: false, needsCatalog: needsCatalog)
        g.on { $0.mutate { $0.listParkedDates() } }
    }

    /// The catalog of a group that is not open. A name corrected there comes with the rest of that group, whose keys count from it, and so do
    /// the dates its list left out for a key that may count from another name (`Store.applyParkedDates`).
    private func pullClosedCatalog(_ g: GroupScope) async throws {
        func isSaved(_ catalog: [SongDTO]?) -> Bool { g.on { SavedState.isCatalogSaved(catalog ?? [], since: $0.state.catalogVersions) } == true }
        var catalog = try await readCatalog(g)
        if g.on({ $0.state.sync?.dateList == .asked }) == true || isSaved(catalog) {
            try await pullClosed(g, needsCatalog: true)
            catalog = try await readCatalog(g)
            // Saved once more since: its keys are not here yet, so the next full refresh takes both.
            guard !isSaved(catalog) else { return }
        }
        let switchOn = catalogSwitch(g.id)
        g.on { $0.applyCatalog(catalog, switchOn: switchOn) }
    }

    /// Reads this person's away dates, so a change made on another phone shows here, and for a leader the group's members', for the
    /// rota (PLS-327). A server without away dates leaves both as they were.
    private func pullAway(_ g: GroupScope) async {
        if !store.awayUnsent, let uid = store.myUserID, let mine: [AwayRange] = try? await api.value(.get, "me/away") { store.adoptMyAway(mine, for: uid) }
        guard g.on({ $0.account?.church?.role.isLeader }) == true else {
            g.on { $0.clearGroupAway() }
            return
        }
        guard let list: [MemberAwayDTO] = try? await api.value(.get, "\(g.path)/away") else { return }
        g.on { $0.applyGroupAway(list) }
    }

    /// Deletes a group song on the server. A song a date's lineup uses answers 409: it is archived instead, so it leaves the library and keeps playing there.
    private func sendRemoveSong(_ id: String, in g: GroupScope) async throws {
        guard SavedState.isServerID(id) else {
            g.on { $0.finishRemovingSong(id) }
            return
        }
        do {
            try await api.run(.delete, "\(g.path)/songs/\(id)")
            g.on { $0.finishRemovingSong(id) }
        } catch let error as APIError where error.status == 404 {
            g.on { $0.finishRemovingSong(id) }
        } catch let error as APIError where error.isConflict {
            try await archiveSong(id, in: g)
        }
    }

    /// Takes a song out of the library with the leader's last words, for the dates that play it. Refused over this phone's own save whose
    /// answer was lost, it goes again on the version that save made. Refused over anyone else's, the removal ends and the phone takes their
    /// copy from the answer: a pull that ran while the removal waited skipped it, and the next one asks only for what changed since.
    private func archiveSong(_ id: String, in g: GroupScope) async throws {
        guard
            let body = g.on({ s -> SongBody? in
                guard var song = s.song(id), let version = s.state.sync?.songVersions[id] else { return nil }
                song.archived = true
                return s.state.songBody(song, baseVersion: version)
            }) ?? nil
        else {
            g.on { $0.finishRemovingSong(id) }
            return
        }
        do {
            let dto: SongDTO = try await api.value(.put, "\(g.path)/songs/\(id)", body: body)
            g.on { $0.applySaved(dto, replacing: id) }
        } catch let error as APIError where error.isConflict {
            guard let data = error.body, let conflict = APIClient.decode(SongConflictDTO.self, from: data) else { throw error }
            if g.on({ $0.takeOwnSave(conflict.server) }) == true {
                try await archiveSong(id, in: g)
                return
            }
            g.on { $0.applySaved(conflict.server, replacing: id) }
            // Their copy is still in the library, so the removal is refused like any other change, which shows the song again
            // (`Store.refuseSending`), in words of the app's own: this answer names no reason. A copy they archived is already what the
            // leader asked for.
            if !conflict.server.archived { throw APIError(status: 409, message: String(localized: "\(conflict.server.title) changed on the server")) }
        }
    }

    /// Saves a song: new ones are created (their local id becomes the server's), changed ones are sent with the version they were
    /// built on. A newer version on the server (409) keeps both and asks the person, unless it is this phone's own save whose answer was
    /// lost. A first save the phone gave up on may have reached the server: sent again with its key, it is answered with what the server
    /// holds, which an edit made here since, or another leader's, can have overtaken (`Store.applySongSaved`).
    private func sendSong(_ id: String, in g: GroupScope) async throws {
        guard let song = g.on({ $0.song(id) }) ?? nil else { return }
        // Only a leader changes a group's songs: say so, so the change is refused here and not finished as if the server had it.
        func leadersOnly() throws {
            guard g.on({ $0.account?.church?.role.isLeader }) == true else {
                throw APIError(status: 403, message: String(localized: "Only a leader can change the group's songs."))
            }
        }
        let bundled = SampleGroup.bundled.contains { $0.id == id } && !(g.on { $0.state.customSongs.contains { $0.id == id } } ?? false)
        if SavedState.isServerID(id), let body = g.on({ s in s.state.sync?.songVersions[id].map { s.state.songBody(song, baseVersion: $0) } }) ?? nil {
            try leadersOnly()
            g.on { $0.songSent(body, for: id) }
            do {
                let dto: SongDTO = try await api.value(.put, "\(g.path)/songs/\(id)", body: body)
                g.on { $0.applySaved(dto, replacing: id) }
            } catch let error as APIError where error.isConflict {
                guard let data = error.body, let conflict = APIClient.decode(SongConflictDTO.self, from: data) else { throw error }
                if g.on({ $0.takeOwnSave(conflict.server) }) == true { return }
                // The dates here take the name on a teammate's copy, so the ones that already have it are read first. `since` stays, because this
                // pull leaves out the song that is being asked about.
                if g.on({ $0.state.movesKeyName(conflict.server) }) == true { try await pull(g, full: false, keepsSince: true) }
                g.on { $0.recordConflict(mine: song, theirs: conflict.server) }
            }
            return
        }
        guard let words = g.on({ $0.state.songBody(song, baseVersion: nil) }) else { return }
        var body = words
        // A bundled song a lineup uses becomes an ordinary church song, listed in the church's library, even one of the eight retired starter songs.
        if bundled {
            body.source = "public_domain"
            body.archived = nil
        }
        body.clientID = g.on { $0.songClientID(for: id, sending: words) }
        let dto: SongDTO = try await firstSave(of: id, in: g) {
            try leadersOnly()
            return try await api.value(.post, "\(g.path)/songs", body: body)
        }
        g.on { s in
            s.applySongSaved(dto, replacing: id)
            if bundled { s.markAdopted(id) }
            if s.state.prefs[dto.id.uuidString] != nil { s.enqueue(.prefs(dto.id.uuidString)) }
        }
    }

    /// Sends the first save of a new song or date. A refusal, by the server or by the phone itself, is kept with the thing: any change of it can
    /// be the one that sends it first (its setlist, its parts, its publish), and its row then says it was not sent.
    private func firstSave<T>(of id: String, in g: GroupScope, _ send: () async throws -> T) async throws -> T {
        do { return try await send() } catch let error as APIError where error.refusesChange {
            let known = try await refusal(error, in: g)
            g.on { $0.firstSaveRefused(id, because: known.message) }
            throw known
        }
    }

    /// Creates a new Sunday on the server, or sends the words of it edited here (`DateChange`), which is nothing when only its setlist
    /// changed. Answers the Sunday's server id. A first save the phone gave up on may have reached the server: sent again with its key, it is
    /// answered with what the server holds, which an edit made here since, or another leader's, can have overtaken (`Store.applyDateSaved`).
    @discardableResult
    private func sendSunday(_ id: String, in g: GroupScope) async throws -> String {
        if SavedState.isServerID(id) {
            var refused: APIError?
            while let change = g.on({ $0.state.dateChange(id) }) ?? nil {
                do {
                    let _: (DateDTO, UnansweredSave?) = try await g.save(
                        .patch, "\(g.path)/sundays/\(id)", body: change.body, dateWords: change.words, by: api)
                    g.on { $0.dateHeard(change, for: id) }
                } catch let error as APIError where error.refusesChange {
                    let known = try await refusal(error, in: g)
                    // A refused place or set must not take a script note down with it.
                    if refused == nil { g.on { $0.partRefused(because: known.message) } }
                    refused = refused ?? known
                    g.on { $0.dateRefused(change, for: id) }
                }
            }
            if let refused { throw refused }
            return id
        }
        guard
            var body = g.on({ s -> DateBody? in
                guard let service = s.state.services?.first(where: { $0.id == id }) ?? s.state.sync?.leavingSunday(id) else { return nil }
                return s.state.sundayBody(service)
            }) ?? nil
        else { return id }
        body.clientID = g.on { $0.sundayClientID(for: id) }
        let dto: DateDTO = try await firstSave(of: id, in: g) {
            body.teamID = try await teamID(in: g)
            return try await api.value(.post, "\(g.path)/sundays", body: body)
        }
        g.on { $0.applyDateSaved(dto, replacing: id) }
        return dto.id.uuidString
    }

    /// Saves the lineup as ordered; every song in it is a church song on the server first. A song of the leader's own goes as the group's
    /// copy of it, never as itself (PLS-517). An own song the swap could not copy is not sent either: its id is no server id, so the
    /// body leaves it out, and the server's setlist goes without it until a later save can copy it, while the phone keeps it.
    /// Answers the Sunday's server id.
    /// While the phone holds the setlist as published, the save says `keepPublished` (`SetlistPhase.keepsPublishedOnSend`), with no second
    /// publish. Any other save leaves it out, and the server makes the setlist a draft too.
    /// The server refuses the whole save when another leader removed a song or a set this phone still names. The phone then takes the date as
    /// it is there, and the setlist goes once more as the leader has it (PRD 6.6 rule 21): their song in a removed set moves to the last one
    /// left, and one taken out of the setlist goes back in. A song deleted from the library stays out, and when this leader had just added it,
    /// the save still counts as refused, so no publish says the team has it.
    @discardableResult
    private func sendLineup(_ id: String, in g: GroupScope) async throws -> String {
        let sid = SavedState.isServerID(id) ? id : try await sendSunday(id, in: g)
        // A setlist whose answer was lost goes again before anything changed since, since only then is it known for the same save.
        if g.on({ $0.state.sync?.unanswered?.isSetlist(of: sid) }) != true {
            try await sendSets(sid, in: g)
            let unsent =
                g.on { s -> [String] in
                    s.swapOwnSongsForGroupCopies(in: sid)
                    return s.state.lineup(for: sid).entries.filter { !SavedState.isServerID($0.songID) && s.song($0.songID)?.own != true }.map(\.songID)
                } ?? []
            for songID in unsent { try await sendSong(songID, in: g) }
        }
        do { try await putLineup(sid, in: g) } catch let error as APIError where error.mayNameWhatIsGone {
            let added = Set(g.on { $0.state.lineup(for: sid).entries.filter { $0.lineupSongID == nil }.map(\.songID) } ?? [])
            let (date, fits) = try await readPlaces(of: sid, in: g)
            let deleted = try await songsDeleted(from: sid, besides: date, in: g)
            guard fits || !deleted.isEmpty else { throw error }
            let isEditLost = !deleted.isDisjoint(with: added)
            g.on {
                $0.mutate { $0.takeOut(deleted, of: sid) }
                // Said and held now: after a lost connection only the rest is left to send, and nothing tells that a song is missing.
                if isEditLost {
                    $0.partRefused(because: error.message)
                    $0.lineupRefused(sid)
                }
            }
            try await sendSets(sid, in: g)
            try await putLineup(sid, in: g)
            if isEditLost { throw error }
        }
        return sid
    }

    /// Reads a date after the server refused a change that named one of its songs or sets, and takes its places. `fits` says whether the
    /// setlist here may fit the date now.
    private func readPlaces(of id: String, in g: GroupScope) async throws -> (date: DateDTO, fits: Bool) {
        let date: DateDTO = try await api.value(.get, "\(g.path)/sundays/\(id)")
        return (date, g.on { $0.takePlaces(from: date) } ?? false)
    }

    /// The songs of the setlist here that another leader deleted from the library. One the server's setlist holds cannot be deleted.
    private func songsDeleted(from id: String, besides date: DateDTO, in g: GroupScope) async throws -> Set<String> {
        let held = Set(date.songs.map(\.songID.uuidString))
        var deleted = Set<String>()
        for songID in g.on({ $0.state.lineup(for: id).songIDs }) ?? [] where SavedState.isServerID(songID) && !held.contains(songID) {
            do { let _: SongDTO = try await api.value(.get, "\(g.path)/songs/\(songID)") } catch let error as APIError where error.isNotFound {
                deleted.insert(songID)
            }
        }
        return deleted
    }

    /// Sends a date's sets changed here before its setlist, which may have a song in one the server has not heard of. The date's own change waits
    /// behind the setlist then, and says so when the server refuses them.
    private func sendSets(_ id: String, in g: GroupScope) async throws {
        while let change = g.on({ $0.state.dateChange(id, of: [.sets]) }) ?? nil {
            do {
                let _: (DateDTO, UnansweredSave?) = try await g.save(
                    .patch, "\(g.path)/sundays/\(id)", body: change.body, dateWords: change.words, by: api)
            } catch let error as APIError where error.refusesChange { return }
            g.on { $0.dateHeard(change, for: id) }
        }
    }

    private func putLineup(_ sid: String, in g: GroupScope) async throws {
        guard
            let (songs, keep) = g.on({ s -> ([LineupSongBody], Bool) in
                let songs = s.state.lineup(for: sid).entries.compactMap { e -> LineupSongBody? in
                    guard let song = UUID(uuidString: e.songID) else { return nil }
                    return LineupSongBody(
                        id: e.lineupSongID.flatMap { UUID(uuidString: $0) }, songID: song, setIndex: e.set ?? 0,
                        key: e.key.map { s.state.serverKey($0, of: e.songID) }, songVersion: e.key == nil ? nil : s.state.catalogVersion(of: e.songID),
                        tempo: e.bpm, timeSignature: e.time, notes: ReferenceLink.serverNotes(note: e.note, links: e.links))
                }
                return (songs, s.state.services?.first { $0.id == sid }?.lineup.keepsPublishedOnSend == true)
            })
        else { return }
        let body = LineupBody(songs: songs, keepPublished: keep ? true : nil)
        let (dto, again): (DateDTO, UnansweredSave?) = try await g.save(.put, "\(g.path)/sundays/\(sid)/songs", body: body, by: api)
        g.on {
            if let again { $0.mutate { $0.takeSetlist(from: dto, answering: again) } } else { $0.adoptLineupIDs(dto, for: sid) }
            $0.keysSent(on: sid)
        }
    }

    /// A song's place in a server Sunday, saving the lineup first when the server does not know it yet. nil when the setlist has no such song.
    private func lineupSong(_ id: String, _ songID: String, in g: GroupScope) async throws -> (String, String, LineupEntry)? {
        var sid = id
        func entry(_ sunday: String) -> LineupEntry? { g.on { $0.state.lineup(for: sunday).entries.first { $0.songID == songID } } ?? nil }
        if !SavedState.isServerID(sid) || entry(sid).map({ $0.lineupSongID == nil }) == true { sid = try await sendLineup(id, in: g) }
        guard let found = entry(sid), let lineupSongID = found.lineupSongID else { return nil }
        return (sid, lineupSongID, found)
    }

    /// Sends a change to one song of a server Sunday, by the song's place there. A song another leader took out and put back has a new place,
    /// so the server does not know the one this phone named: the phone reads the date and the change goes once more. A song they only took out
    /// stays out, since a tempo, a key or a ready mark is no edit of the setlist.
    private func sendToSong(
        _ id: String, _ songID: String, in g: GroupScope, _ send: (_ date: String, _ lineupSongID: String, LineupEntry) async throws -> Void
    ) async throws {
        guard let (sid, named, entry) = try await lineupSong(id, songID, in: g) else { return }
        do { try await send("\(g.path)/sundays/\(sid)", named, entry) } catch let error as APIError where error.isNotFound {
            _ = try await readPlaces(of: sid, in: g)
            guard let (_, now, entry) = try await lineupSong(sid, songID, in: g), now != named else { throw error }
            try await send("\(g.path)/sundays/\(sid)", now, entry)
        }
    }

    private func teamID(in g: GroupScope) async throws -> UUID {
        guard let id = try await account.team(of: g.id) else {
            throw APIError(status: 400, message: String(localized: "This church has no team yet."))
        }
        return id
    }

    private func sendPost(_ id: String, in g: GroupScope) async throws {
        guard !SavedState.isServerID(id),
            let wire = g.on({ s in s.post(id).map { SongRequestWire.outgoing($0.kind, body: $0.body) } }) ?? nil
        else { return }
        let teamID = try await teamID(in: g)
        let dto: PostDTO = try await api.value(
            .post, "\(g.path)/teams/\(teamID.uuidString)/posts",
            body: PostBody(kind: wire.kind, body: wire.body, clientID: id))
        g.on { $0.renamePost(id, to: dto.id.uuidString) }
    }

    // MARK: Fetching

    /// Asks for what changed in the round's group. The answer is written to that group's rows wherever the group is by then (the open one,
    /// or parked if the person opened another meanwhile), and `since` moves only for a group whose whole answer was taken: a group opened
    /// meanwhile never takes another group's `since` and skips its own changes, and an answer with a date left out is asked for again.
    private func pull(_ g: GroupScope, full: Bool, keepsSince: Bool = false, needsCatalog: Bool = false) async throws {
        var path = "\(g.path)/changes"
        // Once per group the whole group is read again, for what an older app dropped (`SyncState.readsOnlyChanges`).
        if let since = g.on({ $0.state.sync?.readsOnlyChanges == true ? $0.since : nil }) ?? nil { path += "?since=\(APIClient.iso(since))" }
        let asked = account.reads.ask()
        let (changes, catalog) = try await readChanges(g, at: path, full: full, needsCatalog: needsCatalog)
        // An answer from before a change the person made meanwhile, such as a new name for someone, would undo it: `since` stays, so asked again
        // it brings the change and all the rest.
        let topics: [ReadOrder.Topic] = [.songs(g.id), .events(g.id), .dates(g.id), .people(g.id)]
        guard account.reads.keep(topics, asked: asked) else {
            return try await pull(g, full: full, keepsSince: keepsSince, needsCatalog: needsCatalog)
        }
        guard let leftOutDate = g.on({ $0.applyChanges(changes, catalog: catalog ?? nil) }) else { return }
        // `/changes` is not enough once the members or the role were read again, as every full round does (`DateList`).
        if g.on({ $0.askForDateList() }) == true {
            let asked = account.reads.ask()
            let sundays: [DateDTO] = try await api.value(.get, "\(g.path)/sundays")
            // A catalog song's key in the list counts from the name the catalog has by now: one corrected since `/changes` is read with it again.
            if g.on({ $0.state.bringsOtherCatalogKeys(in: sundays) }) == true, try await isCatalogSaved(g) {
                return try await pull(g, full: full, keepsSince: keepsSince, needsCatalog: true)
            }
            // An answer overtaken by a newer one is left out, and the list stays due unless that one brought it.
            if account.reads.keep(ReadOrder.Topic.dateList(g.id), asked: asked) { g.on { $0.applyDateList(sundays) } }
        }
        // Once per church: a phone that pulled before it knew events reads the ones added since, which `/changes` will not send again.
        if full, g.on({ $0.kind == .church && $0.state.sync?.eventsRead != true }) == true,
            let events: [GroupEventDTO] = try? await api.value(.get, "\(g.path)/events")
        {
            g.on { $0.applyEventList(events) }
        }
        if full {
            let starters: [SongDTO] = try await api.value(.get, "starter-songs")
            g.on { $0.applyStarters(starters) }
        }
        // After the dates, which may hold a song no list offers.
        if full, let catalog {
            let switchOn = catalogSwitch(g.id)
            g.on { $0.applyCatalog(catalog, switchOn: switchOn) }
        }
        if full {
            // Library lists the songs of every church, so a song whose licence ended leaves a church that is not open too.
            for group in store.groups where !group.isOpen {
                try? await pullClosedCatalog(GroupScope(store: store, id: group.id, isSignInCurrent: g.isSignInCurrent))
            }
        }
        if full, let teamID = g.on({ $0.state.account?.teamID }) ?? nil {
            let posts: [PostDTO] = try await api.value(.get, "\(g.path)/teams/\(teamID.uuidString)/posts")
            let blocks: [BlockDTO]? = try? await api.value(.get, "blocks")
            g.on { $0.applyFeed(posts, blocks: blocks) }
        }
        if full {
            await pullUnavailable(g)
            await pullReports(g)
            await pullAway(g)
        }
        g.on { $0.recordSync(at: .now, since: leftOutDate || keepsSince ? nil : changes.serverTime) }
    }
}

/// What asking the server for a song's versions answered.
enum ServerVersions: Equatable {
    case list([SongRevision])
    case notOnServer
    case unreachable
}
