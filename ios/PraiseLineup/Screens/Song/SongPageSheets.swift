import ChordKit
import Domain
import PracticeAudio
import SwiftUI

/// The song page's sheets: the dock's (Key, Capo, Display, Sound), Listen, the section order, the tempo ladder, a chord's diagram, a line's
/// note and Edit chart's (a chord's menu, the chord picker, the word editor and the saved versions). Which one is up is the page's `sheet`,
/// or the place Edit chart's session is at.
struct SongPageSheets: ViewModifier {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    @Binding var sheet: SongSheet?

    @Environment(SyncEngine.self) private var sync
    @Environment(Drafts.self) private var drafts: Drafts?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var model: SongPageModel { click.model }
    private var context: SongContext { click.context }
    private var store: Store { click.store }
    private var edit: ChartEditSession? { model.edit }
    private var isBand: Bool { store.words(ofSong: song.id).isBand }

    /// At the accessibility text sizes the chord sheet's drawing, key of fingers and instrument switch stack taller than an automatic sheet, so it opens full height and nothing is cut off.
    private var chordSheetNeedsRoom: Bool { if case .chord = openSheet, typeSize.isAccessibilitySize { true } else { false } }
    /// A chord sheet opens a little higher than an automatic sheet, for every instrument, so a guitar or ukulele drawing with its string names and key of fingers shows "Swipe for other fingerings" whole and switching instruments keeps the sheet still.
    private var chordSheetIsTall: Bool { if case .chord = openSheet { true } else { false } }

    private var detent: PLSheetDetent {
        switch openSheet {
        case .key, .sound: .medium
        case .listen, .versions, .display, .order: .large
        default: openSheet?.takesTyping == true || chordSheetNeedsRoom ? .large : chordSheetIsTall ? .tall : .auto
        }
    }

    func body(content: Content) -> some View {
        content
            // A sheet that takes typing is full height, so it stands still when the keyboard comes up under its field.
            .plSheet(
                item: shownSheet, detent: detent, takesTyping: openSheet?.takesTyping == true,
                smokeItems: [.key, .capo, .display, .listen(.recording, changing: false), .sound, .chord("G"), .order, .ladder, .versions]
            ) { item in sheetView(item) }
    }

    /// The typed note at a place: the person's own, and what the leader shared there. A leader opening the song from This Sunday can share it.
    private func lineNoteSheet(_ song: Song, section: Int, line: Int, close: @escaping () -> Void) -> some View {
        let sections = song.chart.sections
        let place =
            line == LineNote.heading
            ? (sections.indices.contains(section) ? sections[section].label : nil) ?? String(localized: "this section") : String(localized: "this line")
        let notes = store.lineNotes(song.id, section: section, line: line)
        let shareID = context.fromNextDate && store.isLeader ? store.nextDateLineupSongID(song.id) : nil
        let here = LineNotes.resolved(store.sharedLineNotes(song.id), lineCounts: sections.map(\.lines.count)).filter { $0.sits(at: section, line) }
        return LineNoteSheet(
            place: place, existing: notes.map(\.text).joined(separator: "\n"), shared: here, marks: notes.map(\.shared),
            isBand: store.words(ofSong: song.id).isBand,
            shareTitle: shareID == nil ? nil : (store.words.isBand ? String(localized: "Share with the band") : String(localized: "Share with the team")),
            onSave: { text, share in
                store.setLineNote(text, for: song.id, section: section, line: line)
                if let shareID, share != (store.lineNote(song.id, section: section, line: line)?.shared == true) {
                    store.setLineNoteShared(share, for: song.id, section: section, line: line, lineupSongID: shareID)
                }
                close()
            },
            onDelete: {
                store.removeLineNote(for: song.id, section: section, line: line)
                close()
            }, onClose: close)
    }

    /// A sheet with something to type or pick shows the app's draft. The page stays under it once its song is gone, and it says why it cannot
    /// save. A sheet of Edit chart hands its words to the edit, which goes on without the song and asks where to save.
    private func onDraft<Sheet: View>(
        _ thing: DraftKey.Thing, inEdit: Bool = false, close: @escaping () -> Void, @ViewBuilder sheet: @escaping (_ close: @escaping () -> Void) -> Sheet
    ) -> some View {
        let key = store.draftKey(thing, onSong: song.id)
        let there = inEdit || model.isThere(song.id, on: context.lineupDate, in: store)
        return LocalForm(
            drafts: drafts, key: key, lock: there ? nil : String(localized: "This song was removed, so this can't be saved."), close: close, form: sheet
        )
        .id(thing)
    }

