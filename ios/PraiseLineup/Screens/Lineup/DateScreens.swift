import Domain
import SwiftUI

/// A gig's or rehearsal's place as a small fact under its date (PRD 7.3 screens 26 and 28).
struct DateFacts: View {
    let service: GroupDate
    /// A date before today, as its read-only page shows it.
    var passed = false

    var body: some View {
        PLFlowLayout(alignment: .center, spacing: 6) {
            PLBadge(text: service.kind.title, tone: .accent)
            if passed { PLBadge(text: "Passed", icon: "check") }
            if !service.place.isEmpty { PLBadge(text: service.place, icon: "map-pin") }
        }
    }
}

extension Store {
    /// Why nothing can be saved to a date any more; nil while it is there.
    func dateLock(_ id: String) -> String? {
        if case .gone = lookup(id) { String(localized: "This date was removed, so this can't be saved.") } else { nil }
    }
}

/// The leader's New date (screen 29) and the same form to edit a date: kind, start, place and the sets with their lengths, then
/// who plays which part. New date goes on to the setlist editor; an edit saves and closes.
struct DateFormSheet: View {
    /// nil plans a new date.
    var editing: GroupDate?
    var onClose: () -> Void
    /// Called with the new date once it is saved, to open its page.
    var onPlanned: ((GroupDate) -> Void)?

    @Environment(Store.self) private var store
    @Drafted private var kind: DateKind
    @Drafted private var start: Date
    @Drafted private var place: String
    @Drafted private var minutes: [Int]
    @Drafted private var assignments: [String: PersonKey]

    init(editing: GroupDate?, onClose: @escaping () -> Void, onPlanned: ((GroupDate) -> Void)? = nil) {
        self.editing = editing
        self.onClose = onClose
        self.onPlanned = onPlanned
        let start = editing?.date ?? Self.nextEvening()
        _kind = Drafted(wrappedValue: editing?.kind ?? .gig, "kind")
        _start = Drafted(wrappedValue: start, "start")
        _place = Drafted(wrappedValue: editing?.place ?? "", "place")
        _minutes = Drafted(wrappedValue: editing.map { $0.sets.map(\.minutes) } ?? [45], "minutes")
        _assignments = Drafted(wrappedValue: editing?.assignments ?? [:], "assignments")
    }

