import ChordKit
import Domain
import Foundation
import StarterSongs

/// How the saved church state merges with the server's answers (backend piece 6). These are plain functions on the state, so the store
/// changes it in one step and the tests can feed them real server answers without a network.
extension SavedState {
    /// Whether this device keeps a church that lives on the server.
    var isSynced: Bool { account?.church != nil && sync != nil }
    /// Every waiting change, the one on its way first.
    var queue: [OutboxOp] { Array(sync?.outbox ?? Outbox()) }

    static func isServerID(_ id: String) -> Bool { UUID(uuidString: id) != nil }

    func hasPending(_ op: OutboxOp) -> Bool { queue.contains(op) }

    /// A person's settings for a song are one on this phone in every group, while each group sends from its own queue: a starter song's
    /// settings changed in one group may still wait in that group's queue when another group's pull brings the server's older copy.
    /// A blocked group's queue is not sent, so it does not hold back the server's newer copy that another phone saved; its waiting op sends
    /// the phone's current settings once the group is unblocked. A save with no setting left to change, since another group's queue sent them
    /// all, holds nothing back either.
    func hasPendingPrefs(_ id: String) -> Bool {
        prefs[id]?.unsent != nil && (hasPending(.prefs(id)) || prefsWaitInAnotherGroup(id))
    }

    /// Whether the queue of a group that is not open still holds a save of this song's settings that will go.
    func prefsWaitInAnotherGroup(_ id: String) -> Bool {
        visibleParked.values.contains { !$0.church.blocked && $0.sync?.outbox.contains(.prefs(id)) == true }
    }

    func hasPendingSunday(_ id: String) -> Bool { sync?.outbox.holdsDate(id) == true }

    // MARK: Church events

    /// Merges the server's events: a deleted one leaves, the rest are kept by id. An event with a change still waiting to be sent is left as it is,
    /// and one deleted here stays out until the delete is sent, so a pull never puts the server's older copy over an edit or brings a delete back.
    mutating func applyEvents(_ dtos: [GroupEventDTO]) {
        guard sync != nil, !dtos.isEmpty else { return }
        var all = sync?.events ?? []
        for dto in dtos {
            let id = dto.id.uuidString
            guard !hasPending(.event(id)), !hasPending(.removeEvent(id)) else { continue }
            all.removeAll { $0.id == id }
            if dto.deletedAt == nil { all.append(GroupEvent(dto)) } else { noteRemoved(event: id) }
        }
        sync?.events = all
    }

    /// The server's copy of an event, from the answer to a change sent again: the pull that brought another leader's change of it may have been
    /// before the answer, and skipped it. An edit made since then waits, and stays.
    mutating func takeEvent(_ dto: GroupEventDTO) {
        let id = dto.id.uuidString
        guard sync?.outbox.waiting.contains(.event(id)) == false, let i = sync?.events.firstIndex(where: { $0.id == id }) else { return }
        sync?.events[i] = GroupEvent(dto)
    }

    /// The church's whole event list from the server, read once, merged with the same rules as `/changes`.
    mutating func applyEventList(_ dtos: [GroupEventDTO]) {
        applyEvents(dtos)
        sync?.eventsRead = true
    }

    /// The one place an event's delivery moves.
    mutating func moveEvent(_ id: String, _ event: EventDelivery.Event) {
        guard let i = sync?.events.firstIndex(where: { $0.id == id }) else { return }
        sync?.events[i].move(event)
    }

    /// The server took a new event: its local id becomes the server's, in the list and in the queue. An app before `SyncState.takeable` can have
    /// saved the server's copy of it beside the one made here, which takes its place, or the delete made here.
    mutating func renameEvent(_ old: String, to new: String) {
        moveEvent(old, .accepted)
        guard old != new else { return }
        var renamed = sync?.renamedEvents ?? [:]
        renamed[old] = new
        sync?.renamedEvents = renamed
        sync?.events.removeAll { $0.id == new }
        if let i = sync?.events.firstIndex(where: { $0.id == old }) { sync?.events[i].id = new }
        sync?.firstSave(.answered, for: old)
        sync?.move(
            .rename { op in
                switch op {
                case .event(old): .event(new)
                case .removeEvent(old): .removeEvent(new)
                default: op
                }
            })
    }

    // MARK: Songs

    /// The library: the server's starter songs (or the songs the app carries until it has any), the licensed catalog this church is
    /// offered, then the church's songs. A starter saved here as a song of the church's (an edit made while signed out keeps its id)
    /// shows as that song, not the bundled one. The eight retired starter songs are in it, archived, so a setlist or lineup that uses one
    /// plays it while no list shows it; a catalog song a held date plays after it left the catalog is in it the same way.
    var library: [Song] {
        var base: [Song]
        if let sync, !sync.starters.isEmpty { base = sync.starters } else { base = SampleGroup.bundled.filter { sync?.adopted.contains($0.id) != true } }
        base += sync?.catalog ?? []
        let saved = Set(customSongs.map(\.id))
        base = base.filter { !saved.contains($0.id) }.map { song in
            var s = song
            if let bpm = teamBpm[song.id] { s.bpm = bpm }
            return s
        }
        return base + customSongs
    }

    /// What lists offer: the library without the starter songs while the Starter songs switch is off, except the ones picked into the lists
    /// (`songbookPicks`), and without a catalog song whose licence has ended since the catalog was last read.
    var listedSongs: [Song] { listedSongs(of: library) }

    /// `listedSongs` from a `library` already read, so a pass that needs both builds that array once.
    func listedSongs(of library: [Song]) -> [Song] {
        let now = PLClock.now
        let picks = Set(songbookPicks)
        return (showStarterSongs == true ? library : library.filter { !$0.starter || picks.contains($0.id) })
            .filter { $0.archived != true && $0.licence?.isRunning(at: now) != false }
    }

    /// One song by id, the same answer as finding it in `library`, without building the library: a lookup per date on Home was
    /// rebuilding the whole array each time (PLS-567). A saved song hides the starter of its id, so it is looked up first.
    func song(_ id: String) -> Song? {
        if let saved = customSong(id) { return saved }
        var found: Song?
        if let sync, !sync.starters.isEmpty {
            found = sync.starters.first { $0.id == id }
        } else if sync?.adopted.contains(id) != true {
            found = SampleGroup.bundled.first { $0.id == id }
        }
        if found == nil { found = sync?.catalog.first { $0.id == id } }
        guard var song = found else { return nil }
        if let bpm = teamBpm[id] { song.bpm = bpm }
        return song
    }

