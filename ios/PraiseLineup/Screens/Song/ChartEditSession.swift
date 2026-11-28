import Foundation

/// One go at editing a chart on the song page (PLS-112): what is saved, what is drafted since, and the way back. Just for me changes
/// the person's own marks; For everyone changes the team's ChordPro one line at a time, so a change made by tapping saves the same
/// text typing it would. Undo and Redo step through the draft; Revert throws away everything since the last save; Save keeps the draft.
struct ChartEditSession: Equatable {
    enum Scope: String, CaseIterable {
        case me = "Just for me"
        case all = "For everyone"
    }

    /// The song as the team has it and this person's marks on it, in the song's own key.
    struct Snapshot: Equatable {
        var song: Song
        var marks: [ChordMark]
        /// Chords this person added over words of their own chart (PLS-171).
        var added: [AddedChord] = []
    }

    /// What a tap on the chart does, and which edit sheet shows: the chord whose menu is open, the picker, the word editor, the saved versions,
    /// or a chord on its way to another word. The sheet is derived from it, never kept beside it.
    enum Focus: Equatable {
        case none
        case menu(ChartChordTarget)
        case picking(ChartChordPick)
        case word(ChartWordTarget)
        case versions
        case moving(ChartChordTarget)
    }

    /// Everything that moves the focus.
    enum Send {
        case tapChord(ChartChordTarget)
        case tapWord(ChartWordTarget)
        case openVersions
        case startMove(ChartChordTarget)
        case cancelMove
        /// A sheet closes, then another opens: the focus is none between, and `arrive` completes it only if nothing else happened.
        case switchTo(Focus)
        case arrive
        /// The open sheet was closed.
        case close
    }

    /// What a change can be, as far as the rule for the two sides goes (PLS-374 machine 1).
    enum Edit {
        case mark, addMine, removeMine
        case changeChord, removeChord, addChord, moveChord, editWord, restore
        /// The beats of the team's chords, set from a recording's timed lyrics (`ChordTiming`).
        case timeChords
    }

    /// Whether this person may save a change to the team's song: a leader, or the one who made the song, and never a starter song.
    let mayChangeTeam: Bool
    /// The side the session is on. Change it with `setSide(_:)`, which keeps it to what this person can save.
    private(set) var scope: Scope
    private(set) var saved: Snapshot
    private(set) var draft: Snapshot
    private(set) var past: [Snapshot] = []
    private(set) var future: [Snapshot] = []
    /// What the next tap is for, and which edit sheet is open: one value, so a tap never reads two that disagree (PLS-400).
    private(set) var focus: Focus = .none
    /// The place a sheet is on its way to, for the moment between one sheet closing and the next opening. Anything else the person does ends it.
    private(set) var arriving: Focus?
    /// The server's version of the song when the session opened (PLS-492, Newer chart); nil for a song the server does not hold yet.
    private(set) var base: Int?

    init(song: Song, marks: [ChordMark], added: [AddedChord] = [], scope: Scope, mayChangeTeam: Bool = true, base: Int? = nil) {
        self.base = base
        self.mayChangeTeam = mayChangeTeam
        self.scope = mayChangeTeam ? scope : .me
        saved = Snapshot(song: song, marks: marks, added: added)
        draft = saved
    }