    /// The coming Friday at half past eight, which a gig usually is, in the current calendar.
    private static func nextEvening(now: Date = PLClock.now) -> Date {
        Calendar.current.nextDate(after: now, matching: DateComponents(hour: 20, minute: 30, weekday: 6), matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(7 * 86400)
    }

    /// The form's kind as the group's dates take it: a church's date is always a service.
    private func shownKind(in group: FormGroup) -> DateKind { kind.resolved(in: group.words.kind) }

    private func title(_ shownKind: DateKind) -> String {
        if editing == nil { return String(localized: "New date") }
        return switch shownKind {
        case .service: String(localized: "Edit service")
        case .gig: String(localized: "Edit gig")
        case .rehearsal: String(localized: "Edit rehearsal")
        }
    }
    private func sets(_ shownKind: DateKind) -> [GigSet] {
        !shownKind.takesSets || (shownKind == .rehearsal && minutes.isEmpty)
            ? []
            : minutes.enumerated().map { i, m in
                GigSet(name: editing?.sets.indices.contains(i) == true ? editing!.sets[i].name : "Set \(i + 1)", minutes: m)
            }
    }

    var body: some View { GroupForm(store, removed: editing.flatMap { store.dateLock($0.id) }) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        let kinds = DateKind.allowed(in: group.words.kind)
        let shownKind = shownKind(in: group)
        return PLSheetContent(title: title(shownKind), onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                if kinds.count > 1 {
                    PLSegmentedControl(
                        options: kinds.map { PLOption(value: $0, label: $0.title) },
                        selection: Binding(get: { shownKind }, set: { kind = $0 }))
                }
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    DatePicker("Starts", selection: $start, displayedComponents: [.date, .hourAndMinute]).tint(PLColor.accent)
                }
                .font(PLFont.sans(500, 16, relativeTo: .body))
                PLTextField(label: "Place", placeholder: "De Kroeg, Utrecht", text: $place)
                if shownKind.takesSets { setsEditor }
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    Text("Who plays which part").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    PartsPicker(assignments: $assignments, date: start)
                }
            }
        } footer: {
            PLButton(title: editing == nil ? "Next: build the setlist" : "Save", full: true) { save(to: group) }.accessibilityIdentifier("save-date")
        }
    }

    // MARK: Sets

    private var setsEditor: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s3) {
                Text("Sets").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary).frame(
                    maxWidth: .infinity, alignment: .leading)
                PLStepper(value: Binding(get: { minutes.count }, set: resize), unit: minutes.count == 1 ? "set" : "sets", range: 0...6, size: 36)
                    .accessibilityIdentifier("sets-stepper")
            }
            ForEach(minutes.indices, id: \.self) { i in
                PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s2) {
                    Text("Set \(i + 1)").plText(.body).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: PLSpace.s3) {
                        PLIconButton(icon: "minus", size: 32, label: String(localized: "Shorten set \(i + 1) by 5 minutes")) {
                            minutes[i] = max(5, minutes[i] - 5)
                        }
                        Text("\(minutes[i]) min").font(PLFont.sans(600, 16, relativeTo: .body)).monospacedDigit().frame(minWidth: 64)
                        PLIconButton(icon: "plus", size: 32, label: String(localized: "Lengthen set \(i + 1) by 5 minutes")) {
                            minutes[i] = min(600, minutes[i] + 5)
                        }
                    }
                }
                .accessibilityElement(children: .contain)
            }
            if minutes.isEmpty { Text("No sets: the whole date plays straight through.").plText(.footnote, color: PLColor.textSecondary) }
        }
    }

    private func resize(_ count: Int) {
        if count < minutes.count {
            minutes.removeLast(minutes.count - count)
        } else {
            minutes += Array(repeating: minutes.last ?? 45, count: count - minutes.count)
        }
    }

    private func save(to group: FormGroup) {
        let at = start
        let kind = shownKind(in: group)
        let sets = sets(kind)
        if let editing {
            group.save(in: store) {
                store.updateDate(editing.id, kind: kind, date: at, place: place, sets: sets)
                if assignments != editing.assignments { store.assign(assignments, to: editing.id) }
                onClose()
            }
        } else if let service = group.save(in: store, { store.planDate(kind: kind, date: at, place: place, sets: sets, assignments: assignments) }) {
            onClose()
            onPlanned?(service)
        }
    }
}

/// One date of a band (screen 28): its kind, when and where, who plays which part, the setlist by set, and Start stage mode. A leader can
/// edit the date, edit the setlist and change the band's list of parts.
struct DatePageScreen: View {
    let serviceID: String
    @Environment(Store.self) private var store
    @Environment(\.startStage) private var startStage
    @Environment(\.openDateSong) private var openDateSong
    @Environment(\.openLineupPage) private var openLineupPage
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var editingParts = false
    @State private var assigning = false
    /// The date a leader asked to remove, held for the one confirmation. Open on a coming and on a passed date alike.
    @State private var confirmingRemove: GroupDate?
    /// The setlist editor, pushed over the page in its own column: on iPad it keeps the chart's column beside the page.
    @State private var editingSetlist = false
    /// The song a tap on the setlist opened for practice, pushed over the page on the Groups tab, whose stack is its own.
    @State private var openedSong: String?

    private var service: GroupDate? { store.service(serviceID) ?? past }
    /// A date before today: its page only shows the setlist, who played what and the notes, with no way to edit or assign. Stage mode on it is practice, played alone.
    private var past: GroupDate? { if case .ended(let service) = store.lookup(serviceID) { service } else { nil } }
    private var isPast: Bool { past != nil }