    /// The body that saves a song on the server: the credits come from the chart's directives, else from the credit lines.
    func songBody(_ song: Song, baseVersion: Int?) -> SongBody { Self.songBody(song, baseVersion: baseVersion) }

    static func songBody(_ song: Song, baseVersion: Int?) -> SongBody {
        let meta = song.chart.meta
        // The chart names every credit printed under it (`SongCredits`), so a copyright line it lacks is one the song does not have.
        let copyright = meta["copyright"] ?? Song.copyrightNotStated
        let ccli = meta["ccli"] ?? SongEditorDraft.ccliNumber(in: song.credits)
        let publicDomain = copyright.lowercased().contains("public domain")
        return SongBody(
            title: song.title, artist: song.artist, writers: song.writersLine ?? song.artist,
            copyright: copyright, ccliSongNumber: ccli, source: publicDomain ? "public_domain" : "church_licensed",
            chordpro: song.chordPro, key: song.key, tempo: song.bpm, timeSignature: song.time, stageNote: song.stageNote ?? "",
            feel: song.feel ?? "", countIn: song.countInBars > 0, archived: song.archived == true ? true : nil, baseVersion: baseVersion)
    }

    func song(from dto: SongDTO, keeping local: Song? = nil) -> Song { Self.song(from: dto, keeping: local) }

    static func song(from dto: SongDTO, keeping local: Song? = nil) -> Song {
        var credits = [dto.writers, dto.copyright, dto.publisher].filter { !$0.isEmpty && $0 != Song.copyrightNotStated }
        if let n = dto.ccliSongNumber, !n.isEmpty { credits.append("CCLI Song #\(n)") }
        let licence = dto.licensor.flatMap { $0.isEmpty ? nil : SongLicence(licensor: $0, until: dto.licensedUntil, version: dto.version) }
        if let licence { credits.append(licence.creditLine) }
        return Song(
            id: dto.id.uuidString, title: dto.title, artist: dto.artist.isEmpty ? dto.writers : dto.artist,
            key: KeyNames.normalized(dto.key), time: dto.timeSignature, bpm: dto.tempo ?? local?.bpm ?? 80, starter: dto.starter && licence == nil,
            combined: local?.combined ?? false, credits: credits, chordPro: dto.chordpro,
            stageNote: dto.stageNote.isEmpty ? nil : dto.stageNote, feel: dto.feel.isEmpty ? nil : dto.feel,
            subdivision: local?.subdivision, countInBars: dto.countIn ? max(local?.countInBars ?? 1, 1) : 0, archived: dto.archived ? true : nil,
            licence: licence, addedAt: dto.createdAt ?? local?.addedAt)
    }

    /// Takes the licensed catalog songs the server sent this church. nil means it sent none: the group is a band, or the server has no
    /// catalog. A song is offered, so Library lists it, only while all three say so: the `licensed-catalog` switch as this phone read it
    /// (`switchOn`), the server (it sends a song a date of the church holds but the church is no longer offered as archived) and the
    /// licence's end. Every other song, sent now or kept from before, stays only while a date's lineup or the Just me setlist plays it,
    /// archived so no list shows it and that setlist keeps playing it; the rest go. The server sends the songs a date holds with the switch
    /// off too, so a new phone plays the date (PLS-731).
    mutating func applyCatalog(_ dtos: [SongDTO]?, switchOn: Bool, now: Date) {
        guard sync != nil else { return }
        let sent = (dtos ?? []).filter { $0.deletedAt == nil && !($0.licensor ?? "").isEmpty }.map { song(from: $0) }
        let sentIDs = Set(sent.map(\.id))
        let held = (sync?.catalog ?? []).filter { !sentIDs.contains($0.id) }
        let all = (sent + held).compactMap { song -> Song? in
            if switchOn, sentIDs.contains(song.id), song.archived != true, song.licence?.isRunning(at: now) == true { return song }
            guard isUsed(song.id) else { return nil }
            var s = song
            s.archived = true
            return s
        }
        sync?.catalog = all
    }

    /// Whether a date's lineup or the Just me setlist plays this song.
    func isUsed(_ id: String) -> Bool {
        (lineups ?? [:]).values.contains { $0.contains(id) } || (setlist?.songIDs.contains(id) ?? false)
    }

    /// Answers how far the copy moves the name of the song's key, for the keys held here that count from it.
    mutating func upsertSong(_ dto: SongDTO) -> KeyNameMove {
        let id = dto.id.uuidString
        let mine = customSong(id)
        var song = self.song(from: dto, keeping: mine)
        let move = readKeyName(of: song, over: mine)
        // A song deleted here while its save was on the way stays hidden until the delete is sent; the answer must not show it again.
        if hasPending(.removeSong(id)) { song.archived = true }
        if !replaceCustomSong(song) { appendCustomSong(song) }
        sync?.songHeard(id, version: dto.version)
        return move
    }

    /// The server's copy of a song just saved: a new song's local id becomes the server's.
    mutating func applySaved(_ dto: SongDTO, replacing localID: String) {
        let id = dto.id.uuidString
        if localID != id {
            renameSong(localID, to: id)
            sync?.firstSave(.answered, for: localID)
        }
        // A save of this song queued behind the one the server just took holds newer words than `dto`: they stay, and go as a change on
        // this version. A first save is left to its caller, which compares the words (`Store.applySongSaved`).
        var move: KeyNameMove
        if localID == id, sync?.outbox.waiting.contains(.song(id)) == true {
            move = readKeyName(of: song(from: dto), over: customSong(id), waits: true, ownSave: true)
            sync?.songHeard(id, version: dto.version)
        } else {
            move = upsertSong(dto)
        }
        // No date on the server plays a song it did not have.
        if localID != id { move.server = 0 }
        takeKeyName(move, of: id)
    }

    /// The server answered a first save with an older copy than the song here: my words stay, as a change on the version that save made.
    /// A newer version on the server then answers 409 and asks the person, like any other stale edit.
    mutating func keepEdit(_ mine: Song, over dto: SongDTO) {
        let id = dto.id.uuidString
        var song = mine
        song.id = id
        song.starter = dto.starter
        sync?.songVersions[id] = 1
        if let theirs = customSong(id) { correctKeyName(from: theirs, to: song) }
        _ = replaceCustomSong(song)
    }

    /// The id a song goes by now: a screen opened just before a song's first save was answered still holds the local id the server then
    /// replaced. A local id comes from the title, so a later song can take it, and then it names that song.
    func currentSongID(_ id: String) -> String {
        guard let new = sync?.renamedSongs[id], song(id) == nil else { return id }
        return new
    }

