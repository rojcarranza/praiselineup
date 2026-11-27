import SwiftUI

extension SongScreen {
    // MARK: Edit chart (PLS-112)
    /// A leader changes everyone's chart, and anyone their own song's; the starter songs stay as charted, marks aside.
    func canEditTeam(_ song: Song) -> Bool { song.own == true ? !song.starter && !store.isParkedSong(song.id) : store.mayChangeGroupSong(song) }

    func startEditing(_ song: Song, scope: ChartEditSession.Scope? = nil) {
        guard let master = store.song(song.id) else { return }
        drawing = false
        if clicking || metronome.isSuspended(for: clickOwner) { metronome.stop(); barShown = false }
        savedNote = nil
        chordTiming.handle(.dismiss)
        // Edit chart opens on the side this person used last on this device; a person who cannot change the team's chart is on their own.
        edit = ChartEditSession(song: master, marks: store.marks(master.id), added: store.addedChords(master.id),
                                scope: scope ?? settings.lastEditScope, mayChangeTeam: canEditTeam(master),
                                base: store.state.sync?.songVersions[master.id])
    }

    /// Changes the draft; a change after a save takes the save's note off the bar.
    func withEdit(_ body: (inout ChartEditSession) -> Void) {
        guard var e = edit else { return }
        body(&e)
        if e.hasChanges { savedNote = nil }
        edit = e
    }

    /// The recording Time from the recording reads the lyrics of: the one this device picked in Listen (the sing-along version does not count).
    func timingRecording(_ song: Song) -> LRCLib.Recording? {
        let picks = RememberedRecordings()
        if let track = picks.track(for: song.id, mode: .recording) { return LRCLib.Recording(title: track.title, artist: track.artist, duration: track.duration) }
        if let track = picks.appleTrack(for: song.id, mode: .recording) { return LRCLib.Recording(title: track.title, artist: track.artist, duration: track.duration) }
        return nil
    }

    /// Whether Edit chart offers Time from the recording: the switch is on for the open group, the person may change the team's chart, and
    /// this device picked a recording for the song.
    func offersTiming(_ song: Song, _ edit: ChartEditSession) -> Bool {
        edit.allows(.timeChords) && appStatus.isEnabled(ChordTimingRun.switchKey, in: store.state.account?.church?.id) && timingRecording(song) != nil
    }

    /// The recording's length: the pick's, or for a Spotify pick saved before picks kept it, read from Spotify once and kept with the pick.
    /// nil when Spotify is not connected or does not answer: the lookup then goes on without a length.
    func recordingLength(_ recording: LRCLib.Recording, of song: Song) async -> TimeInterval? {
        if let length = recording.duration { return length }
        let picks = RememberedRecordings()
        guard let track = picks.track(for: song.id, mode: .recording), spotify.isConnected,
              let token = try? await spotify.validAccessToken(), let length = try? await spotify.length(of: track, token: token) else { return nil }
        picks.keepLength(length, ofTrack: track.uri, for: song.id)
        return length
    }

    /// Asks LRCLIB for the recording's timed lyrics and sets the draft's beats from them. The fit is made on the draft as it stands when the
    /// answer arrives, and only if this chart is still being edited.
    func timeFromRecording(_ song: Song) {
        guard let found = timingRecording(song), case .fetch(let start) = chordTiming.handle(.start) else { return }
        Task {
            do {
                let recording = LRCLib.Recording(title: found.title, artist: found.artist, duration: await recordingLength(found, of: song))
                let lyrics = try await LRCLib.lyrics(for: recording)
                // The run says whether this answer is still wanted before the draft is touched: the chart may have been left and opened again.
                guard case .fit = chordTiming.handle(.answered(start: start)), edit != nil else { return }
                var result = ChartEditSession.TimingResult.refused
                withEdit { result = $0.timeChords(from: lyrics) }
                switch result {
                case .timed(let chords, let of, let repeats, let ordered): chordTiming.handle(.timed(start: start, chords: chords, of: of, repeats: repeats, ordered: ordered))
                case .noMatch: chordTiming.handle(.failed(start: start, .noMatch))
                case .alreadyTimed: chordTiming.handle(.failed(start: start, .alreadyTimed))
                case .refused: chordTiming.handle(.dismiss)
                }
            } catch LRCLib.Failure.noTimedLyrics {
                chordTiming.handle(.failed(start: start, .noTimedLyrics))
            } catch {
                chordTiming.handle(.failed(start: start, .unreachable))
            }
        }
    }

    func leave(_ how: EditLeave) {
        guard let edit else { return }
        if edit.hasChanges { leaving = how } else { leaving = how; finishLeaving() }
    }

