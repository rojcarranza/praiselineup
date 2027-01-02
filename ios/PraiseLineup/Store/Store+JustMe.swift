import Domain
import Foundation

/// Just me (PRD 6.2 I, screens 25 and 32): a person who plays alone, with no account. Their own songs stay on this device
/// and, while payment is on (`Payments`), the first 30 are free. With payment off there is no limit.
extension Store {
    static let freeSongLimit = 30

    /// Chose Just me and has not joined a church since.
    var isJustMe: Bool { groupStore.isJustMe }

    var hasPlus: Bool { contentState.plus == true }

    /// Songs this person added for themselves; starter songs and group songs never count.
    var ownSongCount: Int { contentState.customSongs.filter { $0.own == true && $0.archived != true }.count }

    var freeSongsLeft: Int { max(0, Self.freeSongLimit - ownSongCount) }

    /// A Just me player on the free tier with all 30 used gets the Plus offer instead of a new song.
    var canAddOwnSong: Bool { !Payments.enabled || !isJustMe || hasPlus || ownSongCount < Self.freeSongLimit }

    /// Songs of this person's own past the free limit need Plus, in a group or not (PRD L: group songs never count).
    var canAddMine: Bool { !Payments.enabled || hasPlus || ownSongCount < Self.freeSongLimit }

    /// Whether a new song saved now is this person's own. Only a leader adds to a group's library (PRD Q15): a member's new song is their own,
    /// kept apart from the group's songs, so it is never queued for a send the server would refuse and Sign out, keep my songs keeps it.
    /// A song picked for Mine is Mine however many groups are left at Save, and so is one picked for a group the person has left:
    /// in another group it would leave the phone with that group (rule R30). With nobody signed in, or the sign-in ended by the server, no group
    /// can take a picked song, so it is theirs too. The sample church, which has a name for the person and no account, keeps every new song as its
    /// own, since its setlists take no song of the person's.
    var newSongIsMine: Bool {
        // A song nobody was asked about, typed before a sign-in, waits for the group it finds (`syncChurch`), at most until the file is read
        // again (`claimLooseSongs`).
        guard let account = contentState.account else { return isJustMe || (addPick != nil && contentState.memberName == nil) }
        guard account.church != nil, case .group(let id) = addTarget else { return true }
        return !groupsToAddTo.contains { $0.church.id == id }
    }

    /// Add song and `add(_:)` share this check, so the sheet offers Plus exactly when a save would be refused.
    var canAddNewSong: Bool { newSongIsMine ? canAddMine : canAddOwnSong }

    /// Just me: this device is the whole app, no sign-in, no network. A new start lists no songs and the person picks their own (PLS-923,
    /// `FirstSongs`). A Songbook switch already set, on or off, keeps its value, so no existing player loses a song.
    /// `starterSongs: true` starts with every Songbook song on, as installs did before (PLS-435); tests and pictures that need songs use it.
    func startJustMe(starterSongs: Bool = false) {
        mutate {
            $0.justMe = true
            if starterSongs, $0.showStarterSongs == nil { $0.showStarterSongs = true }
        }
    }

    /// Plus is on: the App Store holds the purchase (or restored it), or a launch argument set it for a picture.
    func grantPlus() { if !hasPlus { mutate { $0.plus = true } } }

    /// Apple took the purchase back. The songs stay on this device; only the 30-song limit and sync come back.
    func revokePlus() { if hasPlus { mutate { $0.plus = nil } } }

    // MARK: Plus sync

    /// The own songs the server should hold. A song saved before sync existed has no time and loses to any real edit.
    func ownSongsForSync() -> [OwnSongDTO] {
        let kept = state.customSongs.filter { $0.own == true }.compactMap { song -> OwnSongDTO? in
            let body: Data
            do { body = try JSONEncoder().encode(song) } catch {
                PLLog.sync.error("Own song \(song.id, privacy: .public) not encoded, so not sent: \(PLLog.describe(error), privacy: .public)")
                return nil
            }
            let from = (state.unsent.ownSongs[song.id] ?? nil).flatMap { try? JSONEncoder().encode($0) }
            return OwnSongDTO(
                id: song.id, body: String(decoding: body, as: UTF8.self), updatedAt: song.changedAt ?? Date(timeIntervalSince1970: 1), deleted: false,
                from: from.map { String(decoding: $0, as: UTF8.self) })
        }
        let gone = state.deletedOwnSongs.map { OwnSongDTO(id: $0.key, body: "{}", updatedAt: $0.value, deleted: true) }
        return kept + gone.sorted { $0.id < $1.id }
    }