    mutating func renameSong(_ old: String, to new: String) {
        var renamed = sync?.renamedSongs ?? [:]
        renamed[old] = new
        sync?.renamedSongs = renamed
        let changedAt = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        // The whole read after a refusal can have brought the server's copy while the first save's answer was lost, and an app before
        // `SyncState.takeable` can have saved it: this one takes its place.
        if old != new, customSongs.contains(where: { $0.id == old }) { customSongs.removeAll { $0.id == new } }
        updateCustomSongs { song in
            if song.id == old { song.id = new }
            // An own song's link to a group's copy follows the copy to its server id, and goes to the person's other devices as a newer save of the song.
            guard song.own == true, let group = song.groupCopies?.first(where: { $0.value == old })?.key else { return }
            song.groupCopies?[group] = new
            song.changedAt = changedAt
        }
        // A starter song the app carries that a group takes as its own song keeps its settings too, as the starter Just me and the person's
        // other groups still show, so a change of them not yet sent still goes; any other song's settings move to its new id.
        if let p = prefs[old] {
            prefs[new] = p
            prefs[new]?.movedToNewSong()
            if !SampleGroup.bundled.contains(where: { $0.id == old }) { prefs[old] = nil }
        }
        if let r = revisions?.removeValue(forKey: old) { revisions?[new] = r }
        readyEvent(.songRenamed(from: old, to: new))
        for (service, var lineup) in lineups ?? [:] {
            for i in lineup.entries.indices where lineup.entries[i].songID == old { lineup.entries[i].songID = new }
            lineups?[service] = lineup
        }
        var drawn = false
        if let layers = ink.removeValue(forKey: old) {
            ink[new] = layers
            drawn = layers.contains { !$0.groups.isEmpty }
        }
        if let layers = sharedInk.removeValue(forKey: old) { sharedInk[new] = layers }
        var noted = false
        if let notes = lineNotes.removeValue(forKey: old) {
            lineNotes[new] = notes
            noted = notes.contains { $0.deleted != true }
        }
        if let notes = sharedLineNotes.removeValue(forKey: old) { sharedLineNotes[new] = notes }
        sync?.move(
            .rename { (op: OutboxOp) -> OutboxOp in
                switch op {
                case .song(old): .song(new)
                case .removeSong(old): .removeSong(new)
                case .prefs(old): .prefs(new)
                case .ready(let s, old): .ready(s, new)
                case .tempo(let s, old): .tempo(s, new)
                case .key(let s, old): .key(s, new)
                case .ink(old): .ink(new)
                case .lineNote(old): .lineNote(new)
                default: op
                }
            })
        // Ink drawn on the song before the server had it could not be sent; now that it goes by the server's id, it can.
        if drawn, !hasPending(.ink(new)) { sync?.move(.enqueue(.ink(new))) }
        if noted, !hasPending(.lineNote(new)) { sync?.move(.enqueue(.lineNote(new))) }
    }

    /// A song removed for good leaves nothing under its id: a new song with the same title or CCLI number gets the same id, and must not
    /// inherit the old one's saved versions, drawings, line notes or ready mark. Beside `renameSong`, which moves the same tables: a new
    /// table keyed by song id is added in both places. Answers what the person had put on it, for an editor still open on it (`Store.deletedMarkup`).
    mutating func forgetSong(_ id: String) -> SongMarkup {
        let mine = markup(on: id)
        customSongs.removeAll { $0.id == id }
        prefs[id] = nil
        revisions?[id] = nil
        readyEvent(.songForgotten(id))
        teamBpm[id] = nil
        ink[id] = nil
        sharedInk[id] = nil
        lineNotes[id] = nil
        sharedLineNotes[id] = nil
        return mine
    }

    /// The server refused a change because it holds a newer version. When that version is one of this phone's own saves, whose answer was
    /// lost, nobody else changed the song: the copy stands as that save's answer, and what was saved here since goes as a change on it.
    /// False when it is somebody else's, which the person is asked about (`recordConflict`).
    mutating func takeOwnSave(_ dto: SongDTO) -> Bool {
        let id = dto.id.uuidString
        guard sync?.unheardSongSaves[id]?.contains(where: { $0.made(dto) }) == true else { return false }
        let changedSince = customSong(id).map { !songBody($0, baseVersion: nil).made(dto) } ?? false
        // A removal waiting to go takes the song whole, with the words saved here since, so no change goes before it.
        if hasPending(.removeSong(id)) {
            sync?.move(.discard { $0 == .song(id) })
            sync?.songHeard(id, version: dto.version)
            return true
        }
        sync?.move(changedSince ? .enqueue(.song(id)) : .discard { $0 == .song(id) })
        applySaved(dto, replacing: id)
        return true
    }

    /// Whether the dates are read before the question about a teammate's copy. They take a corrected key name on it, so the ones that already have
    /// it have to be known first. And they decide whether an archived copy was removed: one this phone has not read may play it, or have let it go.
    func asksOnceDatesAreRead(_ theirs: SongDTO) -> Bool { theirs.archived || movesKeyName(theirs) }

    /// My edit and the server's newer copy, side by side. The server's copy is in the library now; both are kept as revisions.
    mutating func recordConflict(mine sent: Song, theirs: SongDTO) {
        // "Your version" is the song as the phone holds it now, which may be newer than the refused save. A save queued behind that one
        // waits for the person's pick: sent now, it would only send theirs back as a new version.
        let mine = customSong(sent.id) ?? sent
        sync?.move(.discard { $0 == .song(sent.id) })
        let conflict = SongConflict(
            mine: mine, theirs: song(from: theirs, keeping: mine), theirsVersion: theirs.version, myChords: prefs[mine.id]?.chords ?? MyChords())
        ask(conflict)
        let move = readKeyName(of: conflict.theirs, over: mine)
        if let i = customSongs.firstIndex(where: { $0.id == mine.id }) { customSongs[i] = conflict.theirs }
        sync?.songHeard(mine.id, version: theirs.version)
        takeKeyName(move, of: mine.id)
    }

