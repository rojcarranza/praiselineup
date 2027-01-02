import ChordKit
import Domain
import SwiftUI
import UIKit

/// The lineup editor (PRD 6.1 D, wireframe screen 8): the leader orders this Sunday's songs, sets each one's key, tempo, time
/// and note for that Sunday, writes the script note and a reference link, and publishes. Every change is saved on this device as
/// a draft straight away; Publish marks the lineup published. The lineup is read from the store on every draw, not copied: in a
/// church on the server the sync renames a bundled song and the Sunday itself to the server's ids moments after the first edit,
/// and a copy would keep the old ids, hide the songs and publish a lineup nobody can see. A song's sheet can be open when that
/// happens, so it follows the song to its new id and keeps what the leader has changed.
struct LineupEditorScreen: View {
    /// What the page was opened for: one date, or whichever date is next in one group.
    enum Subject {
        case date(String)
        case nextDate(FormGroup)
    }
    let subject: Subject
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @State private var showAdd = false
    /// The set a song picked from the library goes into.
    @State private var addToSet = 0
    /// The library Add from library shows, kept while this setlist is planned: the sheet closes after each song (issue #1260).
    @State private var addFrom: String?
    @State private var editing: LineupEntry?

    /// What the page finds for the date it was opened with. Only a page opened for a group's next date reads This Sunday, and only while
    /// that group is open: a date that is gone must not fall back to it, or the leader would edit another date's setlist (PLS-400).
    private var lookup: DateLookup {
        switch subject {
        case .date(let id): store.lookup(id)
        case .nextDate(let group): group.isOpen(in: store) ? .here(store.nextDate) : .gone
        }
    }
    /// The date a save goes to, asked again by each save. A text field sends its last words, and a sheet its pick, after the group has
    /// changed and before the page is drawn without them; with no date here they are dropped.
    private var dateToSave: GroupDate? {
        if case .here(let service) = lookup { return service }
        return nil
    }
    /// The date the editor draws, which it does only for one that is here.
    private var service: GroupDate { dateToSave ?? store.nextDate }
    private var lineup: Lineup { store.lineup(for: service.id) }

    var body: some View {
        switch lookup {
        case .here: editor
        case .arriving:
            lockedPage(id: "date-loading") { PendingPageCard(words: "Loading this date…", id: "date-loading") }
        case .gone:
            lockedPage(lostGroup ?? String(localized: "This date was removed, so its setlist can't be changed."), id: "date-removed")
        case .ended:
            lockedPage(String(localized: "This date has passed, so its setlist can't be changed."), id: "date-ended")
        }
    }

    /// Why a page opened for a group's next date cannot save: that group is no longer the open one.
    private var lostGroup: String? {
        guard case .nextDate(let group) = subject else { return nil }
        return group.lock(in: store)
    }

    /// The page for a date that cannot be edited: it says why and changes nothing.
    private func lockedPage(_ words: String, id: String) -> some View {
        lockedPage(id: id) {
            PLCard { Text(words).plText(.subhead, color: PLColor.textSecondary) }
                .padding(.horizontal, PLLayout.screenMargin).accessibilityIdentifier(id)
        }
    }