    var song: Song { draft.song }
    var marks: [ChordMark] { draft.marks }
    var added: [AddedChord] { draft.added }
    var sections: [ChartSectionModel] { song.chart.sections }
    var hasChanges: Bool { draft != saved }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }
    /// How many changes stand since the last save, for the status beside Save.
    var changeCount: Int { past.count }
    var songChanged: Bool { draft.song != saved.song }
    var marksChanged: Bool { draft.marks != saved.marks || draft.added != saved.added }

    // MARK: The rule

    /// The one rule for what each side may change: Just for me holds this person's marks and added chords; For everyone changes the team's
    /// song, and only for someone who can save that. A word that carries this person's own added chord cannot be edited or given a team
    /// chord, since the added chord would be dropped. `word` is the word an Edit the word, Add a chord or Move is for.
    func allows(_ edit: Edit, word: ChartWordTarget? = nil) -> Bool {
        switch edit {
        case .mark: return scope == .me
        case .addMine, .removeMine: return true
        case .changeChord, .removeChord, .restore, .timeChords: return scope == .all && mayChangeTeam
        case .addChord, .moveChord, .editWord:
            guard scope == .all, mayChangeTeam else { return false }
            guard let word else { return true }
            return !draft.added.contains {
                $0.sectionIndex == word.anchor.section && $0.lineIndex == word.anchor.line
                    && $0.offset >= word.offset && $0.offset < word.offset + max(word.text.count, 1)
            }
        }
    }

    /// Moves to a side. For everyone is refused without permission to change the team's song. A chord on its way to another word, and the
    /// chord whose menu is open, belong to the side they began on, so both end here.
    @discardableResult
    mutating func setSide(_ side: Scope) -> Bool {
        if side == .all, !mayChangeTeam { return false }
        if side != scope { endFocus() }
        scope = side
        return true
    }

    /// The chord whose menu is open.
    var selected: InkAnchor? { if case .menu(let target) = focus { target.anchor } else { nil } }
    /// A chord on its way to another word.
    var moving: ChartChordTarget? { if case .moving(let target) = focus { target } else { nil } }

    private mutating func endFocus() { focus = .none; arriving = nil }

    /// The one place a tap or a sheet changes the focus. A chord tap or a word tap while a chord is on the move puts the chord there (when
    /// the side allows it); otherwise it opens the chord's menu or the picker.
    mutating func send(_ event: Send) {
        if case .arrive = event {
            if let next = arriving, focus == .none { focus = next }
            arriving = nil
            return
        }
        arriving = nil
        switch event {
        case .tapChord(let target):
            if let chord = moving {
                guard allows(.moveChord) else { endFocus(); return }
                let word = ChartWordTarget(anchor: target.anchor, offset: target.offset, text: "")
                guard allows(.moveChord, word: word) else { return }
                moveChord(chord, to: word)
            } else {
                focus = .menu(target)
            }
        case .tapWord(let word):
            if let chord = moving {
                guard allows(.moveChord) else { endFocus(); return }
                guard allows(.moveChord, word: word) else { return }
                moveChord(chord, to: word)
            } else {
                focus = .picking(.add(word))
            }
        case .openVersions: focus = .versions
        case .startMove(let target): focus = .moving(target)
        case .cancelMove: if moving != nil { focus = .none }
        case .switchTo(let next): focus = .none; arriving = next
        case .arrive: break
        case .close: if moving == nil { focus = .none }
        }
    }

    // MARK: Steps

    private mutating func change(_ body: (inout Snapshot) -> Void) {
        let before = draft
        body(&draft)
        guard draft != before else { return }
        past.append(before)
        future = []
    }

    mutating func undo() {
        guard let last = past.popLast() else { return }
        future.append(draft)
        draft = last
        endFocus()
    }

    mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(draft)
        draft = next
        endFocus()
    }

    /// Back to the last save, as one step Undo can take back.
    mutating func revert() {
        guard hasChanges else { return }
        let back = saved
        endFocus()
        change { $0 = back }
    }

    mutating func markSaved() {
        saved = draft
        past = []; future = []
    }

    // MARK: A newer chart

    /// What Save does, as far as the server's copy goes: `saveSong` queues the team's chart, `saveMarks` keeps this person's marks only,
    /// `conflict` hands both charts to the question of whose to keep, and `nothing` means there is nothing to save.
    enum SaveEffect: Equatable { case saveSong, saveMarks, conflict, nothing }

    /// Whether the team's chart moved on while this session was open: the server's version is not the one the session opened on, and the
    /// chart the library holds is not the one this session last saved. A version that only moved because this session's own save was
    /// answered leaves the chart as it was, so it is not behind. A song the server first held while the session was open has no version to
    /// compare, so its chart alone decides. `stored` and `version` are the library's song and its server version now.
    func isBehind(stored: Song?, version: Int?) -> Bool {
        guard let version, version != base, let stored else { return false }
        return stored.chordPro != saved.song.chordPro
    }

    /// The one rule for Save: a change to the team's chart made on an old copy is never sent over a teammate's newer one unasked.
    func save(stored: Song?, version: Int?) -> SaveEffect {
        if songChanged, mayChangeTeam { return isBehind(stored: stored, version: version) ? .conflict : .saveSong }
        return marksChanged ? .saveMarks : .nothing
    }

    /// The song's first save was answered while the session was open, and the server's id replaced the local one: every copy the session
    /// holds follows it, so Save never adds the song a second time.
    mutating func follow(id: String) {
        guard song.id != id else { return }
        saved.song.id = id; draft.song.id = id
        for i in past.indices { past[i].song.id = id }
        for i in future.indices { future[i].song.id = id }
    }

    // MARK: Just for me

    /// Sets this person's mark on a chord; nil takes it away (Back to the team's chord). The mark remembers the team's chord and the word under it.
    @discardableResult
    mutating func setMark(_ kind: ChordMarkKind?, on target: ChartChordTarget) -> Bool {
        guard allows(.mark) else { return false }
        change { snap in
            snap.marks.removeAll { $0.anchor == target.anchor }
            guard let kind else { return }
            let word = ChordMarks.segment(at: target.anchor, in: snap.song.chart.sections).map(ChordMarks.word(of:)) ?? ""
            snap.marks.append(ChordMark(anchor: target.anchor, chord: target.teamChord, word: word, kind: kind))
        }
        return true
    }

    /// Adds, or changes, this person's own chord over a word. It is theirs alone: the team's chart stays as it is.
    @discardableResult
    mutating func addPersonalChord(_ chord: String, at word: ChartWordTarget) -> Bool {
        guard allows(.addMine) else { return false }
        change { snap in
            let a = word.anchor
            guard snap.song.chart.sections.indices.contains(a.section), snap.song.chart.sections[a.section].lines.indices.contains(a.line),
                  let text = AddedChords.word(at: word.offset, in: snap.song.chart.sections[a.section].lines[a.line]) else { return }
            snap.added.removeAll { $0.sectionIndex == a.section && $0.lineIndex == a.line && $0.offset == word.offset }
            snap.added.append(AddedChord(sectionIndex: a.section, lineIndex: a.line, offset: word.offset, chord: chord, word: text))
        }
        return true
    }

    @discardableResult
    mutating func removePersonalChord(_ target: ChartChordTarget) -> Bool {
        guard allows(.removeMine) else { return false }
        change { snap in
            let a = target.anchor
            snap.added.removeAll { $0.sectionIndex == a.section && $0.lineIndex == a.line && $0.offset == target.offset }
        }
        return true
    }

    // MARK: For everyone

    /// One chart line rewritten, in the ChordPro's own line; marks on it follow their words, and lose their chord when it is gone.
    private mutating func editLine(at anchor: InkAnchor, _ edit: (ChartLineModel) -> ChartLineModel) {
        change { snap in
            let sections = snap.song.chart.sections
            guard sections.indices.contains(anchor.section), sections[anchor.section].lines.indices.contains(anchor.line) else { return }
            let old = sections[anchor.section].lines[anchor.line]
            let new = edit(old)
            guard new != old else { return }
            snap.song.chordPro = ChordPro.replacingLine(in: snap.song.chordPro, section: anchor.section, line: anchor.line, with: new)
            // A line's beats are one per chord, in order. When the chords change in number or order the beats were written for other
            // chords, and the parser would attach them again whenever the count matched, so they go in the same edit. A chord renamed
            // in place keeps them. (A stale `{x_beats}` line that already ignores itself goes too: nothing reads it.)
            if Self.beatsNoLongerFit(old: old, new: new) {
                snap.song.chordPro = ChordPro.settingBeats(in: snap.song.chordPro, section: anchor.section, line: anchor.line, to: nil)
            }
            let moved = ChordMarks.remapped(snap.marks, section: anchor.section, line: anchor.line, by: new.segmentMap(from: old))
            snap.marks = ChordMarks.settle(moved, with: snap.song.chart.sections)
            snap.added = AddedChords.reconcile(snap.added, with: snap.song.chart.sections)
        }
    }

    /// True when the chords of `new` are not the chords of `old` in the same places: another count, or the same chords in another order.
    static func beatsNoLongerFit(old: ChartLineModel, new: ChartLineModel) -> Bool {
        let before = old.segments.compactMap(\.chord), after = new.segments.compactMap(\.chord)
        if before.count != after.count { return true }
        return before != after && before.sorted() == after.sorted()
    }

    /// What timing the chords from a recording did.
    enum TimingResult: Equatable {
        /// The draft's beats were set; `timed` of the song's `chords` got their start from the recording, `repeats` sections the recording
        /// plays again were written into the chart's play order, and `ordered` says a play order was written.
        case timed(chords: Int, of: Int, repeats: Int, ordered: Bool)
        /// The recording's words match too few of the chart's chords, or the song has no tempo, so the chart is as it was.
        case noMatch
        /// Every chord already has beats (a chart timed and saved before, or typed), so there is nothing to time.
        case alreadyTimed
        /// The chart's tempo is more than a quarter from the recording's, so it is not timed (`RecordingPace`).
        case farTempo(chart: Int, recording: Int)
        /// This side cannot change the team's chart.
        case refused
    }

    /// Sets the beats of the team's chords from the recording's timed lyrics, as one step Undo can take back. Like every change for everyone it
    /// reaches the team only through Save, and only from a person who may change the team's song.
    /// `recordingTempo` is the recording's, when its lookup found one: the chart is timed at that pace, or not at all when its own tempo is too far from it.
    mutating func timeChords(from lyrics: TimedLyrics, recordingTempo: Double? = nil) -> TimingResult {
        guard allows(.timeChords) else { return .refused }
        let song = draft.song
        let sections = song.chart.sections
        let tempo: Double
        switch RecordingPace.choose(chart: song.bpm, recording: recordingTempo) {
        case .use(let bpm): tempo = Double(bpm)
        case .far(let chart, let recording): return .farTempo(chart: chart, recording: recording)
        }
        guard let plan = ChordTiming.plan(sections: sections, beatsPerBar: song.beatsPerBar, tempo: tempo, lyrics: lyrics, order: song.chart.order) else {
            // No plan because the words do not match, the lines miss the bar grid at the song's tempo, or the matched chords have beats already: planning again with no beats separates the last from the first two.
            var bare = sections
            for s in bare.indices { for l in bare[s].lines.indices { bare[s].lines[l].beats = nil } }
            let timeable = ChordTiming.plan(sections: bare, beatsPerBar: song.beatsPerBar, tempo: tempo, lyrics: lyrics) != nil
            return timeable ? .alreadyTimed : .noMatch
        }
        // An order the chart no longer fits was planned as none: the recording's order takes its place, and when the recording sings the chart as
        // written the line goes, so the chart is left as one that never had it.
        let stale = song.chart.order != nil && sections.fitting(song.chart.order) == nil
        change { snap in
            for line in plan.lines { snap.song.chordPro = ChordPro.settingBeats(in: snap.song.chordPro, section: line.section, line: line.line, to: line.beats) }
            if plan.order != nil || stale { snap.song.chordPro = ChordPro.settingOrder(in: snap.song.chordPro, to: plan.order) }
        }
        return .timed(chords: plan.timed, of: plan.chords, repeats: plan.repeats.count, ordered: plan.order != nil)
    }

    @discardableResult
    mutating func changeChord(_ target: ChartChordTarget, to chord: String) -> Bool {
        guard allows(.changeChord) else { return false }
        editLine(at: target.anchor) { $0.settingChord(at: target.offset, segment: target.anchor.segment, to: chord) }
        return true
    }

    @discardableResult
    mutating func removeChord(_ target: ChartChordTarget) -> Bool {
        guard allows(.removeChord) else { return false }
        editLine(at: target.anchor) { $0.settingChord(at: target.offset, segment: target.anchor.segment, to: nil) }
        return true
    }

    @discardableResult
    mutating func addChord(_ chord: String, at word: ChartWordTarget) -> Bool {
        guard allows(.addChord, word: word) else { return false }
        editLine(at: word.anchor) { $0.settingChord(at: word.offset, to: chord) }
        return true
    }

    /// The chord goes to the start of `word`, on its own line or another; a chord already there gives way.
    @discardableResult
    mutating func moveChord(_ target: ChartChordTarget, to word: ChartWordTarget) -> Bool {
        guard allows(.moveChord, word: word) else { return false }
        if target.anchor.section == word.anchor.section, target.anchor.line == word.anchor.line {
            editLine(at: target.anchor) { $0.movingChord(from: target.offset, segment: target.anchor.segment, to: word.offset) }
        } else {
            let before = draft
            editLine(at: target.anchor) { $0.settingChord(at: target.offset, segment: target.anchor.segment, to: nil) }
            editLine(at: word.anchor) { $0.settingChord(at: word.offset, to: target.teamChord) }
            // Two lines, one step.
            if past.count >= 2, past[past.count - 2] == before { past.removeLast() }
        }
        if moving != nil { focus = .none }
        return true
    }

    @discardableResult
    mutating func editWord(_ word: ChartWordTarget, to text: String) -> Bool {
        guard allows(.editWord, word: word) else { return false }
        // The spaces after the word stay, so the next word keeps its distance.
        let trailing = String(word.text.reversed().prefix { $0.isWhitespace }.reversed())
        let cleaned = Self.typedWord(text)
        guard !cleaned.isEmpty else { return false }
        editLine(at: word.anchor) { $0.replacingWord(at: word.offset, length: word.text.count, with: cleaned + trailing) }
        return true
    }

    /// A saved version back in the editor, until Save; the person's marks find their chords in it where they can.
    @discardableResult
    mutating func restore(_ version: Song) -> Bool {
        guard allows(.restore) else { return false }
        endFocus()
        change { snap in
            var song = version
            song.id = snap.song.id
            snap.song = song
            snap.marks = ChordMarks.settle(snap.marks, with: song.chart.sections)
            snap.added = AddedChords.reconcile(snap.added, with: song.chart.sections)
        }
        return true
    }

    /// For each line whose segments changed since the last save, where each old segment's words are now: ink addressed by segment follows them.
    var segmentMaps: [(section: Int, line: Int, map: [Int: Int])] {
        guard songChanged else { return [] }
        let old = saved.song.chart.sections, new = draft.song.chart.sections
        var maps: [(Int, Int, [Int: Int])] = []
        for s in old.indices where new.indices.contains(s) {
            for l in old[s].lines.indices where new[s].lines.indices.contains(l) && new[s].lines[l].segments != old[s].lines[l].segments {
                maps.append((s, l, new[s].lines[l].segmentMap(from: old[s].lines[l])))
            }
        }
        return maps
    }

    // MARK: Chords to offer

    /// The chords offered first when a chord is picked, spelled as the chart shows them: the chord without its bass, its plain root, then the
    /// song's own chords, eight at most and none twice.
    static func suggestions(for shown: String?, songChords: [String]) -> [String] {
        var out: [String] = []
        func add(_ name: String) { if !name.isEmpty, name != shown, !out.contains(name) { out.append(name) } }
        if let shown, let chord = Chord.parse(shown) {
            if chord.bass != nil { add(Chord(root: chord.root, quality: chord.quality, bass: nil).name()) }
            add(Chord(root: chord.root, quality: chord.isMinor ? "m" : "", bass: nil).name())
        }
        for chord in songChords { add(chord) }
        return Array(out.prefix(8))
    }

    /// What the person typed as a chord the chart can show, as "D", "Em7" or "D/F#", with its root and bass letters in capitals; nil for text
    /// that is not a chord.
    static func typedChord(_ text: String) -> String? {
        var trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.count <= 40 else { return nil }
        trimmed = trimmed.prefix(1).uppercased() + trimmed.dropFirst()
        if let slash = trimmed.firstIndex(of: "/"), trimmed.index(after: slash) < trimmed.endIndex {
            let after = trimmed.index(after: slash)
            trimmed.replaceSubrange(after...after, with: trimmed[after].uppercased())
        }
        return Chord.parse(trimmed)?.name()
    }

    /// Whether what the person typed is a chord the chart can show.
    static func isChord(_ text: String) -> Bool { typedChord(text) != nil }

    /// A typed word with surrounding whitespace trimmed and every bracket and newline that ChordPro reads as a chord or directive removed, and a leading # that would make the line a comment (the gate's review of PLS-112's chord editor).
    static func typedWord(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let cleaned = trimmed.filter { !("[]{}\n".contains($0)) }
        return String(cleaned.drop { $0 == "#" })
    }
}