    /// An edit made on a song a teammate has since changed (Edit chart's and the song editor's Save): the same question as a save the server
    /// answered 409, asked before anything is sent. The team's song is the library's now, as that question leaves it; a song a teammate removed
    /// for good is asked about on the copy the edit opened on, the last one the phone held. False, with nothing asked, when the phone holds no
    /// server copy of the song to ask against, or no group is open: there is no list the question could wait in.
    mutating func askWhoseChart(mine: Song, openedOn opening: SongEditorOpening) -> Bool {
        let theirs = customSongs.first { $0.id == mine.id }
        let version = sync?.songVersions[mine.id]
        guard sync != nil, theirs == nil || version != nil else { return false }
        // A removed song's version is never sent: Bring mine back makes a new song.
        let conflict = SongConflict(
            mine: mine, theirs: theirs ?? opening.song, theirsVersion: version ?? opening.version ?? 0, myChords: opening.chords)
        ask(conflict, gone: theirs == nil)
        return true
    }

    /// Puts the question up. Over a song that is `gone`, or that a teammate archived while no date plays it, it says so from the start: the
    /// pull that brings the removal may have come already, and it found no question to tell (`applyChanges`).
    /// Both charts go into the song's saved versions, so whichever is not picked stays in Versions.
    private mutating func ask(_ conflict: SongConflict, gone: Bool = false) {
        sync?.record(conflict)
        if gone || (conflict.theirs.archived == true && conflict.mine.archived != true && !isUsed(conflict.id)) { sync?.songDeleted(conflict.id) }
        var all = revisions ?? [:]
        var list = all[conflict.id] ?? []
        list.append(SongRevision(date: .now.addingTimeInterval(-1), song: conflict.mine))
        list.append(SongRevision(date: .now, song: conflict.theirs))
        all[conflict.id] = Array(list.suffix(10))
        revisions = all
    }

    /// The person's pick on a changed-on-the-server question: the one place the question is answered. Answers the song to queue for
    /// sending, if any. A song missing from the library while the question reads open was removed by a pull this phone has not recorded.
    mutating func resolve(songID id: String, choosing choice: SongConflict.Choice, newID: String) -> String? {
        if choice == .mine, !customSongs.contains(where: { $0.id == id }) { sync?.songDeleted(id) }
        guard let (conflict, outcome) = sync?.choose(choice, for: id) else { return nil }
        switch outcome {
        case .stillAsking, .keepTheirs: return nil
        case .sendMine(let version):
            sync?.songVersions[id] = version
            if let i = customSongs.firstIndex(where: { $0.id == id }) {
                correctKeyName(from: customSongs[i], to: conflict.mine)
                customSongs[i] = conflict.mine
            }
            takeBack(conflict.myChords, on: id)
            return id
        case .bringBack:
            var song = conflict.mine
            song.id = newID
            customSongs.append(song)
            takeMyPart(from: id, removed: conflict.theirs, to: newID)
            takeBack(conflict.myChords, on: newID)
            return newID
        }
    }

    // MARK: Prefs

    /// A person's settings on a song as a save sends them, with the names of those that were changed here and that the server has not taken yet.
    /// The progress mark, chord marks and added chords go only when they are among those: a server that does not read the names keeps its own
    /// when these three are left out.
    /// `id` is the song's where it may have a corrected key name the server does not have yet.
    func prefBody(_ p: SongPrefs, of id: String? = nil) -> PrefBody {
        PrefBody(
            changed: SongPrefs.KeptSetting.allCases.filter(p.isUnsent).flatMap(\.fields),
            viewKey: id.map { id in p.key.map { serverKey($0, of: id) } } ?? p.key, songVersion: p.key == nil ? nil : id.flatMap(ownCatalogKeyVersion),
            capo: p.capo, lyricsOnly: p.lyricsOnly, textSize: p.size, fitOn: p.fit, columns: p.columns == 0 ? "auto" : String(p.columns),
            showNotes: p.showNotes, practiceTempo: p.practiceBpm, chordMarks: p.isUnsent(.marks) ? p.marks ?? [] : nil,
            addedChords: p.isUnsent(.addedChords) ? p.addedChords ?? [] : nil, showDiagrams: p.showDiagrams,
            progress: p.isUnsent(.progress) ? p.progress?.rawValue ?? "" : nil)
    }

    mutating func applyPref(_ dto: PrefDTO) { applyPref(dto, to: dto.songID.uuidString) }

    /// The server's copy of a person's settings on a song replaces this phone's; a value an older server leaves out stays as it is here.
    mutating func applyPref(_ dto: some SongPrefValues, to id: String) {
        var p = prefs[id] ?? SongPrefs()
        p.key = dto.viewKey.map { heldKey($0, of: id) }
        p.capo = dto.capo
        // A choice held here stays one when the server does not call its false chosen: a server from before `lyricsOnlyChosen` did not note it.
        if dto.lyricsOnly || dto.lyricsOnlyChosen == true || p.lyricsOnly != nil { p.lyricsOnly = dto.lyricsOnly }
        p.size = dto.textSize
        p.fit = dto.fitOn
        p.columns = Int(dto.columns) ?? 0
        p.showNotes = dto.showNotes
        p.practiceBpm = dto.practiceTempo
        for setting in [SongPrefs.KeptSetting.key, .capo, .lyricsOnly, .textSize, .columns, .showNotes, .practiceBpm] { p.replaced(setting) }
        if let marks = dto.chordMarks {
            p.marks = marks.isEmpty ? nil : marks
            p.replaced(.marks)
        }
        if let added = dto.addedChords {
            p.addedChords = added.isEmpty ? nil : added
            p.replaced(.addedChords)
        }
        if let shown = dto.showDiagrams {
            p.showDiagrams = shown
            p.replaced(.showDiagrams)
        }
        if let mark = dto.progress {
            p.progress = SongProgress(server: mark)
            p.replaced(.progress)
        }
        prefs[id] = p
    }

    // MARK: Sundays

    /// The id a date made on this phone goes by until the server gives it one: the time it starts and the group it is in. A page keeps its
    /// date's id while another group opens, so the id must never name a date of that group, and in one group two dates can start together
    /// (a gig and its rehearsal). An id the server has replaced, or one of a removed date, is not used again: a page still open for the
    /// earlier date would read and change the new one.
    func newServiceID(for date: Date) -> String {
        let start = "s-\(Int(date.timeIntervalSince1970))"
        let base = currentGroupID.map { "\(start)-\($0.uuidString)" } ?? start
        func isTaken(_ id: String) -> Bool {
            services?.contains { $0.id == id } == true || sync?.renamedServices[id] != nil || sync?.removedServices.contains(id) == true
        }
        guard isTaken(base) else { return base }
        var n = 2
        while isTaken("\(base)-\(n)") { n += 1 }
        return "\(base)-\(n)"
    }