    // MARK: Deleting a song

    /// Whether this person may delete the song (`SavedState.mayRemove`). A parked group's songs never.
    func canRemove(_ id: String) -> Bool { songStore.canRemove(id) }

    /// Every song `canRemove` allows, found in one pass: a screen that asks about each of many rows (Library draws sixteen a letter, in a
    /// library of thousands) asks this once instead of scanning every song for each row (PLS-1166).
    var removableSongIDs: Set<String> { library.removable }

    /// Whether a date's lineup or the Just me setlist plays the song, so deleting it archives it instead.
    func isUsed(_ id: String) -> Bool { lineupStore.isUsed(id) }

    /// Deletes a song, or archives it when a setlist uses it: archived, it leaves every list but still plays there.
    /// An own song frees its slot under the 30 free songs, and with Plus the deletion syncs to the other devices.
    /// A group song goes to the server through the outbox. Answers whether the song was archived rather than deleted.
    @discardableResult
    func removeSong(_ id: String) -> Bool? {
        if let used = inEndedGroup(ofSong: id, { $0.removeSong(id) }) { return used }
        guard canRemove(id), let i = state.customSongs.firstIndex(where: { $0.id == id }) else { return nil }
        let own = state.customSongs[i].own == true
        let used = isUsed(id)
        // An edit or a first save of this song is on its way: it stays, and the removal is queued behind it.
        let onItsWay = outbox.sending == .song(id)
        // A new song's first save that was started may have reached the server without the answer reaching the phone: it goes on, and the delete follows it.
        let started = !SavedState.isServerID(id) && (onItsWay || state.sync?.firstSaveStarted(id) == true)
        mutate { state in
            if used || !own {
                // A group song stays on this device, hidden, until the server has answered: a 409 turns the delete into an archive.
                state.customSongs[i].archived = true
                if own { state.customSongs[i].changedAt = Self.now() }
            } else {
                deletedMarkup[id] = state.forgetSong(id)
                if own { state.deletedOwnSongs = state.deletedOwnSongs.merging([id: Self.now()]) { _, new in new } }
            }
        }
        if !own {
            mutate { state in
                // What the person set, typed and drew on it still goes: an archived song keeps it, and a refused removal shows the song again.
                state.sync?.move(.discard { $0 == .song(id) && !(started && !onItsWay) })
            }
            if SavedState.isServerID(id) || started {
                if started, !outbox.contains(.song(id)) { enqueue(.song(id)) }
                enqueue(used ? .song(id) : .removeSong(id))
            } else if !used {
                finishRemovingSong(id)
            }
        }
        return used
    }

    /// The server has the group song's removal: it leaves this device for good.
    func finishRemovingSong(_ id: String) {
        mutate { state in
            state.customSongs.removeAll { $0.id == id }
            state.sync?.songHeard(id, version: nil)
            state.sync?.firstSave(.dropped, for: id)
            // Changes that waited behind the removal would go to a song the server no longer has.
            state.sync?.move(.discard { $0 == .prefs(id) || $0 == .ink(id) || $0 == .lineNote(id) })
        }
    }