    var body: some View {
        ScrollView {
            if let service {
                VStack(alignment: .leading, spacing: PLSpace.s6) {
                    Text(service.whenLine).plText(.overline, color: PLColor.accent)
                    DateFacts(service: service, passed: isPast)
                    NotSentDate(dateID: service.id) { dismiss() }
                    let songs = store.lineupSongs(for: service.id)
                    if isPast {
                        // A passed date plays alone, as practice: no leader to follow and no page turns shared.
                        PLButton(title: "Practise in stage mode", variant: .tinted, size: .lg, icon: "play", full: true) { startStage(service.id) }.disabled(
                            songs.isEmpty
                        )
                        .accessibilityIdentifier("date-practise")
                    } else {
                        PLButton(title: "Start stage mode", size: .lg, icon: "play", full: true) { startStage(service.id) }.disabled(songs.isEmpty)
                            .accessibilityIdentifier("date-stage")
                    }
                    setlist(service)
                    if !isPast { SetlistPlaylistButton(serviceID: service.id) }
                    parts(service)
                    notes
                    if store.isLeader {
                        PLButton(title: store.words.removeThis(service.kind), variant: .destructive, icon: "trash", full: true) { confirmingRemove = service }
                            .accessibilityIdentifier("remove-service")
                            .removeServiceDialog(service: $confirmingRemove) { service in
                                store.removeService(service.id)
                                dismiss()
                            }
                    }
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
            } else {
                switch store.lookup(serviceID) {
                case .gone:
                    PLCard { Text("This date was removed.").plText(.subhead, color: PLColor.textSecondary) }
                        .padding(.horizontal, PLLayout.screenMargin).accessibilityIdentifier("date-removed")
                default:
                    // A date of a group opened just now: the group's own rows arrive from the server a moment later.
                    PendingPageCard(words: "Loading this date…", id: "date-loading")
                }
            }
        }
        .plScreenBackground()
        .navigationTitle(service.map { $0.place.isEmpty ? $0.kind.title : $0.place } ?? String(localized: "Date"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.isLeader, service != nil, !isPast {
                ToolbarItem(placement: .topBarTrailing) {
                    PLButton(title: "Edit", variant: .secondary, size: .sm, icon: "pencil") { editing = true }
                        .fixedSize().accessibilityIdentifier("edit-date")
                }
                // The leader's Edit pill, as on the Schedule's dates. In the bar's glass capsule the audit's contrast check reads its word on the glass's gradient and fails it.
                .sharedBackgroundVisibility(.hidden)
            }
        }
        // Each date's song opens as that date's lineup plays it.
        .navigationDestination(item: $openedSong) { SongScreen(songID: $0, setlist: .date(serviceID)) }
        .plPush(isPresented: $editingSetlist) { LineupEditorScreen(subject: .date(serviceID)) }
        .plForm(isPresented: $editing, draft: store.draftKey(.date(serviceID)), detent: .large, takesTyping: true) { close in
            if let service { DateFormSheet(editing: service, onClose: close) }
        }
        .plForm(isPresented: $assigning, draft: store.draftKey(.roles(date: serviceID)), detent: .large) { close in
            if let service {
                AssignSheet(service: service, onClose: close) {
                    store.assign($0, to: service.id)
                    close()
                }
            }
        }
        .plForm(isPresented: $editingParts, draft: store.draftKey(.form("roles")), detent: .large, takesTyping: true) { PartsListSheet(onClose: $0) }
    }

    private func setlist(_ service: GroupDate) -> some View {
        let lineup = store.lineup(for: service.id)
        let sets = (0..<service.setCount).map { lineup.entries(inSet: $0, of: service.setCount).compactMap { store.lineupSong($0) } }
        // A setlist with no named sets says its count and length in the section's own label, as This Sunday's "Setlist · 5 songs" does,
        // and its songs sit under it as the parts card sits under "Who plays what". A set header there would say "Setlist" a second time (issue #950).
        let plain = service.sets.isEmpty && !lineup.entries.isEmpty
        let emptied = isPast ? nil : store.emptiedSetlistText(on: service)
        let builds = lineup.entries.isEmpty && emptied == nil
        let heading =
            plain
            ? [String(localized: "Setlist"), PLSetHeader.detail(count: sets[0].count, planned: nil, estimate: NextDateScreen.minutes(of: sets[0]))].joined(
                separator: " · ")
            : String(localized: "Setlist")
        return VStack(alignment: .leading, spacing: plain ? PLSpace.s3 : PLSpace.s4) {
            PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s2) {
                Text(verbatim: heading).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary).frame(
                    maxWidth: .infinity, alignment: .leading
                )
                .accessibilityAddTraits(.isHeader)
                if store.isLeader, !isPast {
                    Button {
                        editingSetlist = true
                    } label: {
                        HStack(spacing: 4) {
                            PLIcon(name: "pencil", size: 14, color: PLColor.accent)
                            Text(builds ? "Build setlist" : "Edit setlist").font(PLFont.sans(600, 14, relativeTo: .subheadline))
                                .foregroundStyle(PLColor.accent)
                        }
                        .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("edit-setlist")
                }
            }
            if lineup.entries.isEmpty {
                PLCard { Text(emptied ?? String(localized: "No setlist yet.")).plText(.subhead, color: PLColor.textSecondary) }
            }
            ForEach(sets.indices, id: \.self) { set in
                let songs = sets[set]
                if !(songs.isEmpty && lineup.entries.isEmpty) {
                    VStack(alignment: .leading, spacing: 6) {
                        if !plain {
                            PLSetHeader(
                                set: set + 1, name: service.setName(set), count: songs.count, planned: service.setMinutes(set),
                                estimate: NextDateScreen.minutes(of: songs))
                        }
                        PLListGroup(inset: false) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { i, song in
                                PLSongRow(index: i + 1, title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time) {
                                    open(song.id, on: service)
                                }.progress(store.shownProgress(song.id))
                                    // The tint keeps the grey artist line at AA, as This Sunday's open song does. Its shape is named: a plain
                                    // `background(_:)` here drew in the card's rounded shape, leaving the card's white in each corner of the row (iOS 27).
                                    .background(isOpenBeside(song.id, on: service) ? PLColor.surfaceTint : .clear, in: Rectangle())
                                    .accessibilityIdentifier("song-\(song.id)")
                            }
                        }
                    }
                }
            }
        }
    }