    /// The next Sunday at ten, for a church that has no Sunday on the server yet.
    private func placeholderService(now: Date, calendar: Calendar = .current) -> GroupDate {
        let next =
            calendar.nextDate(
                after: calendar.startOfDay(for: now).addingTimeInterval(-1), matching: DateComponents(hour: 10, minute: 0, weekday: 1),
                matchingPolicy: .nextTime) ?? now
        return GroupDate(id: newServiceID(for: next), date: next)
    }

    /// The services shown, never none because This Sunday reads the first: the schedule saved from the server from today on, or one
    /// empty Sunday when there is none yet. Without a church it is the sample schedule, or the copy kept for signing back in, which
    /// can be empty.
    func serviceList(now: Date = PLClock.now) -> [GroupDate] {
        let today = Calendar.current.startOfDay(for: now)
        let shown = isSynced ? (services ?? []).filter { $0.date >= today }.sorted { $0.date < $1.date } : services ?? SampleGroup.schedule
        return shown.isEmpty ? [placeholderService(now: now)] : shown
    }

    /// Records a removed date, so a page holding its id says it was removed.
    mutating func noteRemoved(_ id: String) {
        guard var sync else { return }
        var removed = sync.removedServices
        removed.insert(id)
        sync.removedServices = removed
        sync.dateHeard(Set(DateWord.allCases), sets: 0, for: id)
        sync.keysSentUnread.remove(id)
        self.sync = sync
    }

    /// Where a date stands for a page that holds its id (PLS-400): the one reader of the renames. `here` is a date on the schedule; `ended`
    /// is one that has passed and left the shown list; `arriving` is a server date this phone has not pulled yet (a push can name one first), so it may still come; `gone` is one that
    /// was removed, or a local date that is no longer on the schedule.
    func lookup(_ id: String, now: Date = PLClock.now) -> DateLookup {
        let current = currentServiceID(id)
        if let shown = serviceList(now: now).first(where: { $0.id == current }) { return .here(shown) }
        if isSynced, let past = services?.first(where: { $0.id == current }) { return .ended(past) }
        if isSynced, Self.isServerID(current), sync?.removedServices.contains(current) != true { return .arriving }
        return .gone
    }

    /// Where an event stands for a page that holds its id, the one reader of `renamedEvents`. `arriving` is a server event this phone has not
    /// pulled yet; `gone` is one that was deleted, or a local one that is no longer held.
    func lookup(event id: String) -> EventLookup {
        let current = sync?.renamedEvents[id] ?? id
        if let event = sync?.events.first(where: { $0.id == current }) { return .here(event) }
        if isSynced, GroupEvent.isServerID(current), sync?.removedEvents.contains(current) != true { return .arriving }
        return .gone
    }

    /// Records a removed event, so a page holding its id says it was removed.
    mutating func noteRemoved(event id: String) {
        guard sync != nil else { return }
        var removed = sync?.removedEvents ?? []
        removed.insert(id)
        sync?.removedEvents = removed
        sync?.eventHeard(Set(EventWord.allCases), for: id)
    }

    /// The server took these words of an event as `sent` had them, or refused them for good. A word edited again since it went is still to be sent.
    mutating func eventHeard(_ words: Set<EventWord>, of sent: GroupEvent) {
        let now = sync?.events.first { $0.id == sent.id } ?? sent
        sync?.eventHeard(words.subtracting(now.words(otherThan: sent)), for: sent.id)
    }

    /// The id a date goes by now: a page opened just before the date's first save was answered still holds the local id the server replaced.
    func currentServiceID(_ id: String) -> String { sync?.renamedServices[id] ?? id }

    /// The lineup of a date by the id a holder has, which follows the date to the server's id: a stage set started on a date planned offline
    /// keeps its songs and set labels when the server answers the date's first save.
    func lineup(for serviceID: String) -> Lineup {
        let serviceID = currentServiceID(serviceID)
        if let saved = lineups?[serviceID] { return saved }
        return !isSynced && serviceID == SampleGroup.schedule[0].id ? SampleGroup.defaultLineup : Lineup()
    }

    /// The body that saves a Sunday's date, link and script note on the server. The reference link is the Sunday's `notes`.
    func sundayBody(_ service: GroupDate) -> DateBody {
        let lineup = lineup(for: service.id)
        return DateBody(
            serviceAt: service.date, notes: lineup.link ?? "", scriptNote: lineup.scriptNote ?? "", kind: service.kind.rawValue, place: service.place,
            sets: service.sets.map { SetBody(name: $0.name, minutes: $0.minutes) })
    }

    /// Notes which of a date's words an edit changed: what its next save carries, or, while its first save has no answer, what the phone keeps
    /// over that answer (`applyDateSaved`).
    mutating func noteDateEdit(of id: String, from before: DateBody, to after: DateBody) {
        let words = after.words(otherThan: before)
        guard Self.isServerID(id) else {
            sync?.firstSave(.dateEditedHere(words), for: id)
            return
        }
        sync?.dateEdited(words, for: id)
        if let had = before.sets?.count, let left = after.sets?.count, left < had { sync?.setsRemoved(leaving: left, for: id) }
    }

    /// The next change a date on the server still has to be told, out of these words; nil when nobody edited one here since the last change.
    /// The sets go first and on their own, so that a refused place or time does not take them down, and then the other words the team reads at
    /// once: sent with a new script note or link, both would wait with it for the next publish. A set removed and added again goes as two
    /// changes, the fewer sets first (`SyncState.fewestSets`).
    /// Before any of them goes the change whose answer was lost, whichever words are asked for.
    func dateChange(_ id: String, of some: Set<DateWord> = Set(DateWord.allCases)) -> DateChange? {
        if let unanswered = sync?.unanswered?.dateChange(of: id) { return unanswered }
        guard let words = sync?.unsentDateWords[id]?.intersection(some), !words.isEmpty, let service = services?.first(where: { $0.id == id }) else {
            return nil
        }
        var date = sundayBody(service)
        if words.contains(.sets) {
            if let fewest = sync?.fewestSets[id], let sets = date.sets, fewest < sets.count { date.sets = Array(sets.prefix(fewest)) }
            return DateChange(words: [.sets], date: date)
        }
        let atOnce = words.subtracting([.link, .scriptNote])
        return DateChange(words: atOnce.isEmpty ? words : atOnce, date: date)
    }

    /// The server took a date's change, or refused it for good. A word edited again since it went is still to be sent.
    mutating func dateHeard(_ change: DateChange, for id: String) {
        let now = services?.first { $0.id == id }.map { sundayBody($0) } ?? change.date
        sync?.dateHeard(change.words.subtracting(now.words(otherThan: change.date)), sets: change.body.sets?.count, for: id)
    }

