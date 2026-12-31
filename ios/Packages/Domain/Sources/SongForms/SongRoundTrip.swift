import ChordKit
import Domain
import Foundation

/// Opens, saves and reads back a made-up song on the app's own code and says what changed. `DomainTests` runs it as a test on every form and
/// the push check runs it again beside the files (`SongFileCases`). Each rule answers with its faults, one line each; none means it held.
public enum SongRoundTrip {
    /// The song as the library holds it once its ChordPro file is read.
    public static func song(_ form: SongForm) -> Song {
        let chart = ChordPro.parse(form.chordPro)
        return Song(
            id: "form-\(form.number)", title: form.title, artist: form.value("artist") ?? form.value("composer") ?? form.value("lyricist") ?? "",
            key: form.key, time: form.value("time") ?? "4/4", bpm: form.value("tempo").flatMap(Int.init) ?? 80, credits: credits(form),
            chordPro: ChordPro.write(chart))
    }

    private static func credits(_ form: SongForm) -> [String] {
        let composed = [form.value("composer").map { "Music: \($0)" }, form.value("lyricist").map { "Words: \($0)" }].compactMap(\.self)
        return (composed.isEmpty ? [form.value("artist")].compactMap(\.self) : composed)
            + [form.value("copyright"), form.value("ccli").map { "CCLI Song #\($0)" }].compactMap(\.self)
    }

    /// Rule 1: a song read, written, kept on the phone or opened and saved in the editor without a change says what it said.
    public static func saveFaults(_ form: SongForm) -> [String] {
        let wanted = SongFacts(form)
        var faults: [String] = []
        func check(_ step: String, _ chart: ChordProSong, headers: Set<String>? = nil) {
            let read = SongFacts(chart)
            let difference = headers.map { wanted.difference(from: read.keeping(headers: $0)) } ?? wanted.difference(from: read)
            if let difference { faults.append("song \(form.number), \(step): \(difference)") }
        }
        func check(_ step: String, _ song: Song, as before: Song) {
            if song.credits != before.credits { faults.append("song \(form.number), \(step): credits \(before.credits) became \(song.credits)") }
            for (name, was, now) in [
                ("title", before.title, song.title), ("artist", before.artist, song.artist), ("key", before.key, song.key), ("time", before.time, song.time),
                ("tempo", "\(before.bpm)", "\(song.bpm)"), ("original key", before.originalKey ?? "none", song.originalKey ?? "none"),
            ] where was != now { faults.append("song \(form.number), \(step): \(name) \(was) became \(now)") }
        }

        check("read", ChordPro.parse(form.chordPro))
        let song = song(form)
        check("written", song.chart)

        if let kept = try? JSONDecoder().decode(Song.self, from: JSONEncoder().encode(song)) {
            if kept != song { faults.append("song \(form.number), kept on the phone: it read back as another song") }
        } else {
            faults.append("song \(form.number), kept on the phone: it could not be read back")
        }

        // The editor writes a key, a tempo and a time line for every song, so those a file left out are there after a save.
        let written = Set(form.headers.map(\.name))
        let saved = SongEditorDraft(song: song).song(existing: song, id: song.id)
        check("saved in the editor", saved.chart, headers: written)
        check("saved in the editor", saved, as: song)
        let again = SongEditorDraft(song: saved).song(existing: saved, id: song.id)
        if again.chordPro != saved.chordPro { faults.append("song \(form.number), saved in the editor twice: the second save changed the chart") }

        var typed = SongEditorDraft()
        typed.paste(form.chordPro)
        let pasted = typed.song(existing: nil, id: song.id)
        // A pasted song's writers are one field, so who wrote the words and who the music is one line; every name is still in it.
        let writers: Set = ["artist", "composer", "lyricist"]
        let names = writers.compactMap(form.value)
        let kept = SongFacts(pasted.chart).keeping(headers: written.subtracting(writers))
        if let difference = wanted.keeping(headers: Set(SongForm.headerNames).subtracting(writers)).difference(from: kept) {
            faults.append("song \(form.number), pasted and saved: \(difference)")
        }
        for name in names where !(pasted.chart.meta["artist"] ?? "").contains(name) { faults.append("song \(form.number), pasted and saved: lost \(name)") }
        for (step, song) in [("saved in the editor", saved), ("pasted and saved", pasted)] {
            for line in song.credits where line.contains("Licen") { faults.append("song \(form.number), \(step): prints “\(line)”, which nobody entered") }
        }
        return faults
    }