    func finishLeaving() {
        let how = leaving
        edit = nil; leaving = nil
        chordTiming.handle(.dismiss)
        if how == .text { textEditorShown = true }
    }

    /// Just for me keeps the marks with this person's song settings; For everyone saves the team's song as the text editor does, as a new
    /// version, and the drawings on an edited line follow their words.
    func save(_ song: Song) {
        guard var e = edit else { return }
        switch store.saveChart(&e) {
        case .saved(let number): // A song on the server gets its version number there, which this device's count does not match.
            savedNote = ChurchState.isServerID(e.song.id) ? String(localized: "Saved") : String(localized: "Saved as version \(number)")
        case .savedMarks: savedNote = String(localized: "Saved your marks")
        case .asked: // The team's chart changed while this was open: the question of whose to keep is up, so the editor closes on it.
            edit = nil; leaving = nil; return
        case .nothing: break
        }
        edit = e
    }

    func editHint(_ edit: ChartEditSession) -> String {
        if edit.moving != nil { return String(localized: "Tap the word to move the chord to.") }
        switch edit.scope {
        case .me: return String(localized: "Tap a word to add a chord, or a chord to hide it, strike it or play another one. Only your chart changes.")
        case .all: return String(localized: "Tap a chord to change, move or remove it. Tap a word to add a chord or fix it. Everyone sees it.")
        }
    }

    func editStatus(_ edit: ChartEditSession) -> String {
        if edit.hasChanges {
            return edit.songChanged ? String(localized: "\(edit.changeCount) changes for everyone") : String(localized: "\(edit.changeCount) changes")
        }
        return savedNote ?? String(localized: "No changes")
    }

    /// Tapped a chord: while one is on the move it goes here; otherwise the chord's menu opens.
    func chordTapped(_ target: ChartChordTarget) {
        guard let e = edit else { return }
        guard edit != nil else { return }
        withEdit { $0.send(.tapChord(target)) }
    }

    /// Tapped a word: a chord on the move goes here; otherwise the chord picker opens at once, with Edit the word inside it.
    func wordTapped(_ word: ChartWordTarget) {
        guard edit != nil else { return }
        withEdit { $0.send(.tapWord(word)) }
    }