    /// The line Settings shows, and the whole group read once with the next pull, which brings back the server's copy of what it refused.
    mutating func noteRefusal(_ message: String) {
        sync?.lastRefusal = message
        sync?.since = nil
    }

    /// Moves the songs of a date's removed set into the last set left.
    mutating func keepSongsInSets(of id: String) {
        guard let count = services?.first(where: { $0.id == id })?.setCount, var lineup = lineups?[id], lineup.keepInSets(count) else { return }
        lineups?[id] = lineup
    }

    /// Puts these words of the server's copy on the date here.
    mutating func takeDateWords(_ words: Set<DateWord>, from dto: DateDTO) {
        let id = dto.id.uuidString
        guard !words.isEmpty, var all = services, let i = all.firstIndex(where: { $0.id == id }) else { return }
        let (theirs, theirLineup) = apply(dto)
        var mine = lineup(for: id)
        if words.contains(.link) { mine.link = theirLineup.link }
        if words.contains(.scriptNote) { mine.scriptNote = theirLineup.scriptNote }
        if words.contains(.kind) { all[i].kind = theirs.kind }
        if words.contains(.time) { all[i].date = theirs.date }
        if words.contains(.place) { all[i].place = theirs.place }
        if words.contains(.sets) { all[i].sets = theirs.sets }
        services = all.sorted { $0.date < $1.date }
        if words.contains(.sets) { mine.keepInSets(theirs.setCount) }
        lineups = (lineups ?? [:]).merging([id: mine]) { $1 }
    }

    /// A Sunday from the server as the app keeps it: the service and its lineup. The reference link is the Sunday's `notes`.
    func apply(_ d: DateDTO, from current: SetlistPhase = .none) -> (GroupDate, Lineup) {
        let (assignments, people) = parts(of: d)
        let entries = d.songs.sorted { $0.position < $1.position }.map { s -> LineupEntry in
            let words = ReferenceLink.split(serverNotes: s.notes)
            return LineupEntry(
                songID: s.songID.uuidString, key: heldKey(KeyNames.normalized(s.key), of: s.songID.uuidString), bpm: s.tempo, time: s.timeSignature,
                note: words.note, links: words.links,
                set: s.setIndex == 0 ? nil : s.setIndex, lineupSongID: s.id.uuidString)
        }
        let lineup = Lineup(entries: entries, scriptNote: d.scriptNote.isEmpty ? nil : d.scriptNote, link: d.notes.isEmpty ? nil : d.notes)
        let state = current.after(.pulled(publishedAt: d.publishedAt, firstPublishedAt: d.firstPublishedAt, songCount: d.songs.count))
        return (
            GroupDate(
                id: d.id.uuidString, date: d.serviceAt, lineup: state, assignments: assignments, kind: DateKind(rawValue: d.kind) ?? .service,
                place: d.place, sets: d.sets.map { GigSet(name: $0.name, minutes: $0.minutes) }, people: people), lineup
        )
    }

    /// The server took a new date: its local id becomes the server's, in the schedule and in the queue. While the answer was lost, the group's
    /// date list can have brought the server's copy of it (`applyParkedDates`): the one made here takes its place, or the delete made here.
    mutating func renameService(_ old: String, to new: String) {
        sync?.firstSave(.answered, for: old)
        var renamed = sync?.renamedServices ?? [:]
        renamed[old] = new
        sync?.renamedServices = renamed
        // As with a song (`renameSong`), but the copy also goes when the date made here was deleted and only its delete is left to send.
        if old != new, services?.contains(where: { $0.id == new }) == true {
            services?.removeAll { $0.id == new }
            sync?.dateList(.copyReplaced)
        }
        for i in (services ?? []).indices where services?[i].id == old { services?[i].id = new }
        if let l = lineups?.removeValue(forKey: old) { lineups?[new] = l }
        readyEvent(.dateRenamed(from: old, to: new))
        sync?.move(
            .rename { (op: OutboxOp) -> OutboxOp in
                switch op {
                case .sunday(old): .sunday(new)
                case .lineup(old): .lineup(new)
                case .roles(old): .roles(new)
                case .publish(old): .publish(new)
                case .tempo(old, let s): .tempo(new, s)
                case .key(old, let s): .key(new, s)
                case .ready(old, let s): .ready(new, s)
                case .removeService(old): .removeService(new)
                case .liveEnd(old, let run): .liveEnd(new, run: run)
                case .cantMake(old): .cantMake(new)
                default: op
                }
            })
    }

    /// Moves a date's setlist to the phase the event leads to.
    mutating func setlistEvent(_ event: SetlistPhase.Event, for serviceID: String) {
        guard let i = services?.firstIndex(where: { $0.id == serviceID }), let phase = services?[i].lineup else { return }
        services?[i].lineup = phase.after(event)
    }

    /// Takes a date off the schedule with its lineup and drops what was queued for it, except the change on its way (a send already under way).
    mutating func removeService(_ id: String, keepingFirstSave: Bool = false) {
        noteRemoved(id)
        if !keepingFirstSave { sync?.firstSave(.dropped, for: id) }
        services?.removeAll { $0.id == id }
        lineups?[id] = nil
        readyEvent(.dateRemoved(id))
        sync?.cantMake.remove(id)
        sync?.unavailable[id] = nil
        sync?.move(
            .discard { op in
                switch op {
                case .sunday(id): !keepingFirstSave
                case .lineup(id), .roles(id), .publish(id), .tempo(id, _), .key(id, _), .ready(id, _), .cantMake(id): true
                default: false
                }
            })
    }

    // MARK: Pulling