    /// iPad's Sunday columns open the song in the chart's column beside the page, asking first when the chart there holds unsaved work;
    /// elsewhere the chart is pushed over the page.
    private func open(_ songID: String, on service: GroupDate) {
        if let openDateSong {
            openDateSong.open(songID, service.id)
        } else if let openLineupPage {
            openLineupPage(.song(songID, from: .date(service.id)))
        } else {
            openedSong = songID
        }
    }

    /// The song is the one open in the chart's column beside the page, from this date's setlist.
    private func isOpenBeside(_ songID: String, on service: GroupDate) -> Bool {
        guard let shown = openDateSong?.shown, store.currentSongID(shown.songID) == songID else { return false }
        switch shown.setlist {
        case .nextDate: return service.id == store.nextDate.id
        case .date(let id): return store.currentServiceID(id) == service.id
        }
    }

    private func parts(_ service: GroupDate) -> some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s2) {
                Text("Who plays what").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary).frame(
                    maxWidth: .infinity, alignment: .leading)
                if store.isLeader, !isPast {
                    HStack(spacing: PLSpace.s3) {
                        PLButton(title: "Assign", variant: .secondary, size: .sm) { assigning = true }.accessibilityIdentifier("assign-parts")
                        PLButton(title: "Roles", variant: .plain, size: .sm) { editingParts = true }.accessibilityIdentifier("edit-parts")
                    }
                }
            }
            PLCard(padding: 8) {
                VStack(spacing: 0) {
                    let rota = store.rota(for: service)
                    ForEach(store.parts, id: \.self) { part in
                        RoleRow(role: part, date: service.date, person: service.member(for: part), standing: rota.standing(ofPart: part))
                    }
                }
            }
        }
    }

    @ViewBuilder private var notes: some View {
        let lineup = store.lineup(for: store.currentServiceID(serviceID))
        let note = lineup.scriptNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !note.isEmpty {
            PLCard(variant: .tint, padding: PLSpace.s6) {
                HStack(alignment: .top, spacing: 12) {
                    PLIcon(name: "scroll-text", size: 20, color: PLColor.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notes").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.accentSoftText)
                        Text(note).plText(.subhead)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The leader's list of parts for the whole group (PRD M: "each group has its own list of parts"): rename, remove, add, up to twenty.
struct PartsListSheet: View {
    var readOnly = false
    var onClose: () -> Void
    @Environment(Store.self) private var store
    @Drafted("parts") private var parts: [String] = []
    @Drafted("newPart") private var newPart = ""

    var body: some View { GroupForm(store) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: "Roles", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text(
                    readOnly
                        ? "These are the roles every date can be filled with."
                        : "These roles show on every date. Dates keep a role's player when you remove it from the list."
                ).plText(.subhead, color: PLColor.textSecondary)
                PLListGroup(inset: false) {
                    ForEach(parts, id: \.self) { part in
                        HStack(spacing: PLSpace.s4) {
                            PLIcon(name: DateRole.icon(forPart: part), size: 16, color: PLColor.textSecondary)
                            Text(plLocalizedString(part)).plText(.body).frame(maxWidth: .infinity, alignment: .leading)
                            if !readOnly {
                                PLIconButton(icon: "x", size: 36, label: String(localized: "Remove \(plLocalizedString(part))")) {
                                    parts.removeAll { $0 == part }
                                }.disabled(parts.count <= 1)
                            }
                        }
                        .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s2).frame(minHeight: PLLayout.rowHeight)
                    }
                }
                if !readOnly {
                    PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s3) {
                        PLTextField(placeholder: group.words.isBand ? "Add a role, such as Sax" : "Add a role, such as Devotion", text: $newPart)
                        PLButton(title: "Add", variant: .tinted, size: .sm, icon: "plus", action: add).disabled(!canAdd)
                    }
                }
            }
        } footer: {
            if readOnly {
                PLButton(title: "Done", variant: .secondary, full: true, action: onClose)
            } else {
                PLButton(title: "Save roles", full: true) {
                    group.save(in: store) { store.setParts(parts) }
                    onClose()
                }.accessibilityIdentifier("save-parts")
            }
        }
        .onAppear { _parts.open(store.parts) }
    }

    private var trimmed: String { newPart.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool {
        !trimmed.isEmpty && trimmed.count <= 40 && parts.count < Store.maxRoles && !parts.contains { $0.lowercased() == trimmed.lowercased() }
    }
    private func add() {
        parts.append(trimmed)
        newPart = ""
    }
}

/// Starts stage mode for a date, from wherever its page is open: nil is this Sunday's, a service id is that date's.
struct StartStageAction: Sendable {
    var run: @MainActor @Sendable (String?) -> Void
    @MainActor func callAsFunction(_ serviceID: String?) { run(serviceID) }
}

/// Where a date page's songs open on iPad's Sunday columns: in the chart's column beside the page, as This Sunday's songs do. Elsewhere there
/// is none, and the page pushes the chart over itself.
struct DateSongOpener: Sendable {
    /// The song the chart's column shows and the setlist it was opened from, so the page lights its row.
    var shown: (songID: String, setlist: SongScreen.Setlist)?
    var open: @MainActor @Sendable (_ songID: String, _ dateID: String) -> Void
}

private struct StartStageKey: EnvironmentKey { static let defaultValue = StartStageAction { _ in } }
private struct OpenDateSongKey: EnvironmentKey { static let defaultValue: DateSongOpener? = nil }

extension EnvironmentValues {
    var startStage: StartStageAction {
        get { self[StartStageKey.self] }
        set { self[StartStageKey.self] = newValue }
    }

    var openDateSong: DateSongOpener? {
        get { self[OpenDateSongKey.self] }
        set { self[OpenDateSongKey.self] = newValue }
    }
}