    /// Rule 2: a song moved to any key and back has the chords it had, and read through a date's key it names each chord as read from its own.
    public static func keyFaults(_ form: SongForm) -> [String] {
        let song = song(form)
        let keys = KeyNames.names(like: song.key)
        let chords = song.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord)
        var faults: [String] = []
        for date in keys {
            let played = song.played(in: date)
            let there = played.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord)
            guard there.count == chords.count else {
                faults.append("song \(form.number) in \(song.key) on a date in \(date): \(chords.count) chords became \(there.count)")
                continue
            }
            let back = played.played(in: song.key).chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord)
            for (chord, returned) in zip(chords, back) where SongFacts.plain(chord) != SongFacts.plain(returned) {
                faults.append("song \(form.number) in \(song.key) moved to \(date) and back: \(chord) became \(returned)")
            }
            for reader in keys {
                let straight = ChordDisplay(writtenKey: song.key, key: reader)
                let through = ChordDisplay(writtenKey: played.key, key: reader)
                for (chord, moved) in zip(chords, there) where straight.name(for: chord) != through.name(for: moved) {
                    faults.append(
                        "song \(form.number) in \(song.key) on a date in \(date) read in \(reader): \(chord) reads \(through.name(for: moved)), "
                            + "not \(straight.name(for: chord))")
                }
            }
        }
        return faults
    }

    /// Rule 3: what a person put on a chart - typed notes, drawings, marks and chords of their own - is where it was after the song is saved
    /// without a change, and shows on the song as a date plays it.
    public static func noteFaults(_ form: SongForm) -> [String] {
        let song = song(form)
        let sections = song.chart.sections
        var marks: [ChordMark] = []
        var added: [AddedChord] = []
        var notes: [LineNote] = []
        var groups: [InkGroup] = []
        for (s, section) in sections.enumerated() {
            notes.append(LineNote(section: s, line: LineNote.heading, text: "heading \(s)"))
            for (l, line) in section.lines.enumerated() {
                notes.append(LineNote(section: s, line: l, text: "line \(s).\(l)"))
                for (g, segment) in line.segments.enumerated() {
                    let anchor = InkAnchor(section: s, line: l, segment: g)
                    groups.append(InkGroup(anchor: anchor, drawing: Data("drawn \(s).\(l).\(g)".utf8)))
                    guard let chord = segment.chord else { continue }
                    let kinds: [ChordMarkKind] = [.hide, .strike, .play(chord)]
                    marks.append(ChordMark(anchor: anchor, chord: chord, word: ChordMarks.word(of: segment), kind: kinds[marks.count % kinds.count]))
                }
                for piece in line.pieces(showingChords: true) where piece.chord == nil {
                    guard let word = AddedChords.word(at: piece.offset, in: line) else { continue }
                    added.append(AddedChord(sectionIndex: s, lineIndex: l, offset: piece.offset, chord: "F#m", word: word))
                }
            }
        }
        var faults: [String] = []
        let saved = SongEditorDraft(song: song).song(existing: song, id: song.id).chart.sections
        let reconciled = ChordMarks.reconcile(marks, with: saved)
        if reconciled.kept != marks || !reconciled.dropped.isEmpty {
            faults.append("song \(form.number): a save dropped \(reconciled.dropped.count) chord marks")
        }
        if AddedChords.reconcile(added, with: saved) != added { faults.append("song \(form.number): a save moved or dropped an added chord") }
        if LineNotes.resolved(notes, lineCounts: saved.map(\.lines.count)) != notes {
            faults.append("song \(form.number): a save moved or dropped a typed note")
        }

        let layer = InkLayer(key: song.key, capo: 0, lyricsOnly: false, groups: groups, chart: KeyedChart(song))
        if layer.noteBody.flatMap({ InkLayer.note(in: $0) })?.groups != groups { faults.append("song \(form.number): a drawing was not read back as drawn") }
        for group in groups where ChordMarks.segment(at: group.anchor, in: saved) != ChordMarks.segment(at: group.anchor, in: sections) {
            faults.append("song \(form.number): a drawing at \(group.anchor) stands over other words after a save")
        }

        for date in KeyNames.names(like: song.key) {
            let played = song.played(in: date)
            let shown = ChordMarks.apply(ChordMarks.transposed(marks, from: song.key, to: played.key), to: played.chart.sections, editing: true)
            let count = shown.flatMap(\.lines).flatMap(\.segments).count { $0.mark != nil }
            if count != marks.count { faults.append("song \(form.number) on a date in \(date): \(count) of \(marks.count) chord marks show") }
        }
        return faults
    }

    /// Rule 4: a text cut short anywhere keeps every word and chord that stands before the cut.
    public static func cutFaults(_ form: SongForm, text: String, named name: String, points: Int = 12) -> [String] {
        var random = SeededRandom(state: SongForm.seed &+ UInt64(form.number))
        return (0..<points).compactMap { _ in
            let cut = String(text.prefix(Int.random(in: 1..<text.count, using: &random)))
            let chart = SongTextReading.read(cut).chart
            // Cut before the first words or chord there is no chart, which Add song and the editor's Save refuse.
            guard !chart.sections.isEmpty else { return nil }
            return missing(from: ChordPro.write(chart), of: cut).map { "song \(form.number), \(name) cut after \(cut.count) characters: lost “\($0)”" }
        }
    }

    /// The first word of `text` that `read` holds fewer times.
    public static func missing(from read: String, of text: String) -> String? {
        func words(_ text: String) -> [String] {
            // A line cut inside a directive's name is read as words, a whole one by what follows its name.
            let said = text.split(whereSeparator: \.isNewline).map { line -> Substring in
                // A singer's key is written back under the app's own name for it.
                if let sung = ChordPro.directive(String(line)), sung.name == ChordPro.singerKeyDirective,
                    let singer = sung.arg.flatMap(SingerKey.init(directive:))
                {
                    return Substring("\(singer.name) \(singer.key)")
                }
                return line.hasPrefix("{") && line.hasSuffix("}") ? line.firstIndex(of: ":").map { line[$0...] } ?? "" : line
            }
            return SongFacts.plain(said.joined(separator: " ")).split { !$0.isLetter && !$0.isNumber && $0 != "#" }.map { $0.lowercased() }
        }
        var left = words(read).reduce(into: [:]) { $0[$1, default: 0] += 1 }
        return words(text).first { word in
            left[word, default: 0] -= 1
            return left[word]! < 0
        }
    }
}