    private func lockedPage<Card: View>(id: String, @ViewBuilder card: () -> Card) -> some View {
        ScrollView {
            card()
        }
        .plScreenBackground()
        .navigationTitle("Setlist editor")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                // At the accessibility text sizes the badge goes under the date, so neither breaks a word to share the width (PREB-45).
                let heading =
                    typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: PLSpace.s3)) : AnyLayout(HStackLayout(spacing: PLSpace.s4))
                heading {
                    Text(service.kind == .service ? service.longDate : "\(service.kind.title) · \(service.whenLine)").plText(.overline, color: PLColor.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    switch service.lineup {
                    case .published: PLBadge(text: "Published", tone: .accent, icon: "check")
                    case .publishing, .publishingEdit: PLBadge(text: "Publishing", tone: .accent, icon: "megaphone")
                    case .editWaiting: PLBadge(text: "Edited", tone: .warning, icon: "pencil")
                    case .draft, .none: PLBadge(text: "Draft", tone: .warning)
                    }
                }
                if service.kind != .service { setsBlock }
                if service.sets.isEmpty { PLButton(title: "Add from library", variant: .tinted, icon: "plus", full: true) { openAdd(set: 0) } }
                songs
                PLTextField(
                    label: "Script note",
                    placeholder: store.words.isBand
                        ? "Count in from the click, then straight into the next song." : "Pray after the second song, then keys pad into the next.",
                    text: Binding(get: { lineup.scriptNote ?? "" }, set: { new in change { $0.scriptNote = new.isEmpty ? nil : new } }),
                    helper: store.words.isBand ? "Shown on Next gig and in stage mode." : "Shown on This Sunday and in stage mode.", multiline: true, rows: 3)
                PLTextField(
                    label: "Reference link", placeholder: "https://",
                    text: Binding(get: { lineup.link ?? "" }, set: { new in change { $0.link = new.isEmpty ? nil : new } }),
                    helper: store.words.isBand ? "A playlist or recording for the band." : "A playlist or recording for the team.")
                publishBlock
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground(takesTyping: true)
        .navigationTitle("Setlist editor")
        .navigationBarTitleDisplayMode(.inline)
        .plSheet(isPresented: $showAdd, detent: .large, takesTyping: true) {
            AddToLineupSheet(
                besides: Set(lineup.songIDs), lastUsed: store.lastUsed(before: service), source: $addFrom, onClose: { showAdd = false }
            ) { song in
                showAdd = false
                // A song of the leader's own goes in as the group's copy, and theirs stays theirs (PRD L, PLS-517). Making the copy already
                // adds a song to the open group, so it waits for the date too.
                guard dateToSave != nil, let id = store.setlistSongID(for: song.id) else { return }
                let set = min(addToSet, service.setCount - 1)
                change { $0.entries.append(LineupEntry(songID: id, set: set == 0 ? nil : set)) }
            }
        }
        .plForm(
            item: $editing, draft: { store.draftKey(.setlistSong($0.songID, date: service.id)) }, detent: .large, takesTyping: true,
            smokeItems: Array(lineup.entries.prefix(1)),
            content: { opened, close in
                let id = store.currentSongID(opened.songID)
                if let song = store.song(id) {
                    LineupSongSheet(
                        entry: lineup.entries.first { $0.songID == id } ?? opened, song: song, date: service.id,
                        lead: service.lead.flatMap(store.name(of:)), onClose: close)
                }
            })
    }

    private func openAdd(set: Int) {
        addToSet = set
        SheetTiming.begin("AddFromLibraryOpen")
        showAdd = true
    }

    /// Every edit is kept at once as a draft, also one to a published setlist: the leader publishes again (PRD 6.1 D: the leader can leave and come back).
    private func change(_ edit: (inout Lineup) -> Void) {
        guard let date = dateToSave else { return }
        var edited = store.lineup(for: date.id)
        edit(&edited)
        store.saveLineup(edited, for: date.id)
    }

    private func publish() {
        guard let date = dateToSave else { return }
        store.saveLineup(store.lineup(for: date.id), for: date.id, publish: true)
        Analytics.shared.signal(.setlistPublished)
    }

    /// Publishing an edit ends the leader's work on a setlist the team already has, so the editor closes onto the page it was opened
    /// from (issue #1195). The first publish keeps the editor open: its note is where the leader reads that the team was told.
    private func publishChanges() {
        publish()
        dismiss()
    }

    // MARK: Songs

    @ViewBuilder private var songs: some View {
        songLists
            .reorderContainer(for: LineupEntry.self, in: Int.self) { drop in
                // Only a ForEach filtered to existing songs may be reorderable: a row that draws nothing crashes SwiftUI at lift.
                guard let id = drop.sources.first else { return }
                var before: String?
                if case .before(let target) = drop.destination.position { before = target }
                Self.lightHaptic()
                change { $0.move(id, toSet: drop.destination.collectionID, of: service.setCount, before: before) }
            }
    }

    private static func lightHaptic() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }

    /// Read once for a list and its rows. SwiftUI can draw a row again after its song is gone (the group left the phone, the sign-in ended)
    /// and before the list is made without it, so a row that asked the store again found no song and stopped the app.
    private func songs(of entries: [LineupEntry]) -> [String: Song] {
        Dictionary(entries.compactMap { entry in store.song(entry.songID).map { (entry.songID, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    @ViewBuilder private var songLists: some View {
        let used = store.lastUsed(before: service)
        if service.sets.isEmpty {
            let entries = lineup.entries
            let held = songs(of: entries)
            let shown = entries.filter { held[$0.songID] != nil }
            PLListGroup(header: String(localized: "Songs · \(entries.count)"), inset: false) {
                ForEach(shown, id: \.songID) { entry in
                    row(shown.firstIndex(of: entry) ?? 0, entry: entry, song: held[entry.songID]!, used: used)
                }
                .reorderable(collectionID: 0)
                if entries.isEmpty {
                    Text("No songs yet. Add them from the library.").plText(.body, color: PLColor.textSecondary)
                        .padding(PLSpace.s6).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                ForEach(0..<service.setCount, id: \.self) { set in
                    let entries = lineup.entries(inSet: set, of: service.setCount)
                    VStack(alignment: .leading, spacing: 6) {
                        PLSetHeader(
                            set: set + 1, name: service.setName(set), count: entries.count,
                            planned: service.setMinutes(set), estimate: NextDateScreen.minutes(of: entries.compactMap { store.song($0.songID) }))
                        PLListGroup(inset: false) {
                            let held = songs(of: entries)
                            let shown = entries.filter { held[$0.songID] != nil }
                            ForEach(shown, id: \.songID) { entry in
                                row(shown.firstIndex(of: entry) ?? 0, entry: entry, song: held[entry.songID]!, used: used)
                            }
                            .reorderable(collectionID: set)
                            if entries.isEmpty {
                                Text("No songs in this set yet.").plText(.subhead, color: PLColor.textSecondary).padding(PLSpace.s6).frame(
                                    maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        PLButton(title: String(localized: "Add to \(service.setName(set))"), variant: .tinted, size: .sm, icon: "plus") { openAdd(set: set) }
                            .accessibilityIdentifier("add-to-set-\(set + 1)")
                    }
                }
            }
        }
    }

    // MARK: Sets

    /// A gig's sets: their names and lengths, add and remove one (PRD M, screen 8). A set that goes hands its songs to the last one left.
    private var setsBlock: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text("Sets").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary).padding(.horizontal, 4)
            PLListGroup(inset: false) {
                ForEach(service.sets.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: PLSpace.s3) {
                        PLTextField(
                            placeholder: String(localized: "Set \(i + 1)"),
                            text: Binding(get: { service.sets[i].name }, set: { name in editSets { $0[i].name = name } }))
                        PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s2) {
                            Text("Length").plText(.subhead, color: PLColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                            HStack(spacing: PLSpace.s3) {
                                PLIconButton(icon: "minus", size: 32, label: String(localized: "Shorten \(service.setName(i)) by 5 minutes")) {
                                    editSets { $0[i].minutes = max(5, $0[i].minutes - 5) }
                                }
                                Text("\(service.sets[i].minutes) min").font(PLFont.sans(600, 16, relativeTo: .body)).monospacedDigit().frame(minWidth: 64)
                                PLIconButton(icon: "plus", size: 32, label: String(localized: "Lengthen \(service.setName(i)) by 5 minutes")) {
                                    editSets { $0[i].minutes = min(600, $0[i].minutes + 5) }
                                }
                                PLIconButton(icon: "trash", size: 32, label: String(localized: "Remove \(service.setName(i))")) {
                                    editSets { $0.remove(at: i) }
                                }
                            }
                        }
                    }
                    .padding(PLSpace.s5)
                }
            }
            if service.sets.count < 6 {
                PLButton(title: "Add a set", variant: .tinted, size: .sm, icon: "plus") {
                    editSets { $0.append(GigSet(name: "Set \($0.count + 1)", minutes: $0.last?.minutes ?? 45)) }
                }
                .accessibilityIdentifier("add-set")
            }
        }
    }

    private func editSets(_ edit: (inout [GigSet]) -> Void) {
        guard let date = dateToSave else { return }
        var sets = date.sets
        edit(&sets)
        store.updateDate(date.id, kind: date.kind, date: date.date, place: date.place, sets: sets)
    }

    private func row(_ i: Int, entry: LineupEntry, song: Song, used: [String: LastUsed]) -> some View {
        let played = store.lineupSong(entry) ?? song
        let keyChanged = played.key != song.key
        let bpmChanged = played.bpm != song.bpm
        // The key the date's leader sings this song in, while the setlist has it in another (PLS-328): the sheet offers it in one tap.
        let offer = song.singerKey(for: service.lead.flatMap(store.name(of:))).flatMap { $0.key == played.key ? nil : $0 }
        let offerName = offer?.shortName(among: song.singerKeys) ?? ""
        // At the accessibility text sizes the buttons go under the song, which then has the row's width and shows its title and note whole (PREB-49).
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .trailing, spacing: PLSpace.s3)) : AnyLayout(HStackLayout(spacing: PLSpace.s3))
        return layout {
            Button {
                editing = entry
            } label: {
                HStack(alignment: large ? .firstTextBaseline : .center, spacing: PLSpace.s4) {
                    Text("\(i + 1)").font(PLText.mono.font).foregroundStyle(PLColor.textSecondary).fixedSize().frame(minWidth: 22)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(song.title).plText(.headline).lineLimit(large ? nil : 2).multilineTextAlignment(.leading).fixedSize(
                            horizontal: false, vertical: true)
                        PLFlowLayout(alignment: .center, spacing: 6) {
                            PLBadge(
                                text: keyChanged ? String(localized: "Key \(played.key) · was \(song.key)") : String(localized: "Key \(played.key)"),
                                tone: keyChanged ? .accent : .neutral, compact: true)
                            PLBadge(text: played.time, compact: true)
                            PLBadge(text: String(localized: "\(played.bpm) BPM"), tone: bpmChanged ? .accent : .neutral, compact: true)
                            if let arrangement = Self.arrangement(song) { PLBadge(text: arrangement, compact: true) }
                            if let used = used[song.id] { PLBadge(text: LastUsedText.badge(used), tone: used.recent ? .warning : .neutral, compact: true) }
                            if let offer { PLBadge(text: "\(offerName): \(offer.key)", icon: "mic-vocal", compact: true) }
                        }
                        if let note = entry.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                            Text("Note: \(note)").plText(.footnote, color: PLColor.textSecondary).lineLimit(large ? nil : 2).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        let linked = ReferenceLink.links(entry.links)
                        if !linked.isEmpty {
                            Text(linked.map(\.service.name).joined(separator: ", ")).plText(.footnote, color: PLColor.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PLPressStyle(dims: false))
            .accessibilityLabel(
                Text("\(i + 1), \(song.title), key \(played.key), \(played.time), \(played.bpm) BPM")
                    + (offer.map { Text(", \(offerName) sings it in \($0.key)") } ?? Text(verbatim: ""))
                    + (used[song.id].map { Text(", \(LastUsedText.spoken($0))") } ?? Text(verbatim: ""))
            )
            .accessibilityHint(
                store.words.isBand ? "Set the key, tempo, time and note for this gig" : "Set the key, tempo, time and note for this Sunday"
            )
            .accessibilityIdentifier("lineup-\(song.id)")
            .accessibilityAction(named: "Move up") { move(entry, to: .up) }
            .accessibilityAction(named: "Move down") { move(entry, to: .down) }
            .accessibilityAction(named: "Move to top") { move(entry, to: .top) }
            .accessibilityAction(named: "Move to bottom") { move(entry, to: .bottom) }
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in Self.lightHaptic() })
            HStack(spacing: PLSpace.s3) {
                PLIcon(name: "grip", size: 16, color: PLColor.textTertiary).frame(width: 24, height: 36).accessibilityHidden(true)
                if service.sets.count > 1 { moveToSet(entry, song) }
                PLIconButton(icon: "x", size: 36, label: String(localized: "Remove \(song.title)")) {
                    change { l in l.entries.removeAll { $0.songID == entry.songID } }
                }
            }
        }
        .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s4).frame(minHeight: PLLayout.rowHeight)
    }

    private enum Step { case up, down, top, bottom }

    /// The accessibility moves: the song goes one place or to either end of its set, and VoiceOver says where it landed.
    private func move(_ entry: LineupEntry, to step: Step) {
        let count = service.setCount
        guard let here = lineup.place(of: entry.songID, of: count) else { return }
        let set = min(entry.set ?? 0, count - 1)
        let inSet = lineup.entries(inSet: set, of: count).map(\.songID)
        let target: Int
        switch step {
        case .up: target = here.index - 1
        case .down: target = here.index + 1
        case .top: target = 0
        case .bottom: target = here.count - 1
        }
        guard target >= 0, target < here.count, target != here.index else { return }
        // Moving down lands after the song at the target; every other move lands before it.
        let after = target > here.index
        let before: String? = after ? (target + 1 < inSet.count ? inSet[target + 1] : nil) : inSet[target]
        change { $0.move(entry.songID, toSet: set, of: count, before: before) }
        AccessibilityNotification.Announcement(String(localized: "\(target + 1) of \(here.count)")).post()
    }

    /// A song moves to the end of another set from its row's menu.
    private func moveToSet(_ entry: LineupEntry, _ song: Song) -> some View {
        Menu {
            ForEach(0..<service.setCount, id: \.self) { set in
                Button(service.setName(set)) {
                    change { l in
                        guard let i = l.entries.firstIndex(where: { $0.songID == entry.songID }) else { return }
                        var moved = l.entries.remove(at: i)
                        moved.set = set == 0 ? nil : set
                        l.entries.append(moved)
                    }
                }
            }
        } label: {
            PLIcon(name: "chevrons-up-down", size: 16, color: PLColor.accent).frame(width: 36, height: 36).frame(
                minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin
            ).contentShape(Rectangle())
        }
        .accessibilityLabel("Move \(song.title) to another set")
    }

    /// "V1 V2 C V3", the sections in order, as the wireframe's arrangement chip reads.
    static func arrangement(_ song: Song) -> String? {
        let parts = song.chart.sections.map { section -> String in
            let label = (section.label ?? section.repeatOf ?? "").lowercased()
            let number = label.filter(\.isNumber)
            let letters =
                label.hasPrefix("chorus")
                ? "C"
                : label.hasPrefix("bridge")
                    ? "B"
                    : label.hasPrefix("verse")
                        ? "V"
                        : label.hasPrefix("pre")
                            ? "PC"
                            : label.hasPrefix("intro")
                                ? "In"
                                : label.hasPrefix("outro") || label.hasPrefix("ending")
                                    ? "Out"
                                    : label.hasPrefix("tag")
                                        ? "Tag" : label.hasPrefix("inter") ? "Int" : label.isEmpty ? "S" : String(label.prefix(1)).uppercased()
            return letters + number
        }
        return parts.isEmpty ? nil : parts.prefix(8).joined(separator: " ") + (parts.count > 8 ? " …" : "")
    }

    // MARK: Publish

    /// What a published setlist says, a whole sentence for each kind of group.
    private var publishedText: String {
        if store.words.isBand {
            return store.isSynced
                ? String(localized: "Published to your band. Your band sees these songs on Next gig.")
                : String(localized: "Published on this \(plDeviceName). Your band is told once you create or join a band.")
        }
        return store.isSynced
            ? String(localized: "Published to your church. Your team sees these songs on This Sunday.")
            : String(localized: "Published on this \(plDeviceName). Your team is told once you create or join a church.")
    }

    @ViewBuilder private var publishBlock: some View {
        let emptied = lineup.entries.isEmpty ? store.emptiedSetlistText(service.lineup) : nil
        if service.lineup.isPublishing {
            PLCard(variant: .tint, padding: PLSpace.s5) {
                HStack(alignment: .top, spacing: 12) {
                    PLIcon(name: "megaphone", size: 20, color: PLColor.accent)
                    Text(
                        emptied
                            ?? (store.words.isBand
                                ? String(localized: "Publishing. Your band sees these songs once your band has them.")
                                : String(localized: "Publishing. Your team sees these songs once your church has them."))
                    )
                    .plText(.subhead, color: PLColor.accentSoftText)
                }
            }
            .accessibilityElement(children: .combine)
        } else if service.lineup == .published {
            PLCard(variant: .tint, padding: PLSpace.s5) {
                HStack(alignment: .top, spacing: 12) {
                    PLIcon(name: "check", size: 20, color: PLColor.accent)
                    Text(emptied ?? publishedText)
                        .plText(.subhead, color: PLColor.accentSoftText)
                }
            }
            .accessibilityElement(children: .combine)
        } else if service.lineup == .editWaiting {
            // The server tells people about the first publish only, so this button does not promise a notice.
            VStack(spacing: PLSpace.s3) {
                PLButton(title: "Publish changes", size: .lg, icon: "megaphone", full: true, action: publishChanges)
                Text(
                    emptied
                        ?? (store.words.isBand
                            ? String(localized: "Edited. Your band still sees the earlier setlist until you publish. Publishing sends no new notice.")
                            : String(localized: "Edited. Your team still sees the earlier setlist until you publish. Publishing sends no new notice."))
                )
                .plText(.caption, color: PLColor.textSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: PLSpace.s3) {
                PLButton(
                    title: store.words.isBand ? String(localized: "Publish and notify the band") : String(localized: "Publish and notify the team"),
                    size: .lg, icon: "megaphone", full: true, action: publish
                ).disabled(lineup.entries.isEmpty)
                Text("Saved on this \(plDeviceName) as a draft until you publish.").plText(.caption, color: PLColor.textSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
    }
}

/// Add from library: every song not yet in the lineup, searchable and shown by library and by tag (PLS-330, such as Communion when planning one);
/// a tap adds it at the end. A song of the leader's own is listed until the group has its copy, which is then listed in its place (PLS-517).
private struct AddToLineupSheet: View {
    /// The ids already in the setlist, which it does not offer again.
    let besides: Set<String>
    var lastUsed: [String: LastUsed] = [:]
    @Binding var source: String?
    var onClose: () -> Void
    var onPick: (Song) -> Void

    var body: some View {
        PLSheetContent(title: "Add from library", onClose: onClose) {
            SongPickerList(
                scope: .setlist(besides: besides), source: $source, signpost: "AddSearch",
                nothingToOffer: "Every song in the library is already in the setlist."
            ) { song, library in
                PLSongRow(
                    title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time, combined: song.combined,
                    lastUsed: lastUsed[song.id].map(LastUsedText.badge), lastUsedRecent: lastUsed[song.id]?.recent ?? false, library: library
                ) { onPick(song) }
                .accessibilityIdentifier("add-\(song.id)")
            }
        }
        .onAppear { SheetTiming.drawn("AddFromLibraryOpen") }
    }
}

/// One lineup song's settings for this Sunday: key, tempo, time and a note. The song in the library keeps its own.
private struct LineupSongSheet: View {
    let entry: LineupEntry
    let song: Song
    /// The date the sheet was opened for. The page under it can turn to another one, as the next date's page does once that date is gone.
    let date: String
    /// Who leads the singing on the date: their saved key for the song comes first and is marked (PLS-328).
    var lead: String?
    var onClose: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var heightClass
    @Drafted private var key: String
    @Drafted private var bpm: Int
    @Drafted private var time: String
    @Drafted private var note: String
    @Drafted private var links: [ReferenceLink]
    @Drafted("newLink") private var newLink = ""
    @State private var linkRejected = false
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

    init(entry: LineupEntry, song: Song, date: String, lead: String?, onClose: @escaping () -> Void) {
        self.entry = entry
        self.song = song
        self.date = date
        self.lead = lead
        self.onClose = onClose
        _key = Drafted(wrappedValue: entry.key.map { KeyNames.inMode($0, of: song.key) } ?? song.key, "key")
        _bpm = Drafted(wrappedValue: entry.bpm ?? song.bpm, "bpm")
        _time = Drafted(wrappedValue: entry.time ?? song.time, "time")
        _note = Drafted(wrappedValue: entry.note ?? "", "note")
        _links = Drafted(wrappedValue: ReferenceLink.links(entry.links), "links")
    }

    /// Adds what is in the link field, if it is a Spotify, Apple Music or YouTube link; anything else is refused with a message.
    private func addLink() {
        let text = newLink.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard let link = ReferenceLink.parse(text) else {
            linkRejected = true
            return
        }
        linkRejected = false
        if !links.contains(link) { links.append(link) }
        newLink = ""
    }

    private var referenceLinks: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text("Reference links").plText(.footnote, color: PLColor.textSecondary)
            ForEach(links) { link in
                HStack(spacing: PLSpace.s3) {
                    PLIcon(name: link.service.icon, size: 16, color: PLColor.textSecondary).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(link.service.name).plText(.subhead)
                        Text(link.url.absoluteString).plText(.caption, color: PLColor.textSecondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    PLIconButton(icon: "x", size: 36, label: String(localized: "Remove \(link.service.name) link")) { links.removeAll { $0 == link } }
                }
            }
            PLTextField(label: "Add a link", placeholder: "Paste a Spotify, Apple Music or YouTube link", text: $newLink)
                .accessibilityIdentifier("lineup-link-field")
                .onSubmit { addLink() }
            if linkRejected {
                Text("Only Spotify, Apple Music and YouTube links work here.").plText(.footnote, color: PLColor.danger)
            }
            PLButton(title: "Add link", variant: .secondary, size: .sm, icon: "plus") { addLink() }
                .disabled(newLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("lineup-link-add")
        }
    }

    private var timeOptions: [String] {
        let base = SongEditorDraft.timeOptions
        return base.contains(song.time) ? base : [song.time] + base
    }

    /// Where the song stands on the date's setlist now; nil once it is off the setlist or out of the library, which leaves its row there unseen.
    private func place(in lineup: Lineup) -> Int? {
        let id = store.currentSongID(entry.songID)
        guard store.song(id) != nil else { return nil }
        return lineup.entries.firstIndex { store.currentSongID($0.songID) == id }
    }

    private var removed: String? {
        if let lock = store.dateLock(date) { return lock }
        return place(in: store.lineup(for: date)) == nil ? String(localized: "This song was removed, so this can't be saved.") : nil
    }

    var body: some View { GroupForm(store, removed: removed) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: saveInTitleRow ? "" : song.title, onClose: onClose, footerInTitleRow: saveInTitleRow) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    Text(group.words.isBand ? "Key this gig" : "Key this Sunday").plText(.footnote, color: PLColor.textSecondary)
                    PLKeyPicker(value: $key, original: song.key, recording: song.originalKey)
                }
                singerKeys
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    Text(group.words.isBand ? "Tempo this gig" : "Tempo this Sunday").plText(.footnote, color: PLColor.textSecondary)
                    let tempoRow = songsOwnCanMove ? AnyLayout(PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s3)) : AnyLayout(HStackLayout())
                    tempoRow {
                        PLStepper(
                            value: $bpm, unit: "BPM",
                            caption: bpm == song.bpm ? String(localized: "the song's own tempo") : String(localized: "the song's own is \(song.bpm)"),
                            range: 40...220
                        )
                        .frame(maxWidth: songsOwnCanMove ? .infinity : nil, alignment: .leading)
                        .accessibilityIdentifier("lineup-tempo")
                        if !songsOwnCanMove { Spacer(minLength: 0) }
                        if bpm != song.bpm {
                            PLButton(title: "Song's own", variant: .plain, size: .sm, icon: "rotate-ccw") { bpm = song.bpm }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    Text("Time").plText(.footnote, color: PLColor.textSecondary)
                    PLSegmentedControl(timeOptions, selection: $time)
                }
                PLTextField(
                    label: group.words.isBand ? "Note for this gig" : "Note for this Sunday", placeholder: "Start soft, build on verse 3.", text: $note,
                    multiline: true, rows: noteRows)
                referenceLinks
                if captionScrolls && !saveInTitleRow { caption }
            }
        } footer: {
            let saveButton = { size, full in self.saveButton(group, size: size, full: full) }
            if saveInTitleRow {
                // Save goes small beside the title. A title or a text size too large for the two on one line gives Save the title's place, with no word cut.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PLSpace.s4) {
                        Text(song.title).plText(.title3).fixedSize().accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        saveButton(.sm, false)
                    }
                    saveButton(.md, true).fixedSize(horizontal: false, vertical: true)
                }
            } else if !isPhone {
                ViewThatFits(in: .vertical) {
                    VStack(spacing: PLSpace.s3) {
                        saveButton(.md, true)
                        caption
                    }
                    .onAppear { captionOutOfPadFooter = false }
                    saveButton(.md, true).fixedSize(horizontal: false, vertical: true)
                        .onAppear { captionOutOfPadFooter = true }
                }
            } else {
                VStack(spacing: PLSpace.s3) {
                    saveButton(.md, true).fixedSize(horizontal: false, vertical: captionScrolls)
                    if !captionScrolls { caption }
                }
            }
        }
        .onKeyboardTop { keysUp = $0 != nil }
    }

    /// The song's saved singers' keys, each one tap from this Sunday's key; the one who leads the date first, marked Leads.
    @ViewBuilder private var singerKeys: some View {
        let saved = song.singerKeys
        if !saved.isEmpty {
            let leading = saved.filter { lead.map($0.isFor) ?? false }
            VStack(alignment: .leading, spacing: PLSpace.s3) {
                Text("Singers' keys").plText(.footnote, color: PLColor.textSecondary)
                PLFlowLayout(alignment: .center, spacing: PLSpace.s3) {
                    ForEach(leading + saved.filter { !leading.contains($0) }, id: \.name) { sung in
                        singerChoice(sung, name: sung.shortName(among: saved), leads: leading.contains(sung))
                    }
                }
            }
        }
    }

    private func singerChoice(_ sung: SingerKey, name: String, leads: Bool) -> some View {
        let on = KeyNames.inMode(key, of: song.key) == sung.key
        let ink = on ? PLColor.textOnAccent : leads ? PLColor.accentSoftText : PLColor.textPrimary
        return Button {
            key = sung.key
        } label: {
            HStack(spacing: 6) {
                PLIcon(name: "mic-vocal", size: 14, color: ink)
                PLFont.sansText("\(name): \(sung.key)", 600, 15, relativeTo: .subheadline, typeSize: typeSize).foregroundStyle(ink)
                if leads {
                    Text("Leads").font(PLFont.sans(600, 11, relativeTo: .caption)).textCase(.uppercase).tracking(0.4).foregroundStyle(ink)
                }
            }
            .padding(.horizontal, 14).frame(minHeight: PLLayout.hitMin)
            .background(on ? PLColor.accentFill : leads ? PLColor.accentSoft : PLColor.surfaceSunken, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(scale: PLLayout.pressScale, dims: false))
        .accessibilityLabel(leads ? Text("\(name), \(sung.key), leads this date") : Text(verbatim: "\(name), \(sung.key)"))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("singer-key-\(sung.name)")
    }

    private func saveButton(_ group: FormGroup, size: PLButtonSize, full: Bool) -> some View {
        PLButton(title: group.words.isBand ? "Save for this gig" : "Save for this Sunday", size: size, full: full) {
            var lineup = store.lineup(for: date)
            guard let place = place(in: lineup) else { return }
            var saved = lineup.entries[place]
            saved.key = KeyNames.inMode(key, of: song.key)
            saved.bpm = bpm
            saved.time = time
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.note = trimmed.isEmpty ? nil : trimmed
            if let pending = ReferenceLink.parse(newLink), !links.contains(pending) { links.append(pending) }
            saved.links = links.isEmpty ? nil : links.map(\.id)
            lineup.entries[place] = saved
            group.save(in: store) { store.saveLineup(lineup, for: date) }
            onClose()
        }
    }

    private var caption: some View {
        Text("\(song.title) in the library keeps its own key and \(song.bpm) BPM.").plText(.caption, color: PLColor.textSecondary)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}

/// The words of the last-used mark: "Last used Sun 8 Nov" on the row, "last used Sunday 8 November" for VoiceOver.
enum LastUsedText {
    static func badge(_ used: LastUsed) -> String { String(localized: "Last used \(used.service.shortDate)") }
    static func spoken(_ used: LastUsed) -> String { String(localized: "last used \(used.service.longDate)") }
}