    @ViewBuilder private func sheetView(_ item: SongSheet) -> some View {
        let close = {
            sheet = nil
            model.withEdit { $0.send(.close) }
        }
        switch item {
        case .key:
            KeySheet(
                song: song, isBand: isBand,
                key: Binding(get: { song.chartKey(store.prefs(song.id)) }, set: { k in store.update(song.id) { $0.choose(k, on: song) } }),
                onTeamKey: store.isLeader ? context.teamKeyDate.map { date in { k in store.setLineupKey(k, for: song.id, on: date) } } : nil,
                libraryKey: store.song(song.id)?.key,
                onClose: close)
        case .capo:
            CapoSheet(
                key: song.chartKey(prefs), capo: Binding(get: { store.prefs(song.id).capo }, set: { c in store.update(song.id) { $0.capo = c } }),
                onClose: close)
        case .display:
            // A leader opening a song from This Sunday can share this view's drawing on its lineup song, once the lineup is on the server.
            DisplaySheet(
                songID: song.id, key: song.chartKey(prefs), size: Int(model.fittedSize), largest: Int(model.largestSize), lyricsOnly: context.lyricsOnly(prefs),
                shareLineupSongID: context.fromNextDate && store.isLeader ? store.nextDateLineupSongID(song.id) : nil, onClose: close)
        case .listen(let mode, let changing):
            onDraft(.onSong(song.id, sheet: "listen"), close: close) { close in
                ListenSheet(
                    song: song, chartKey: song.chartKey(prefs), singerKeys: song.singerKeys.map(\.key), initialMode: mode,
                    startsChanging: changing, onClose: close)
            }
        case .sound:
            soundSheet(
                song, prefs, drummer: click.settings.drums,
                onClose: {
                    close()
                    model.touchBar()
                })
        case .order:
            let teamOrder = store.words(ofSong: song.id).isBand ? String(localized: "The band's order") : String(localized: "The team's order")
            let timed = context.timedChart(song)
            let overRecording = SongOrder.opening(saved: song.chart, timed: timed).fromRecording
            onDraft(.onSong(song.id, sheet: "order"), close: close) { close in
                SongOrderSheet(
                    chart: song.chart, timed: timed, teamOrder: teamOrder, readOnly: songOrderReadOnly(song),
                    onSave: { store.saveSongOrder($0, for: song.id, openedOn: $1, overRecording: overRecording) }, onClose: close)
            }
        case .ladder:
            SongLadderSheet(song: song, click: click, onClose: { sheet = nil })
        case .chord(let name):
            ChordSheet(name: name, sound: CapoSound(song, prefs, context.sections(song)), onClose: close)
        case .chordMenu(let target):
            let spell = context.display(song, prefs)
            ChordMenuSheet(
                target: target, isBand: isBand, shown: spell.name(for: target.chord), teamShown: spell.name(for: target.teamChord),
                word: wordUnder(target, song),
                scope: model.edit?.scope ?? .me,
                onHide: {
                    model.withEdit { $0.setMark(.hide, on: target) }
                    close()
                },
                onStrike: {
                    model.withEdit { $0.setMark(.strike, on: target) }
                    close()
                },
                onPlayAnother: { switchSheet(to: .picking(.playAnother(target))) },
                onBack: {
                    model.withEdit { $0.setMark(nil, on: target) }
                    close()
                },
                onChange: { switchSheet(to: .picking(target.mark == .added ? .changeAdded(target) : .change(target))) },
                onMove: {
                    model.withEdit { $0.send(.startMove(target)) }
                    close()
                },
                onRemove: {
                    model.withEdit { $0.removeChord(target) }
                    close()
                },
                onRemoveAdded: {
                    model.withEdit { $0.removePersonalChord(target) }
                    close()
                },
                onClose: close)
        case .pickChord(let pick):
            let spell = context.display(song, prefs)
            let shown = pick.current.map(spell.name(for:))
            let pickScope: ChartEditSession.Scope =
                if case .add(let word) = pick, !(model.edit?.allows(.addChord, word: word) ?? false) { .me } else { model.edit?.scope ?? .me }
            onDraft(.inChart(song: song.id, place: pick.id), inEdit: true, close: close) { close in
                ChordPickerSheet(
                    pick: pick, isBand: isBand, shown: shown,
                    suggestions: ChartEditSession.suggestions(for: shown, songChords: (model.edit?.song ?? song).chart.chords.map(spell.name(for:))),
                    scope: pickScope,
                    onPick: {
                        picked($0, for: pick, spell: spell)
                        close()
                    },
                    onEditWord: pick.word.flatMap { word in
                        guard model.edit?.allows(.editWord, word: word) == true else { return nil }
                        return {
                            close()
                            switchSheet(to: .word(word))
                        }
                    },
                    onClose: close)
            }
        case .editWord(let word):
            onDraft(.inChart(song: song.id, place: item.id), inEdit: true, close: close) { close in
                WordEditSheet(
                    word: word,
                    onSave: { text in
                        model.withEdit { $0.editWord(word, to: text) }
                        close()
                    }, onClose: close)
            }
        case .note(let section, let line):
            onDraft(.note(song: song.id, section: section, line: line), close: close) { close in
                lineNoteSheet(song, section: section, line: line, close: close)
            }
        case .versions:
            VersionsSheet(
                isBand: isBand, deviceVersions: store.revisions(of: song.id), loadServer: { await sync.serverRevisions(of: song.id) },
                onRestore: { version in
                    model.withEdit { $0.restore(version.song) }
                    close()
                }, onClose: close)
        }
    }