    /// A chord picked as the chart spells it, written back in the song's own key.
    func picked(_ shown: String, for pick: ChartChordPick, spell: ChordDisplay) {
        let written = ChordPro.transposed(chord: shown, by: spell.transposition.inverse)
        withEdit { e in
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
    func wordUnder(_ target: ChartChordTarget, _ song: Song) -> String {
        let words = ChordMarks.segment(at: target.anchor, in: edit?.sections ?? song.chart.sections).map(ChordMarks.word(of:)) ?? ""
        return words.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? words
    }

    /// One sheet closes before the next opens, so the second is not drawn into the first.
    /// The session holds the place it is going to, and shows it only if nothing else happened meanwhile, so Done or another tap in that
    /// moment cannot open a picker over the reading chart.
    func switchSheet(to focus: ChartEditSession.Focus) {
        sheet = nil
        withEdit { $0.send(.switchTo(focus)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { withEdit { $0.send(.arrive) } }
    }

    /// The edit sheet the session's focus calls for, if any.
    var editSheet: SongSheet? {
        switch edit?.focus {
        case .menu(let target): .chordMenu(target)
        case .picking(let pick): .pickChord(pick)
        case .word(let word): .editWord(word)
        case .versions: .versions
        default: nil
        }
    }

    var openSheet: SongSheet? { editSheet ?? sheet }

    var shownSheet: Binding<SongSheet?> {
        Binding(get: { openSheet }, set: { new in
            if new == nil, editSheet != nil { withEdit { $0.send(.close) } }
            sheet = new
        })
    }

    /// The bar under the chart while editing: Undo, Redo and Revert, what stands unsaved, and Save; editing for everyone, Versions, Edit as text
    /// and Time chords above them, except at the accessibility text sizes, where those three sit under the help text (`teamTools`).
    func editBar(_ song: Song, _ edit: ChartEditSession) -> some View {
        VStack(spacing: 8) {
            if edit.scope == .all, !typeSize.isAccessibilitySize {
                let timing = offersTiming(song, edit)
                teamButtonRow(song, timing: timing)
                if timing { timingNote }
            }
            HStack(spacing: 2) {
                EditTool(icon: "undo-2", label: "Undo", enabled: edit.canUndo) { withEdit { $0.undo() } }
                EditTool(icon: "redo-2", label: "Redo", enabled: edit.canRedo) { withEdit { $0.redo() } }
                EditTool(icon: "rotate-ccw", label: "Revert", enabled: edit.hasChanges) { withEdit { $0.revert() } }
                Spacer(minLength: 4)
                if edit.moving != nil {
                    PLButton(title: "Cancel move", variant: .plain) { withEdit { $0.send(.cancelMove) } }.fixedSize()
                } else {
                    Text(editStatus(edit)).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier("edit-status")
                }
                PLButton(title: "Save") { save(song) }.disabled(!edit.hasChanges).fixedSize().padding(.leading, 6)
            }
            .padding(.horizontal, 6).padding(.vertical, 5)
            .plGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

extension SongScreen {
    /// Versions, Edit as text and, when it is offered, Time chords on one row of the bar, as large as fits: with their icons, then small, then
    /// without icons; Time chords then falls to a row of its own. Where even that is too wide (a narrow phone at a large text size), each title
    /// keeps one line and the row shares its width, smaller, as the dock's labels do: squeezed into a row, a title breaks mid-word.
    @ViewBuilder func teamButtonRow(_ song: Song, timing: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            if !timing { HStack(spacing: 8) { teamButtons(song, timing: false); Spacer(minLength: 0) } }
            HStack(spacing: 8) { teamButtons(song, .sm, timing: timing); Spacer(minLength: 0) }
            HStack(spacing: 8) { teamButtons(song, .sm, icons: false, timing: timing); Spacer(minLength: 0) }
            if timing {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) { versionsAndTextButtons(); Spacer(minLength: 0) }
                    timingButton(song)
                }
            }
            PLFitRow(spacing: 8, whenTooWide: .shrink) { teamButtons(song, .sm, icons: false, timing: timing) }
                .lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    /// For everyone's buttons at the accessibility text sizes, under the help text, where they scroll with the chart. The bar floats over the
    /// chart, and at these sizes any row of it covers the help text and squeezes a title mid-word ("Versi / ons"), so they sit here instead.
    /// Each keeps its title on one line, smaller only where a button is wider than the page.
    @ViewBuilder func teamTools(_ song: Song, _ edit: ChartEditSession) -> some View {
        let timing = offersTiming(song, edit)
        PLFlowLayout(spacing: 8, lineSpacing: 8) { teamButtons(song, .sm, timing: timing) }
            .lineLimit(1).minimumScaleFactor(0.5)
        if timing { timingNote }
    }

    @ViewBuilder func teamButtons(_ song: Song, _ size: PLButtonSize = .md, icons: Bool = true, timing: Bool) -> some View {
        versionsAndTextButtons(size, icons: icons)
        if timing { timingButton(song, size, icon: icons) }
    }

    @ViewBuilder func versionsAndTextButtons(_ size: PLButtonSize = .md, icons: Bool = true) -> some View {
        PLButton(title: "Versions", variant: .secondary, size: size, icon: icons ? "history" : nil) { withEdit { $0.send(.openVersions) } }
        PLButton(title: "Edit as text", variant: .secondary, size: size, icon: icons ? "type" : nil) { leave(.text) }
    }

    /// Time chords from the recording, beside Versions and Edit as text.
    func timingButton(_ song: Song, _ size: PLButtonSize = .md, icon: Bool = true) -> some View {
        PLButton(title: "Time chords", variant: .secondary, size: size, icon: icon ? "audio-lines" : nil) { timeFromRecording(song) }
            .disabled(chordTiming.isFetching).accessibilityIdentifier("time-from-recording")
    }

    /// What Time chords is doing or did, under the buttons. A result clears itself after a while, as the bar floats over the chart; a newer
    /// result starts the wait again, and leaving Edit chart ends it.
    @ViewBuilder var timingNote: some View {
        if chordTiming.isFetching {
            Text("Looking up the timed lyrics").plText(.footnote, color: PLColor.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 6).plGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let message = chordTiming.message {
            // A pill of its own: the bar floats over the chart, so bare words would print over the chords under them.
            Text(verbatim: message).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("time-from-recording-message")
                .padding(.horizontal, 12).padding(.vertical, 6).plGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
                .task(id: chordTiming.state) {
                    try? await Task.sleep(for: .seconds(8))
                    guard !Task.isCancelled else { return }
                    chordTiming.handle(.dismiss)
                }
        }
    }
}

/// One of the edit bar's tools: an icon over a small label, dimmed while there is nothing for it to do.
private struct EditTool: View {
    let icon: String
    let label: String
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                PLIcon(name: icon, size: 18, color: PLColor.textPrimary)
                plLocalized(label).font(PLFont.sans(600, 10, relativeTo: .caption)).foregroundStyle(PLColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(minWidth: 50, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(plLocalizedString(label))
    }
}