    /// Merges one `/changes` answer. Anything this device still has queued wins over the server's copy of the same thing.
    /// Answers whether a date was left out for that reason: the queued change may touch only part of the date (a ready mark), and the
    /// server sends the rest once, so the next pull has to ask from before this answer again.
    /// `catalog` is the catalog as the server had it when it gave the answer, where the round read it.
    @discardableResult
    mutating func applyChanges(_ c: ChangesDTO, catalog: [SongDTO]? = nil) -> Bool {
        applyPeople(c.people ?? [])
        applyEvents(c.events ?? [])
        let playedByDatesInAnswer = Set(c.sundays.filter { $0.deletedAt == nil }.flatMap { $0.songs.map(\.songID) })
        let (heldLineups, heldPrefs) = (lineups ?? [:], prefs)
        var keyNames: [String: KeyNameMove] = [:]
        var archived: [String] = []
        for dto in c.songs where !dto.starter {
            let id = dto.id.uuidString
            if hasPending(.song(id)) || hasPending(.removeSong(id)) {
                if dto.deletedAt == nil { keyNames[id] = readKeyName(of: song(from: dto), over: customSong(id), waits: true) }
            } else if dto.deletedAt != nil {
                customSongs.removeAll { $0.id == id }
                sync?.songHeard(id, version: nil)
                sync?.songDeleted(id)
            } else {
                // Archived or not: the server sends an archived song once, and a date that plays it may come in any later answer (a draft its
                // leader publishes). No list shows it.
                keyNames[id] = upsertSong(dto)
                if dto.archived, !playedByDatesInAnswer.contains(dto.id) { archived.append(id) }
            }
        }
        for dto in c.prefs where !hasPendingPrefs(dto.songID.uuidString) { applyPref(dto) }
        applyStarterPrefs(c.starterPrefs ?? [])
        let leftOutDate = takeDates(c.sundays)
        // After the dates: one of them can have let the song go in this same answer.
        for id in archived where !isUsed(id) { sync?.songDeleted(id) }
        takeCatalogNames(catalog ?? [], in: c, over: heldLineups, and: heldPrefs)
        takeKeyNames(keyNames, in: c, over: heldLineups, and: heldPrefs)
        for m in c.readyMarks { sync?.readyMarks[m.lineupSongID.uuidString, default: [:]][m.userID.uuidString] = m.ready }
        for n in c.notes ?? [] { applyNote(n) }
        refreshMyReady()
        return leftOutDate
    }

    // MARK: Drawings

    /// One song note from the server: this person's own drawing (another device drew or erased it) replaces the layer in its view, unless a
    /// change of that layer is still queued, which wins; a teammate's shared drawing goes beside the song, read-only; a tombstone takes the
    /// note's layer away from wherever it was. A note that is not a drawing (a typed note from a later screen) is left alone.
    mutating func applyNote(_ n: NoteDTO) {
        if n.isGone {
            removeLineNote(withNoteID: n.id.uuidString, on: n.songID.uuidString)
        } else if InkLayer.note(in: n.body) == nil {
            applyLineNote(n)
            return
        }
        let songID = n.songID.uuidString
        let noteID = n.id.uuidString
        var mine = ink[songID] ?? []
        var theirs = sharedInk[songID] ?? []
        let pendingMine = hasPending(.ink(songID))
        let song = song(songID)
        let held = (mine + theirs).first { $0.noteID == noteID }
        func received(author: String?) -> InkLayer? {
            guard var layer = InkLayer(note: n, author: author) else { return nil }
            guard layer.chart?.chordPro == nil, let held, held.chart != nil else { return layer }
            if held.chart?.chordPro != nil, let song { return layer.placed(by: held, on: song) }
            // An app from before drawings named their chart sends the key the note was first made in, whatever a leader calls it since.
            if layer.chart == nil {
                layer.key = held.key
                layer.chart = held.chart
            }
            return layer
        }
        func named(_ layer: InkLayer) -> InkLayer { song.map { layer.named(on: $0) } ?? layer }
        func isCopy(_ mine: InkLayer, of layer: InkLayer) -> Bool {
            mine.noteID == noteID || mine.noteID == nil && named(mine).matches(named(layer))
        }
        theirs.removeAll { $0.noteID == noteID }
        if n.isGone {
            mine.removeAll { $0.noteID == noteID && !(pendingMine && $0.waits) }
        } else if n.authorID == account?.user.id {
            if let layer = received(author: nil), !(pendingMine && mine.contains { $0.waits && isCopy($0, of: layer) }) {
                // A layer with a note of its own stays: after a corrected name one view can have two, such as one an older app made anew
                // when it hid the first. They show together until the person's next change folds them (`InkView.drawn`).
                mine.removeAll { isCopy($0, of: layer) }
                mine.append(layer)
            }
        } else if let author = n.authorID, let layer = received(author: name(of: author) ?? String(localized: "A teammate")) {
            theirs.append(layer)
        }
        var all = ink
        all[songID] = mine.isEmpty ? nil : mine
        ink = all
        var shared = sharedInk
        shared[songID] = theirs.isEmpty ? nil : theirs
        sharedInk = shared
    }

    /// A typed note from the server: this person's own (another device wrote or changed it) replaces theirs at its place, unless a change of
    /// it is still queued, which wins; a teammate's shared note goes beside the song, read-only.
    private mutating func applyLineNote(_ n: NoteDTO) {
        let songID = n.songID.uuidString
        let noteID = n.id.uuidString
        var theirs = sharedLineNotes[songID] ?? []
        theirs.removeAll { $0.noteID == noteID }
        if n.authorID == account?.user.id {
            var mine = lineNotes[songID] ?? []
            func isCopy(_ note: LineNote) -> Bool { note.noteID == noteID || note.sits(at: n.sectionIndex ?? 0, n.lineIndex ?? 0) }
            if hasPending(.lineNote(songID)), mine.contains(where: { $0.waits && isCopy($0) }) { return }
            mine.removeAll(where: isCopy)
            mine.append(
                LineNote(
                    section: n.sectionIndex ?? 0, line: n.lineIndex ?? 0, text: n.body, noteID: noteID,
                    lineupSongID: n.lineupSongID?.uuidString, shared: n.shared ? true : nil))
            var all = lineNotes
            all[songID] = mine
            lineNotes = all
            return
        } else if let author = n.authorID {
            theirs.append(
                LineNote(
                    section: n.sectionIndex ?? 0, line: n.lineIndex ?? 0, text: n.body, noteID: noteID,
                    lineupSongID: n.lineupSongID?.uuidString, shared: true, author: name(of: author) ?? String(localized: "A teammate")))
        }
        var shared = sharedLineNotes
        shared[songID] = theirs.isEmpty ? nil : theirs
        sharedLineNotes = shared
    }

    /// A note the server took away (deleted, unshared or moved out of reach) leaves wherever it was kept; one still queued here stays.
    private mutating func removeLineNote(withNoteID noteID: String, on songID: String) {
        let isPending = hasPending(.lineNote(songID))
        if var mine = lineNotes[songID] {
            mine.removeAll { $0.noteID == noteID && !(isPending && $0.waits) }
            lineNotes[songID] = mine.isEmpty ? nil : mine
        }
        if var theirs = sharedLineNotes[songID] {
            theirs.removeAll { $0.noteID == noteID }
            sharedLineNotes[songID] = theirs.isEmpty ? nil : theirs
        }
    }

