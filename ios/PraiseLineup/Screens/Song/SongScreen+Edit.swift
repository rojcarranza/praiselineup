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
        helpKeptFrom = scrollY
    }

    /// While Edit chart keeps its help text in view, the chart stays where it opened, or just far enough down to show the help text 8 points
    /// clear of the bar, the bottom of `chartArea`. The help text and the bar take their places a frame apart as Edit chart opens, so this
    /// runs on each and may move the chart back as well as on.
    func keepHelpInView() {
        guard let opened = helpKeptFrom, edit != nil, chartArea.height > 0 else { return }
        let offset = max(opened, helpBottom + 8 - chartArea.height)
        if abs(offset - scrollY) > 0.5 { scroll.scrollTo(y: offset) }
    }

    /// Changes the draft; a change after a save takes the save's note off the bar.
    func withEdit(_ body: (inout ChartEditSession) -> Void) {
        guard var e = edit else { return }
        helpKeptFrom = nil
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
                // The recording's tempo, when the service has one: a lookup that fails gives nil and the chart is timed at its own tempo.
                let tempo = await RecordingTempo.tempo(for: recording)
                guard case .fit = chordTiming.handle(.answered(start: start)), edit != nil else { return }
                var result = ChartEditSession.TimingResult.refused
                withEdit { result = $0.timeChords(from: lyrics, recordingTempo: tempo) }
                switch result {
                case .timed(let chords, let of, let repeats, let ordered): chordTiming.handle(.timed(start: start, chords: chords, of: of, repeats: repeats, ordered: ordered))
                case .noMatch: chordTiming.handle(.failed(start: start, .noMatch))
                case .alreadyTimed: chordTiming.handle(.failed(start: start, .alreadyTimed))
                case .farTempo(let chart, let recording): chordTiming.handle(.failed(start: start, .farTempo(chart: chart, recording: recording)))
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

    /// The bar under the chart while editing: Undo, Redo and Revert, what stands unsaved, and Save on an `EditRowFit`, which keeps each of
    /// their words whole; editing for everyone, Versions, Edit as text and Time chords above them. At the accessibility text sizes those
    /// three sit under the help text (`teamTools`) and what stands unsaved has a line of its own above the row.
    func editBar(_ song: Song, _ edit: ChartEditSession) -> some View {
        let large = typeSize.isAccessibilitySize
        return VStack(spacing: 8) {
            if edit.scope == .all, !large {
                let timing = offersTiming(song, edit)
                teamButtonRow(song, timing: timing)
                if timing { timingNote }
            }
            VStack(alignment: .trailing, spacing: 2) {
                // At these sizes the tools and Save fill an iPhone's row, and beside them the status got smaller than at the default text
                // size, or Save was cut ("Sa…").
                if large { editStatusView(edit).padding(.horizontal, 12) }
                EditRowFit(spacing: large ? 6 : 2, status: !large) {
                    EditTool(icon: "undo-2", label: "Undo", enabled: edit.canUndo) { withEdit { $0.undo() } }
                    EditTool(icon: "redo-2", label: "Redo", enabled: edit.canRedo) { withEdit { $0.redo() } }
                    EditTool(icon: "rotate-ccw", label: "Revert", enabled: edit.hasChanges) { withEdit { $0.revert() } }
                    if !large { editStatusView(edit) }
                    PLButton(title: "Save") { save(song) }.disabled(!edit.hasChanges).wholeInEditRow(large).padding(.leading, 6)
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 5)
            .plGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    /// What stands unsaved, or Cancel move in its place while a chord moves: on one line, smaller by as much as the row always let it get,
    /// and on two only when that does not hold it. A text that may take two lines takes the second before it gets any smaller, and at the
    /// default size the status was already a little smaller to stay on one.
    func editStatusView(_ edit: ChartEditSession) -> some View {
        let smallest: CGFloat = 0.7
        return ViewThatFits(in: .horizontal) {
            NarrowestWidth(scale: smallest) { editStatusText(edit, lines: 1, smallest: smallest) }
            editStatusText(edit, lines: 2, smallest: smallest)
        }
    }

    @ViewBuilder private func editStatusText(_ edit: ChartEditSession, lines: Int, smallest: CGFloat) -> some View {
        if edit.moving != nil {
            PLButton(title: "Cancel move", variant: .plain) { withEdit { $0.send(.cancelMove) } }
                .lineLimit(lines).minimumScaleFactor(smallest).multilineTextAlignment(.center)
        } else {
            Text(editStatus(edit)).plText(.footnote, color: PLColor.textSecondary)
                .lineLimit(lines).minimumScaleFactor(smallest).multilineTextAlignment(.trailing).accessibilityIdentifier("edit-status")
        }
    }
}

extension SongScreen {
    /// Versions and Edit as text on a row of the bar. When Time chords is offered, it joins them on one row of small buttons (without their
    /// icons when those do not fit), and falls to a row of its own under them when the three do not fit.
    @ViewBuilder func teamButtonRow(_ song: Song, timing: Bool) -> some View {
        if timing {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { teamButtons(song, .sm, timing: true); Spacer(minLength: 0) }
                HStack(spacing: 8) { teamButtons(song, .sm, icons: false, timing: true); Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) { versionsAndTextButtons(); Spacer(minLength: 0) }
                    timingButton(song)
                }
            }
        } else {
            HStack(spacing: 8) { versionsAndTextButtons(); Spacer() }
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
            .task(id: "\(song.id) \(song.bpm)") { await checkTempo(song) }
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
        } else if case .far(let chart, let recording)? = farTempo {
            // Standing, unlike a result: it stays while the chart's tempo is wrong, as it is why the chord light is off.
            Text(verbatim: ChordTimingRun.farTempoMessage(chart: chart, recording: recording)).plText(.footnote, color: PLColor.textSecondary)
                .accessibilityIdentifier("far-tempo-message")
                .padding(.horizontal, 12).padding(.vertical, 6).plGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Asks for the recording's tempo and keeps whether the chart's tempo is too far from it, so a person who may change the chart reads both.
    func checkTempo(_ song: Song) async {
        farTempo = nil
        guard let found = timingRecording(song) else { return }
        let recording = LRCLib.Recording(title: found.title, artist: found.artist, duration: await recordingLength(found, of: song))
        let pace = RecordingPace.choose(chart: song.bpm, recording: await RecordingTempo.tempo(for: recording))
        guard !Task.isCancelled else { return }
        if case .far = pace { farTempo = pace } else { farTempo = nil }
    }
}

/// One of the edit bar's tools: an icon over a small label, dimmed while there is nothing for it to do.
private struct EditTool: View {
    let icon: String
    let label: String
    var enabled = true
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                PLIcon(name: icon, size: 18, color: PLColor.textPrimary)
                plLocalized(label).font(PLFont.sans(600, 10, relativeTo: .caption)).foregroundStyle(PLColor.textPrimary).lineLimit(1)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? EditRowFit.smallest : 0.6)
            }
            .frame(minWidth: 50, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(plLocalizedString(label))
    }
}

private extension View {
    /// Save in the bar's row: below the accessibility sizes at its own size, as the row always had it; at them `EditRowFit` may give it less
    /// room, and its title then gets smaller on its one line instead of being cut.
    @ViewBuilder func wholeInEditRow(_ large: Bool) -> some View {
        if large { lineLimit(1).minimumScaleFactor(EditRowFit.smallest) } else { fixedSize() }
    }
}

/// Edit chart's bottom row (issue #845): Undo, Redo and Revert at its start, Save at its end and, below the accessibility text sizes, what
/// stands unsaved (or Cancel move in its place) beside Save. An HStack cut these words: at the accessibility sizes the tools and Save are
/// wider than an iPhone ("Rev…"); below them its Spacer took half the status's room ("1 change for every…" at XXXL), and Cancel move held
/// at its own width pushed the row past the screen and widened the page. Here the tools and Save keep their own widths while those fit;
/// otherwise their titles get smaller by one factor, each whole on its one line, while each part keeps what it has with no title. The
/// status takes the rest and decides itself whether it needs a second line.
struct EditRowFit: Layout {
    /// How small a title of the row may get.
    static let smallest: CGFloat = 0.3
    /// The HStack's 2 points below the accessibility sizes. At them a tool's label can fill its width, and 6 keep "Undo" and "Redo" apart.
    var spacing: CGFloat
    /// Whether the part before Save is the status.
    var status: Bool
    /// The least room between Revert and what follows it: the HStack had its spacing on each side of a Spacer of 4 there.
    var gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> [CGRect] {
        guard let save = subviews.indices.last else { return [] }
        let statusPart = status && save > 0 ? save - 1 : nil
        let fixed = subviews.indices.filter { $0 != statusPart }, tools = fixed.dropLast()
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        // Offered no width, a tool measures its touch target's width and Save its padding: what each keeps however small its title gets.
        let kept = subviews.indices.map { min(subviews[$0].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width, ideal[$0]) }
        let gaps = spacing * CGFloat(max(tools.count - 1, 0)) + gap + (statusPart == nil ? 0 : spacing)
        let total = width ?? ideal.reduce(0, +) + gaps
        let room = max(total - gaps, 0)
        // A part's title takes no more than the rest of its width, so a part given what it keeps and `factor` of that rest holds its title
        // at `factor` of its size or more.
        let keeps = fixed.map { kept[$0] }.reduce(0, +), titles = fixed.map { ideal[$0] - kept[$0] }.reduce(0, +)
        let factor = titles > 0 ? min(1, max(0, (room - keeps) / titles)) : 1
        var widths = ideal
        for i in fixed { widths[i] = kept[i] + (ideal[i] - kept[i]) * factor }
        var sizes = subviews.indices.map { i in i == statusPart ? .zero : subviews[i].sizeThatFits(ProposedViewSize(width: widths[i], height: nil)) }
        if let part = statusPart {
            let rest = max(room - fixed.map { widths[$0] }.reduce(0, +), 0)
            sizes[part] = subviews[part].sizeThatFits(ProposedViewSize(width: rest, height: nil))
            widths[part] = min(sizes[part].width, rest)
        }
        let height = sizes.map(\.height).max() ?? 0
        var frames = subviews.indices.map { CGRect(x: 0, y: (height - sizes[$0].height) / 2, width: widths[$0], height: sizes[$0].height) }
        var x: CGFloat = 0
        for i in tools {
            frames[i].origin.x = x
            x += widths[i] + spacing
        }
        let afterTools = x - spacing + gap
        frames[save].origin.x = max(total - widths[save], afterTools)
        if let part = statusPart { frames[part].origin.x = max(frames[save].minX - spacing - widths[part], afterTools) }
        return frames
    }
}

/// Its one part, with `scale` of that part's own width as its ideal width: what a one-line title takes at its smallest, so a `ViewThatFits`
/// keeps it while that fits.
private struct NarrowestWidth: Layout {
    var scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let part = subviews.first else { return .zero }
        let size = part.sizeThatFits(proposal)
        return proposal.width == nil ? CGSize(width: size.width * scale, height: size.height) : size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