    /// An own song's change time, to the second, as its sync sends it.
    static func now() -> Date { Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)) }

    /// Takes the server's songs that are newer than ours, or that this device has never seen. Plus has no limit, so none is refused.
    /// `sent` is what the server just took. A song counted from words the server held and still waiting, one edited while it was on its way
    /// or one whose request did not get through, keeps its words here: they go next, and the server joins them with its own. A deletion
    /// newer than them takes the song all the same.
    func mergeOwnSongs(_ remote: [OwnSongDTO], answering sent: [OwnSongDTO] = []) {
        let named = songsNamedByKey()
        defer { followKeyNames(from: named) }
        mutate(isServersCopy: true) { state in
            state.settleOwnSongs(sent)
            for item in remote where item.deleted || (state.unsent.ownSongs[item.id] ?? nil) == nil {
                let local = state.customSongs.firstIndex { $0.id == item.id && $0.own == true }
                let deletedHere = state.deletedOwnSongs[item.id]
                let localTime = local.flatMap { state.customSongs[$0].changedAt } ?? deletedHere ?? Date(timeIntervalSince1970: local == nil ? 0 : 1)
                guard item.updatedAt > localTime else { continue }
                if item.deleted {
                    state.unsent.handle(.songDropped(item.id))
                    if local != nil { deletedMarkup[item.id] = state.forgetSong(item.id) }
                    continue
                }
                state.deletedOwnSongs[item.id] = nil
                var song: Song
                do { song = try JSONDecoder().decode(Song.self, from: Data(item.body.utf8)) } catch {
                    PLLog.sync.error("Own song \(item.id, privacy: .public) from the server not decoded: \(PLLog.describe(error), privacy: .public)")
                    continue
                }
                state.unsent.handle(.songDropped(item.id))
                song.own = true
                song.changedAt = item.updatedAt
                if let local {
                    state.correctKeyName(from: state.customSongs[local], to: song)
                    state.customSongs[local] = song
                } else if !state.holdsSong(song.id) {
                    // While a group's unsent song has this id the own song waits for a later round: beside it, that song would not be sent.
                    state.customSongs.append(song)
                }
            }
        }
    }

    // MARK: The setlist

    var setlist: PersonalSetlist { contentState.setlist ?? PersonalSetlist() }

    var setlistSongs: [Song] { setlist.songIDs.compactMap(song) }

    func saveSetlist(_ setlist: PersonalSetlist) {
        var list = setlist
        let name = list.name.trimmingCharacters(in: .whitespaces)
        list.name = name.isEmpty ? "My setlist" : name
        mutate { $0.setlist = list }
    }

    /// What stage mode plays: a Just me player's setlist, or the church's lineup for this Sunday.
    func stageSongs(on dateID: String?) -> [Song] { isJustMe ? setlistSongs : lineupSongs(for: dateID ?? nextDate.id) }
    /// Where each stage song stands in its set; empty when the date has one set.
    func stageSets(on dateID: String?) -> [StagePlace] { isJustMe ? [] : stagePlaces(for: dateID ?? nextDate.id) }

    /// "5 songs · about 20 minutes", at four minutes a song.
    static func setlistSummary(count: Int) -> String {
        String(localized: "\(count) songs · about \(count * 4) minutes")
    }
}

extension SavedState {
    /// Version 0.7.0 and earlier saved a song shared to Mine while the Welcome pages showed (nobody signed in, or no group open) as nobody's:
    /// the next group to open took it, or lost it at the relaunch. No Welcome page adds a song, so one held in that state is the person's own.
    /// It keeps the time of its save, or the server's older delete of the same song would win.
    mutating func claimLooseSongs() {
        guard openGroupID == nil, person != nil || memberName == nil, looseRows.sync == nil else { return }
        for var song in looseRows.songs {
            song.own = true
            song.changedAt = song.addedAt.map { Date(timeIntervalSince1970: $0.timeIntervalSince1970.rounded(.down)) }
            ownSongs.append(song)
            unsent.handle(.songUnheard(song.id))
        }
        looseRows.songs = []
    }
}

extension SavedState {
    /// The server holds none of the own songs as they read here: a file from an older version says nothing of what it holds, and another
    /// person's sign-in has another account.
    mutating func markOwnSongsUnheard() {
        for song in ownSongs { unsent.handle(.songUnheard(song.id)) }
    }

    /// Records each own song that is new or reads differently than in `before`, and forgets the record of one that is gone.
    mutating func recordOwnSongChanges(from before: [Song]) {
        guard ownSongs != before else { return }
        let old = Dictionary(before.map { ($0.id, $0) }) { first, _ in first }
        let now = Dictionary(ownSongs.map { ($0.id, $0) }) { first, _ in first }
        for (id, was) in old {
            guard let song = now[id] else {
                unsent.handle(.songDropped(id))
                continue
            }
            if song != was { unsent.handle(.songChanged(was: was)) }
        }
        for id in now.keys where old[id] == nil { unsent.handle(.songUnheard(id)) }
    }

    /// The server took these. A song that still reads as it was sent waits no more; one edited since is counted from what was sent.
    fileprivate mutating func settleOwnSongs(_ sent: [OwnSongDTO]) {
        for item in sent {
            guard unsent.ownSongs.keys.contains(item.id), let was = try? JSONDecoder().decode(Song.self, from: Data(item.body.utf8)) else { continue }
            let song = ownSongs.first { $0.id == item.id }
            unsent.handle(song == nil || song == was ? .songDropped(item.id) : .songCounted(from: was))
        }
    }
}