    /// This person's own ready marks for every date held, as the server last said; a mark still queued stands. Marks of dates that
    /// have passed or left the schedule end here.
    mutating func refreshMyReady() {
        guard let me = account?.user.id.uuidString else { return }
        let current = serviceList()
        readyEvent(.datesKept(Set(current.map(\.id))))
        for service in current {
            for entry in lineup(for: service.id).entries {
                guard !hasPending(.ready(service.id, entry.songID)), let ls = entry.lineupSongID else { continue }
                readyEvent(.pulled(date: service.id, song: entry.songID, ready: sync?.readyMarks[ls]?[me] == true))
            }
        }
    }

    /// Whether a teammate has marked every song of this Sunday's lineup ready on the server.
    func serverSaysReady(_ person: PersonKey) -> Bool {
        guard let uid = person.account?.uuidString, let sunday = serviceList().first?.id else { return false }
        let entries = lineup(for: sunday).entries
        return !entries.isEmpty && entries.allSatisfy { $0.lineupSongID.flatMap { sync?.readyMarks[$0]?[uid] } == true }
    }

    // MARK: Can't make it

    /// Whether this person told the leader they cannot make the date.
    func cantMake(_ serviceID: String) -> Bool { sync?.cantMake.contains(currentServiceID(serviceID)) == true }

    /// Who cannot make the date, by account, as the server last told this leader. Empty for anyone else.
    func unavailable(_ serviceID: String) -> [PersonKey] {
        (sync?.unavailable[currentServiceID(serviceID)] ?? []).compactMap { UUID(uuidString: $0).map(PersonKey.account) }
    }

    /// The server's word on this person's own can't make it answer for a date, which a second phone or a reinstall has not heard. An answer
    /// still waiting to be sent wins, and a server that sends none leaves the mark as it is.
    mutating func adoptCantMake(_ d: DateDTO) {
        let id = d.id.uuidString
        guard let answered = d.cantMake, !hasPending(.cantMake(id)) else { return }
        var marks = sync?.cantMake ?? []
        if answered { marks.insert(id) } else { marks.remove(id) }
        sync?.cantMake = marks
    }

    /// The leader's list for one date, as the server just said it.
    mutating func applyUnavailable(_ dtos: [UnavailableDTO], for serviceID: String) {
        var all = sync?.unavailable ?? [:]
        let ids = dtos.map { $0.userID.uuidString }
        all[serviceID] = ids.isEmpty ? nil : ids
        sync?.unavailable = all
    }

    // MARK: The feed

    /// The id a post has now, for a holder that kept the one it had (the post menu and its alert open while the send was answered).
    func currentPostID(_ id: String) -> String { sync?.renamedPosts?[id] ?? id }

    /// The one place a post's delivery moves.
    mutating func movePost(_ id: String, _ event: PostDelivery.Event) {
        guard let i = team?.posts.firstIndex(where: { $0.id == id }) else { return }
        team?.posts[i].move(event)
        if team?.posts[i].deliveryState == .withdrawn { team?.posts.remove(at: i) }
    }

    /// A store saved before announcements were closed by id kept the closed announcement's words. Read once at launch: the newest
    /// announcement with those words counts as closed, then the words go. A parked group's words are read the same way.
    mutating func migrateLegacyAnnouncement() {
        func closedID(_ text: String, in team: TeamState?) -> String? {
            if text == SampleGroup.announcement.text { return SampleGroup.announcementID }
            return team?.posts.filter { $0.kind == .announcement && $0.body == text }.max { $0.createdAt < $1.createdAt }?.id
        }
        if let text = dismissedAnnouncement {
            dismissedAnnouncement = nil
            if let id = closedID(text, in: team) { team?.closedAnnouncements.insert(id) }
        }
        for (key, var group) in parked {
            guard let text = group.dismissedAnnouncement else { continue }
            group.dismissedAnnouncement = nil
            if let id = closedID(text, in: group.team) {
                var t = group.team ?? TeamState()
                t.closedAnnouncements.insert(id)
                group.team = t
            }
            parked[key] = group
        }
    }

    mutating func renamePost(_ old: String, to new: String) {
        movePost(old, .accepted)
        if sync != nil {
            var renamed = sync?.renamedPosts ?? [:]
            renamed[old] = new
            sync?.renamedPosts = renamed
        }
        for i in (team?.posts ?? []).indices where team?.posts[i].id == old { team?.posts[i].id = new }
        if team?.reported.remove(old) != nil { team?.reported.insert(new) }
        if team?.removed.remove(old) != nil { team?.removed.insert(new) }
        if team?.closedAnnouncements.remove(old) != nil { team?.closedAnnouncements.insert(new) }
        sync?.move(
            .rename { (op: OutboxOp) -> OutboxOp in
                switch op {
                case .post(old): .post(new)
                case .removePost(old): .removePost(new)
                case .report(old): .report(new)
                default: op
                }
            })
    }

    func post(from d: PostDTO) -> Post {
        let wire = SongRequestWire.incoming(kind: d.kind, body: d.body)
        return Post(
            id: d.id.uuidString, kind: wire.kind, author: d.authorName, authorKey: .account(d.authorID), body: wire.body, verse: d.verse,
            createdAt: d.createdAt ?? .now, pinned: d.pinned)
    }

    /// The leader's review list as the server just said it. A report this leader decided on that is still queued to go stays off it: the
    /// answer may have left the server before the decision reached it.
    mutating func applyReports(_ dtos: [ReportDTO]) {
        let open = dtos.filter { !hasPending(.resolveReport($0.id.uuidString)) }
        sync?.reports = open
    }

    /// The leader decided on a post: its open reports leave the list, and the ids go back to be sent as resolved.
    mutating func takeReports(on postID: String) -> [String] {
        let taken = (sync?.reports ?? []).filter { $0.postID.uuidString == postID }.map { $0.id.uuidString }
        let left = (sync?.reports ?? []).filter { $0.postID.uuidString != postID }
        sync?.reports = left
        return taken
    }

    /// Replaces the feed with the server's, keeping posts not yet sent and the blocks still queued.
    mutating func applyFeed(_ dtos: [PostDTO], blocks: [BlockDTO]?) {
        var t = team ?? TeamState()
        let local = t.posts.filter { !Self.isServerID($0.id) }
        t.posts = dtos.map { post(from: $0) } + local
        if let blocks {
            for person in t.blocked where !hasPending(.block(person)) { t.blocked.remove(person) }
            for b in blocks where !hasPending(.block(.account(b.userID))) { t.blocked.insert(.account(b.userID)) }
        }
        team = t
    }
}