    /// Why this person cannot change the song's order in Song order, the same people as may change everyone's chart; nil when they can.
    private func songOrderReadOnly(_ song: Song) -> String? {
        if context.canEditTeam(song) {
            if ChordTiming.isOrderable(song.chart.sections) { return nil }
            return String(localized: "Give each part of this chart its own name in Edit as text to change its order.")
        }
        if song.starter { return String(localized: "Songbook songs keep the order they are written in.") }
        if song.isCatalog { return String(localized: "Catalog songs keep the order they are written in.") }
        if store.isParkedSong(song.id) { return String(localized: "Open its group to change its order.") }
        if store.words.isBand { return String(localized: "Your band's leader can change the order.") }
        return String(localized: "Your team's leader can change the order.")
    }

    /// A chord picked as the chart spells it, written back in the song's own key.
    private func picked(_ shown: String, for pick: ChartChordPick, spell: ChordDisplay) {
        let written = ChordPro.transposed(chord: shown, by: spell.transposition.inverse)
        model.withEdit { e in
            switch pick {
            case .playAnother(let target): e.setMark(.play(written), on: target)
            case .change(let target): e.changeChord(target, to: written)
            case .add(let word):
                if e.allows(.addChord, word: word) {
                    e.addChord(written, at: word)
                } else if e.scope == .me, let team = word.chord, word.mark != .added {
                    // A word under the team's chord: on their own chart they play another chord there.
                    e.setMark(.play(written), on: ChartChordTarget(anchor: word.anchor, chord: team, mark: word.mark, offset: word.offset))
                } else {
                    e.addPersonalChord(written, at: word)
                }
            case .changeAdded(let target): e.addPersonalChord(written, at: ChartWordTarget(anchor: target.anchor, offset: target.offset, text: ""))
            }
        }
    }

    /// The first word under a chord, for its menu's title.
    private func wordUnder(_ target: ChartChordTarget, _ song: Song) -> String {
        let words = ChordMarks.segment(at: target.anchor, in: edit?.sections ?? song.chart.sections).map(ChordMarks.word(of:)) ?? ""
        return words.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? words
    }

    /// One sheet closes before the next opens, so the second is not drawn into the first.
    /// The session holds the place it is going to, and shows it only if nothing else happened meanwhile, so Done or another tap in that
    /// moment cannot open a picker over the reading chart.
    private func switchSheet(to focus: ChartEditSession.Focus) {
        sheet = nil
        model.withEdit { $0.send(.switchTo(focus)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { model.withEdit { $0.send(.arrive) } }
    }

    /// The edit sheet the session's focus calls for, if any.
    private var editSheet: SongSheet? {
        switch edit?.focus {
        case .menu(let target): .chordMenu(target)
        case .picking(let pick): .pickChord(pick)
        case .word(let word): .editWord(word)
        case .versions: .versions
        default: nil
        }
    }

    private var openSheet: SongSheet? { editSheet ?? sheet }

    private var shownSheet: Binding<SongSheet?> {
        Binding(
            get: { openSheet },
            set: { new in
                if new == nil, editSheet != nil { model.withEdit { $0.send(.close) } }
                sheet = new
            })
    }

    /// The click's Sound sheet with the Band choice under it. A change carries the click that plays on from the top of a bar.
    private func soundSheet(_ song: Song, _ prefs: SongPrefs, drummer: Bool, onClose: @escaping () -> Void) -> some View {
        let change = { (edit: (inout BandPrefs) -> Void) in
            store.update(song.id) {
                var band = $0.band
                edit(&band)
                $0.band = band
            }
            let now = store.prefs(song.id)
            click.metronome.setBand(click.bandArranger(song, now, drummer: drummer))
        }
        return MetronomeSoundSheet(onClose: onClose) {
            BandControls(
                prefs: prefs.band, hasChords: model.timeline != nil, meter: Meter(time: song.time), bpm: prefs.practiceBpm ?? song.bpm,
                drummer: drummer, onChange: change)
        }
    }
}
