import ChordKit
import SwiftUI

extension SongScreen {
    // MARK: Sheets

    /// The typed note at a place: the person's own, and what the leader shared there. A leader opening the song from This Sunday can share it.
    func lineNoteSheet(_ song: Song, section: Int, line: Int, close: @escaping () -> Void) -> some View {
        let sections = song.chart.sections
        let place =
            line == LineNote.heading
            ? (sections.indices.contains(section) ? sections[section].label : nil) ?? String(localized: "this section") : String(localized: "this line")
        let notes = store.lineNotes(song.id, section: section, line: line)
        let mine = notes.first
        let shareID = fromThisSunday && store.isLeader ? store.thisSundayLineupSongID(song.id) : nil
        let here = LineNotes.resolved(store.sharedLineNotes(song.id), lineCounts: sections.map(\.lines.count)).filter { $0.sits(at: section, line) }
        return LineNoteSheet(
            place: place, existing: notes.map(\.text).joined(separator: "\n"), shared: here, wasShared: mine?.shared == true,
            shareTitle: shareID == nil ? nil : (store.words.isBand ? String(localized: "Share with the band") : String(localized: "Share with the team")),
            onSave: { text, share in
                store.setLineNote(text, for: song.id, section: section, line: line)
                if let shareID, share != (mine?.shared == true) {
                    store.setLineNoteShared(share, for: song.id, section: section, line: line, lineupSongID: shareID)
                }
                close()
            },
            onDelete: {
                store.removeLineNote(for: song.id, section: section, line: line)
                close()
            }, onClose: close)
    }

    @ViewBuilder func sheetView(_ item: SongSheet, song: Song, prefs: SongPrefs) -> some View {
        let close = {
            sheet = nil
            withEdit { $0.send(.close) }
        }
        switch item {
        case .key:
            KeySheet(
                song: song, key: Binding(get: { song.chartKey(store.prefs(song.id)) }, set: { k in store.update(song.id) { $0.choose(k, on: song) } }),
                onTeamKey: store.isLeader ? teamKeyDate.map { date in { k in store.setLineupKey(k, for: song.id, on: date) } } : nil,
                libraryKey: store.song(song.id)?.key,
                onClose: close)
        case .capo:
            CapoSheet(
                key: song.chartKey(prefs), capo: Binding(get: { store.prefs(song.id).capo }, set: { c in store.update(song.id) { $0.capo = c } }),
                onClose: close)
        case .display:
            // A leader opening a song from This Sunday can share this view's drawing on its lineup song, once the lineup is on the server.
            DisplaySheet(
                songID: song.id, key: song.chartKey(prefs), size: Int(layout.size), largest: Int(largestSize), lyricsOnly: lyricsOnly(prefs),
                shareLineupSongID: fromThisSunday && store.isLeader ? store.thisSundayLineupSongID(song.id) : nil, onClose: close)
        case .listen:
            ListenSheet(
                song: song, chartKey: song.chartKey(prefs), singerKeys: song.singerKeys.map(\.key), initialMode: listenOpening.mode,
                startsChanging: listenOpening.changing, onClose: close)
        case .sound:
            soundSheet(
                song, prefs, drummer: settings.myPart == .drums,
                onClose: {
                    close()
                    barTouch += 1
                })
        case .order:
            let teamOrder = store.words.isBand ? String(localized: "The band's order") : String(localized: "The team's order")
            let timed = timedChart(song)
            let overRecording = SongOrder.opening(saved: song.chart, timed: timed).fromRecording
            SongOrderSheet(
                chart: song.chart, timed: timed, teamOrder: teamOrder, readOnly: songOrderReadOnly(song),
                onSave: { store.saveSongOrder($0, for: song.id, overRecording: overRecording) }, onClose: close)
        case .ladder:
            ladderSheet(song)
        case .chord(let name):
            ChordSheet(name: name, sound: CapoSound(song, prefs, sections(song)), onClose: close)
        case .chordMenu(let target):
            let spell = display(song, prefs)
            ChordMenuSheet(
                target: target, shown: spell.name(for: target.chord), teamShown: spell.name(for: target.teamChord), word: wordUnder(target, song),
                scope: edit?.scope ?? .me,
                onHide: {
                    withEdit { $0.setMark(.hide, on: target) }
                    close()
                },
                onStrike: {
                    withEdit { $0.setMark(.strike, on: target) }
                    close()
                },
                onPlayAnother: { switchSheet(to: .picking(.playAnother(target))) },
                onBack: {
                    withEdit { $0.setMark(nil, on: target) }
                    close()
                },
                onChange: { switchSheet(to: .picking(target.mark == .added ? .changeAdded(target) : .change(target))) },
                onMove: {
                    withEdit { $0.send(.startMove(target)) }
                    close()
                },
                onRemove: {
                    withEdit { $0.removeChord(target) }
                    close()
                },
                onRemoveAdded: {
                    withEdit { $0.removePersonalChord(target) }
                    close()
                },
                onClose: close)
        case .pickChord(let pick):
            let spell = display(song, prefs)
            let shown = pick.current.map(spell.name(for:))
            let pickScope: ChartEditSession.Scope =
                if case .add(let word) = pick, !(edit?.allows(.addChord, word: word) ?? false) { .me } else { edit?.scope ?? .me }
            ChordPickerSheet(
                pick: pick, shown: shown,
                suggestions: ChartEditSession.suggestions(for: shown, songChords: (edit?.song ?? song).chart.chords.map(spell.name(for:))),
                scope: pickScope,
                onPick: {
                    picked($0, for: pick, spell: spell)
                    close()
                },
                onEditWord: pick.word.flatMap { word in (edit?.allows(.editWord, word: word) ?? false) ? { switchSheet(to: .word(word)) } : nil },
                onClose: close)
        case .editWord(let word):
            WordEditSheet(
                word: word,
                onSave: { text in
                    withEdit { $0.editWord(word, to: text) }
                    close()
                }, onClose: close)
        case .note(let section, let line):
            lineNoteSheet(song, section: section, line: line, close: close)
        case .versions:
            VersionsSheet(
                deviceVersions: store.revisions(of: song.id), loadServer: { await sync.serverRevisions(of: song.id) },
                onRestore: { version in
                    withEdit { $0.restore(version.song) }
                    close()
                }, onClose: close)
        }
    }

    /// Why this person cannot change the song's order in Song order, the same people as may change everyone's chart; nil when they can.
    func songOrderReadOnly(_ song: Song) -> String? {
        if canEditTeam(song) {
            if ChordTiming.isOrderable(song.chart.sections) { return nil }
            return String(localized: "Give each part of this chart its own name in Edit as text to change its order.")
        }
        if song.starter { return String(localized: "Songbook songs keep the order they are written in.") }
        if song.isCatalog { return String(localized: "Catalog songs keep the order they are written in.") }
        if store.isParkedSong(song.id) { return String(localized: "Open its group to change its order.") }
        if store.words.isBand { return String(localized: "Your band's leader can change the order.") }
        return String(localized: "Your team's leader can change the order.")
    }
}
