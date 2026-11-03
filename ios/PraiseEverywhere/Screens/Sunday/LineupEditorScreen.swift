import SwiftUI
import UIKit

/// The lineup editor (PRD 6.1 D, wireframe screen 8): the leader orders this Sunday's songs, sets each one's key, tempo, time
/// and note for that Sunday, writes the script note and a reference link, and publishes. Every change is saved on this device as
/// a draft straight away; Publish marks the lineup published. The lineup is read from the store on every draw, not copied: in a
/// church on the server the sync renames a bundled song and the Sunday itself to the server's ids moments after the first edit,
/// and a copy would keep the old ids, hide the songs and publish a lineup nobody can see. A song's sheet can be open when that
/// happens, so it follows the song to its new id and keeps what the leader has changed.
struct LineupEditorScreen: View {
    @Environment(ChurchStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var seeded = false
    @State private var showAdd = false
    @State private var editing: LineupEntry?
    @State private var published = false

    private var service: Service { store.thisSunday }
    private var lineup: Lineup { store.lineup(for: service.id) }
    private var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                // At the accessibility text sizes the badge goes under the date, so neither breaks a word to share the width (PREB-45).
                let heading = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: PESpace.s3)) : AnyLayout(HStackLayout(spacing: PESpace.s4))
                heading {
                    Text(service.longDate).peText(.overline, color: PEColor.accent).frame(maxWidth: .infinity, alignment: .leading)
                    if published {
                        PEBadge(text: "Published", tone: .accent, icon: "check")
                    } else {
                        PEBadge(text: "Draft", tone: .warning)
                    }
                }
                PEButton(title: "Add from library", variant: .tinted, icon: "plus", full: true) { showAdd = true }
                songs
                PETextField(label: "Script note", placeholder: "Pray after the second song, then keys pad into the next.",
                            text: Binding(get: { lineup.scriptNote ?? "" }, set: { new in change { $0.scriptNote = new.isEmpty ? nil : new } }),
                            helper: "Shown on This Sunday and in stage mode.", multiline: true, rows: 3)
                PETextField(label: "Reference link", placeholder: "https://",
                            text: Binding(get: { lineup.link ?? "" }, set: { new in change { $0.link = new.isEmpty ? nil : new } }),
                            helper: "A playlist or recording for the team.")
                publishBlock
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
        }
        .peScreenBackground(takesTyping: true)
        .navigationTitle("Setlist editor")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: seed)
        .peSheet(isPresented: $showAdd, detent: .large, takesTyping: true) {
            AddToLineupSheet(songs: store.songs.filter { !lineup.contains($0.id) }, onClose: { showAdd = false }) { song in
                showAdd = false
                change { $0.entries.append(LineupEntry(songID: song.id)) }
            }
        }
        .peSheet(item: $editing, detent: .large, takesTyping: true) { opened in
            let id = store.currentSongID(opened.songID)
            if let song = store.song(id) {
                LineupSongSheet(entry: lineup.entries.first { $0.songID == id } ?? opened, song: song, onClose: { editing = nil }) { saved in
                    editing = nil
                    change { l in if let i = l.entries.firstIndex(where: { $0.songID == saved.songID }) { l.entries[i] = saved } }
                }
            }
        }
    }

    private func seed() {
        guard !seeded else { return }
        seeded = true
        published = service.lineup == .published
    }

    /// Every edit is kept at once as a draft (PRD 6.1 D: the leader can leave and come back).
    private func change(_ edit: (inout Lineup) -> Void) {
        var edited = lineup
        edit(&edited)
        published = false
        store.saveLineup(edited, for: service.id)
    }

    private func publish() {
        store.saveLineup(lineup, for: service.id, publish: true)
        published = true
    }

    // MARK: Songs

    private var songs: some View {
        let entries = lineup.entries
        return PEListGroup(header: "Songs · \(entries.count)", inset: false) {
            ForEach(Array(entries.enumerated()), id: \.element.songID) { i, entry in
                if let song = store.song(entry.songID) {
                    row(i, entry: entry, song: song)
                }
            }
            if entries.isEmpty {
                Text("No songs yet. Add them from the library.").peText(.body, color: PEColor.textSecondary)
                    .padding(PESpace.s6).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func row(_ i: Int, entry: LineupEntry, song: Song) -> some View {
        let played = store.lineupSong(entry) ?? song
        let keyChanged = played.key != song.key
        let bpmChanged = played.bpm != song.bpm
        // At the accessibility text sizes the buttons go under the song, which then has the row's width and shows its title and note whole (PREB-49).
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .trailing, spacing: PESpace.s3)) : AnyLayout(HStackLayout(spacing: PESpace.s3))
        return layout {
            Button { editing = entry } label: {
                HStack(alignment: large ? .firstTextBaseline : .center, spacing: PESpace.s4) {
                    Text("\(i + 1)").font(PEText.mono.font).foregroundStyle(PEColor.textSecondary).fixedSize().frame(minWidth: 22)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(song.title).peText(.headline).lineLimit(large ? nil : 2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        PEFlowLayout(alignment: .center, spacing: 6) {
                            PEBadge(text: keyChanged ? "Key \(played.key) · was \(song.key)" : "Key \(played.key)", tone: keyChanged ? .accent : .neutral, compact: true)
                            PEBadge(text: played.time, compact: true)
                            PEBadge(text: "\(played.bpm) BPM", tone: bpmChanged ? .accent : .neutral, compact: true)
                            if let arrangement = Self.arrangement(song) { PEBadge(text: arrangement, compact: true) }
                        }
                        if let note = entry.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                            Text("Note: \(note)").peText(.footnote, color: PEColor.textSecondary).lineLimit(large ? nil : 2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PEPressStyle(dims: false))
            .accessibilityLabel("\(i + 1), \(song.title), key \(played.key), \(played.time), \(played.bpm) BPM")
            .accessibilityHint("Set the key, tempo, time and note for this Sunday")
            .accessibilityIdentifier("lineup-\(song.id)")
            HStack(spacing: PESpace.s3) {
                PEIconButton(icon: "chevron-up", size: 36, label: "Move \(song.title) up") { change { $0.entries.swapAt(i, i - 1) } }.disabled(i == 0)
                PEIconButton(icon: "chevron-down", size: 36, label: "Move \(song.title) down") { change { $0.entries.swapAt(i, i + 1) } }
                    .disabled(i == lineup.entries.count - 1)
                PEIconButton(icon: "x", size: 36, label: "Remove \(song.title)") { change { $0.entries.remove(at: i) } }
            }
        }
        .padding(.horizontal, PESpace.s5).padding(.vertical, PESpace.s4).frame(minHeight: PELayout.rowHeight)
    }

    /// "V1 V2 C V3", the sections in order, as the wireframe's arrangement chip reads.
    static func arrangement(_ song: Song) -> String? {
        let parts = song.chart.sections.map { section -> String in
            let label = (section.label ?? section.repeatOf ?? "").lowercased()
            let number = label.filter(\.isNumber)
            let letters = label.hasPrefix("chorus") ? "C" : label.hasPrefix("bridge") ? "B" : label.hasPrefix("verse") ? "V"
                : label.hasPrefix("pre") ? "PC" : label.hasPrefix("intro") ? "In" : label.hasPrefix("outro") || label.hasPrefix("ending") ? "Out"
                : label.hasPrefix("tag") ? "Tag" : label.hasPrefix("inter") ? "Int" : label.isEmpty ? "S" : String(label.prefix(1)).uppercased()
            return letters + number
        }
        return parts.isEmpty ? nil : parts.prefix(8).joined(separator: " ") + (parts.count > 8 ? " …" : "")
    }

    // MARK: Publish

    @ViewBuilder private var publishBlock: some View {
        if published {
            PECard(variant: .tint, padding: PESpace.s5) {
                HStack(alignment: .top, spacing: 12) {
                    PEIcon(name: "check", size: 20, color: PEColor.accent)
                    Text(store.isSynced ? "Published to your \(store.words.noun). Your \(store.words.group) sees these songs on \(store.words.homeTitle)."
                         : "Published on this \(device). Your \(store.words.group) is told once you create or join a \(store.words.noun).")
                        .peText(.subhead, color: PEColor.accentSoftText)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            VStack(spacing: PESpace.s3) {
                PEButton(title: "Publish and notify the team", size: .lg, icon: "megaphone", full: true, action: publish).disabled(lineup.entries.isEmpty)
                Text("Saved on this \(device) as a draft until you publish.").peText(.caption, color: PEColor.textSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
    }
}

/// Add from library: every song not yet in the lineup, searchable; a tap adds it at the end.
private struct AddToLineupSheet: View {
    let songs: [Song]
    var onClose: () -> Void
    var onPick: (Song) -> Void
    @State private var query = ""

    var body: some View {
        let shown = songs.filter { LibraryScreen.matches($0, query: query) }
        PESheetContent(title: "Add from library", onClose: onClose) {
            VStack(spacing: PESpace.s4) {
                PESearchField(text: $query, placeholder: "Title, artist or key")
                PEListGroup(inset: false) {
                    ForEach(shown) { song in
                        PESongRow(title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time,
                                  starter: song.starter, combined: song.combined) { onPick(song) }
                            .accessibilityIdentifier("add-\(song.id)")
                    }
                    if shown.isEmpty {
                        Text(songs.isEmpty ? "Every song in the library is already in the setlist." : "No songs match “\(query)”.")
                            .peText(.body, color: PEColor.textSecondary).padding(PESpace.s6).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

/// One lineup song's settings for this Sunday: key, tempo, time and a note. The song in the library keeps its own.
private struct LineupSongSheet: View {
    let entry: LineupEntry
    let song: Song
    var onClose: () -> Void
    var onSave: (LineupEntry) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var heightClass
    @State private var key: String
    @State private var bpm: Int
    @State private var time: String
    @State private var note: String
    @State private var keysUp = false
    @State private var captionOutOfPadFooter = false

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    /// At the three largest text sizes on a phone the caption goes to the end of the list. Fixed under the list, the footer took half the sheet and cut
    /// its caption, and, with the keys up, the button too (PREB-58). An iPad moves it wherever the footer's half of the sheet is too short for the caption whole: on its side
    /// with the keys up, from the third accessibility size on an iPad Pro 11 turned since launch and from the first on an iPad mini, while an iPad Pro 13 always has the room (PREB-65).
    private var captionScrolls: Bool { isPhone ? typeSize >= .accessibility3 : captionOutOfPadFooter }
    /// On a phone on its side the keys leave the sheet no room for a line of the note under a title and a footer: an iPhone SE's list had 24 points at the default
    /// text size and none at the second accessibility size (PREB-64). So Save moves up to the title's row and the caption waits for the keys to go down.
    private var saveInTitleRow: Bool { isPhone && heightClass == .compact && keysUp }
    /// At the three largest sizes the note gives up its spare row as well: under it, the rise to the field's end would cut the top of the line being typed.
    private var noteRows: Int { saveInTitleRow && captionScrolls ? 1 : 2 }
    /// Past the default text size on a phone, Song's own goes under the stepper where the two do not fit on one line. Squeezed beside it, the
    /// stepper broke the tempo and BPM across lines, and on an iPhone SE showed "..." for the tempo (PREB-58).
    private var songsOwnCanMove: Bool { isPhone && typeSize > .large }

    init(entry: LineupEntry, song: Song, onClose: @escaping () -> Void, onSave: @escaping (LineupEntry) -> Void) {
        self.entry = entry
        self.song = song
        self.onClose = onClose
        self.onSave = onSave
        _key = State(initialValue: entry.key.map(KeyNames.normalized) ?? song.key)
        _bpm = State(initialValue: entry.bpm ?? song.bpm)
        _time = State(initialValue: entry.time ?? song.time)
        _note = State(initialValue: entry.note ?? "")
    }

    private var timeOptions: [String] {
        let base = SongEditorDraft.timeOptions
        return base.contains(song.time) ? base : [song.time] + base
    }

    var body: some View {
        PESheetContent(title: saveInTitleRow ? "" : song.title, onClose: onClose, footerInTitleRow: saveInTitleRow) {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                VStack(alignment: .leading, spacing: PESpace.s3) {
                    Text("Key this Sunday").peText(.footnote, color: PEColor.textSecondary)
                    PEKeyPicker(value: $key, original: song.key)
                }
                VStack(alignment: .leading, spacing: PESpace.s3) {
                    Text("Tempo this Sunday").peText(.footnote, color: PEColor.textSecondary)
                    let tempoRow = songsOwnCanMove ? AnyLayout(PEBesideOrUnder(spacing: PESpace.s4, underSpacing: PESpace.s3)) : AnyLayout(HStackLayout())
                    tempoRow {
                        PEStepper(value: $bpm, unit: "BPM", caption: bpm == song.bpm ? "the song's own tempo" : "the song's own is \(song.bpm)", range: 40...220)
                            .frame(maxWidth: songsOwnCanMove ? .infinity : nil, alignment: .leading)
                            .accessibilityIdentifier("lineup-tempo")
                        if !songsOwnCanMove { Spacer(minLength: 0) }
                        if bpm != song.bpm {
                            PEButton(title: "Song's own", variant: .plain, size: .sm, icon: "rotate-ccw") { bpm = song.bpm }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: PESpace.s3) {
                    Text("Time").peText(.footnote, color: PEColor.textSecondary)
                    PESegmentedControl(timeOptions, selection: $time)
                }
                PETextField(label: "Note for this Sunday", placeholder: "Start soft, build on verse 3.", text: $note, multiline: true, rows: noteRows)
                if captionScrolls && !saveInTitleRow { caption }
            }
        } footer: {
            if saveInTitleRow {
                // Save goes small beside the title. A title or a text size too large for the two on one line gives Save the title's place, with no word cut.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PESpace.s4) {
                        Text(song.title).peText(.title3).fixedSize().accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        saveButton(size: .sm)
                    }
                    saveButton(full: true).fixedSize(horizontal: false, vertical: true)
                }
            } else if !isPhone {
                ViewThatFits(in: .vertical) {
                    VStack(spacing: PESpace.s3) {
                        saveButton(full: true)
                        caption
                    }
                    .onAppear { captionOutOfPadFooter = false }
                    saveButton(full: true).fixedSize(horizontal: false, vertical: true)
                        .onAppear { captionOutOfPadFooter = true }
                }
            } else {
                VStack(spacing: PESpace.s3) {
                    saveButton(full: true).fixedSize(horizontal: false, vertical: captionScrolls)
                    if !captionScrolls { caption }
                }
            }
        }
        .onKeyboardTop { keysUp = $0 != nil }
    }

    private func saveButton(size: PEButtonSize = .md, full: Bool = false) -> some View {
        PEButton(title: "Save for this Sunday", size: size, full: full) {
            var saved = entry
            saved.key = key == song.key ? nil : key
            saved.bpm = bpm == song.bpm ? nil : bpm
            saved.time = time == song.time ? nil : time
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.note = trimmed.isEmpty ? nil : trimmed
            onSave(saved)
        }
    }

    private var caption: some View {
        Text("\(song.title) in the library keeps its own key and \(song.bpm) BPM.").peText(.caption, color: PEColor.textSecondary)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}
