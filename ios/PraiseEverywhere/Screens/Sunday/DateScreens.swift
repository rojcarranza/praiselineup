import SwiftUI

/// A gig's or rehearsal's place and load-in time as small facts under its date (PRD 7.3 screens 26 and 28).
struct DateFacts: View {
    let service: Service

    var body: some View {
        PEFlowLayout(alignment: .center, spacing: 6) {
            PEBadge(text: service.kind.title, tone: .accent)
            if !service.place.isEmpty { PEBadge(text: service.place, icon: "map-pin") }
            if let loadIn = service.loadInTime { PEBadge(text: "Load-in \(loadIn)", icon: "truck") }
        }
    }
}

/// The leader's New date (screen 29) and the same form to edit a date: kind, start, load-in, place and the sets with their lengths, then
/// who plays which part. New date goes on to the setlist editor; an edit saves and closes.
struct DateFormSheet: View {
    /// nil plans a new date.
    var editing: Service?
    var onClose: () -> Void
    /// Called with the new date once it is saved, to open its page.
    var onPlanned: ((Service) -> Void)?

    @Environment(ChurchStore.self) private var store
    @State private var kind: DateKind
    @State private var start: Date
    @State private var hasLoadIn: Bool
    @State private var loadIn: Date
    @State private var place: String
    @State private var minutes: [Int]
    @State private var assignments: [String: String]

    init(editing: Service?, onClose: @escaping () -> Void, onPlanned: ((Service) -> Void)? = nil) {
        self.editing = editing
        self.onClose = onClose
        self.onPlanned = onPlanned
        let start = editing?.date ?? Self.nextEvening()
        _kind = State(initialValue: editing?.kind ?? .gig)
        _start = State(initialValue: start)
        _hasLoadIn = State(initialValue: editing?.loadIn != nil)
        _loadIn = State(initialValue: editing?.loadIn ?? start.addingTimeInterval(-90 * 60))
        _place = State(initialValue: editing?.place ?? "")
        _minutes = State(initialValue: editing.map { $0.sets.map(\.minutes) } ?? [45])
        _assignments = State(initialValue: editing?.assignments ?? [:])
    }

    /// The coming Friday at half past eight, which a gig usually is, in the current calendar.
    private static func nextEvening(now: Date = .now) -> Date {
        Calendar.current.nextDate(after: now, matching: DateComponents(hour: 20, minute: 30, weekday: 6), matchingPolicy: .nextTime) ?? now.addingTimeInterval(7 * 86400)
    }

    private var title: String { editing == nil ? "New date" : "Edit \(kind.title.lowercased())" }
    private var sets: [GigSet] {
        kind == .rehearsal && minutes.isEmpty ? [] : minutes.enumerated().map { i, m in
            GigSet(name: editing?.sets.indices.contains(i) == true ? editing!.sets[i].name : "Set \(i + 1)", minutes: m)
        }
    }

    var body: some View {
        PESheetContent(title: title, onClose: onClose) {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                PESegmentedControl(options: [PEOption(value: DateKind.gig, label: "Gig"), PEOption(value: DateKind.rehearsal, label: "Rehearsal")], selection: $kind)
                VStack(alignment: .leading, spacing: PESpace.s3) {
                    DatePicker("Starts", selection: $start, displayedComponents: [.date, .hourAndMinute]).tint(PEColor.accent)
                        .onChange(of: start) { old, new in loadIn = loadIn.addingTimeInterval(new.timeIntervalSince(old)) }
                    Toggle("Load-in time", isOn: $hasLoadIn).tint(PEColor.accent)
                    if hasLoadIn { DatePicker("Load-in", selection: $loadIn, displayedComponents: [.hourAndMinute]).tint(PEColor.accent) }
                }
                .font(PEFont.sans(500, 16, relativeTo: .body))
                PETextField(label: "Place", placeholder: "De Kroeg, Utrecht", text: $place)
                setsEditor
                VStack(alignment: .leading, spacing: PESpace.s3) {
                    Text("Who plays which part").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
                    PartsPicker(assignments: $assignments)
                }
            }
        } footer: {
            PEButton(title: editing == nil ? "Next: build the setlist" : "Save", full: true, action: save).accessibilityIdentifier("save-date")
        }
    }

    // MARK: Sets

    private var setsEditor: some View {
        VStack(alignment: .leading, spacing: PESpace.s3) {
            PEBesideOrUnder(spacing: PESpace.s4, underSpacing: PESpace.s3) {
                Text("Sets").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                PEStepper(value: Binding(get: { minutes.count }, set: resize), unit: minutes.count == 1 ? "set" : "sets", range: 0...6, size: 36)
                    .accessibilityIdentifier("sets-stepper")
            }
            ForEach(minutes.indices, id: \.self) { i in
                PEBesideOrUnder(spacing: PESpace.s4, underSpacing: PESpace.s2) {
                    Text("Set \(i + 1)").peText(.body).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: PESpace.s3) {
                        PEIconButton(icon: "minus", size: 32, label: "Shorten set \(i + 1) by 5 minutes") { minutes[i] = max(5, minutes[i] - 5) }
                        Text("\(minutes[i]) min").font(PEFont.sans(600, 16, relativeTo: .body)).monospacedDigit().frame(minWidth: 64)
                        PEIconButton(icon: "plus", size: 32, label: "Lengthen set \(i + 1) by 5 minutes") { minutes[i] = min(600, minutes[i] + 5) }
                    }
                }
                .accessibilityElement(children: .contain)
            }
            if minutes.isEmpty { Text("No sets: the whole date plays straight through.").peText(.footnote, color: PEColor.textSecondary) }
        }
    }

    private func resize(_ count: Int) {
        if count < minutes.count { minutes.removeLast(minutes.count - count) } else { minutes += Array(repeating: minutes.last ?? 45, count: count - minutes.count) }
    }

    private func save() {
        let at = start
        let load = hasLoadIn ? loadIn : nil
        if let editing {
            store.updateDate(editing.id, kind: kind, date: at, place: place, loadIn: load, sets: sets)
            if assignments != editing.assignments { store.assign(assignments, to: editing.id) }
            onClose()
        } else {
            let service = store.planDate(kind: kind, date: at, place: place, loadIn: load, sets: sets, assignments: assignments)
            onClose()
            onPlanned?(service)
        }
    }
}

/// One date of a band (screen 28): its kind, when and where, who plays which part, the setlist by set, and Start stage mode. A leader can
/// edit the date, edit the setlist and change the band's list of parts.
struct DatePageScreen: View {
    let serviceID: String
    @Environment(ChurchStore.self) private var store
    @Environment(\.startStage) private var startStage
    @State private var editing = false
    @State private var editingParts = false
    @State private var assigning = false

    private var service: Service? { store.service(serviceID) }

    var body: some View {
        ScrollView {
            if let service {
                VStack(alignment: .leading, spacing: PESpace.s6) {
                    Text(service.whenLine).peText(.overline, color: PEColor.accent)
                    DateFacts(service: service)
                    let songs = store.lineupSongs(for: service.id)
                    PEButton(title: "Start stage mode", size: .lg, icon: "play", full: true) { startStage(service.id) }.disabled(songs.isEmpty)
                        .accessibilityIdentifier("date-stage")
                    setlist(service)
                    parts(service)
                    notes
                }
                .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
            }
        }
        .peScreenBackground()
        .navigationTitle(service.map { $0.place.isEmpty ? $0.kind.title : $0.place } ?? "Date")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.isLeader, service != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editing = true }.accessibilityIdentifier("edit-date")
                }
            }
        }
        .peSheet(isPresented: $editing, detent: .large, takesTyping: true) {
            if let service { DateFormSheet(editing: service, onClose: { editing = false }) }
        }
        .peSheet(isPresented: $assigning, detent: .large) {
            if let service {
                AssignSheet(service: service, onClose: { assigning = false }) { store.assign($0, to: service.id); assigning = false }
            }
        }
        .peSheet(isPresented: $editingParts, detent: .large, takesTyping: true) { PartsListSheet(onClose: { editingParts = false }) }
    }

    private func setlist(_ service: Service) -> some View {
        let lineup = store.lineup(for: service.id)
        return VStack(alignment: .leading, spacing: PESpace.s4) {
            PEBesideOrUnder(spacing: PESpace.s4, underSpacing: PESpace.s2) {
                Text("Setlist").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                if store.isLeader {
                    NavigationLink { LineupEditorScreen(serviceID: service.id) } label: {
                        HStack(spacing: 4) {
                            PEIcon(name: "pencil", size: 14, color: PEColor.accent)
                            Text(lineup.entries.isEmpty ? "Build setlist" : "Edit setlist").font(PEFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PEColor.accent)
                        }
                        .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("edit-setlist")
                }
            }
            if lineup.entries.isEmpty {
                PECard { Text("No setlist yet.").peText(.subhead, color: PEColor.textSecondary) }
            }
            ForEach(0..<service.setCount, id: \.self) { set in
                let songs = lineup.entries(inSet: set, of: service.setCount).compactMap { store.lineupSong($0) }
                if !(songs.isEmpty && lineup.entries.isEmpty) {
                    VStack(alignment: .leading, spacing: 6) {
                        PESetHeader(set: service.sets.isEmpty ? nil : set + 1, name: service.sets.indices.contains(set) ? service.sets[set].name : nil, count: songs.count,
                                    planned: service.setMinutes(set), estimate: SundayScreen.minutes(of: songs))
                        PEListGroup(inset: false) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { i, song in
                                PESongRow(index: i + 1, title: song.title, artist: song.artist, keyName: song.key, tempo: song.bpm, time: song.time)
                            }
                        }
                    }
                }
            }
        }
    }

    private func parts(_ service: Service) -> some View {
        VStack(alignment: .leading, spacing: PESpace.s3) {
            PEBesideOrUnder(spacing: PESpace.s4, underSpacing: PESpace.s2) {
                Text("Who plays what").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                if store.isLeader {
                    HStack(spacing: PESpace.s3) {
                        PEButton(title: "Assign", variant: .secondary, size: .sm) { assigning = true }.accessibilityIdentifier("assign-parts")
                        PEButton(title: "Roles", variant: .plain, size: .sm) { editingParts = true }.accessibilityIdentifier("edit-parts")
                    }
                }
            }
            PECard(padding: 8) {
                VStack(spacing: 0) {
                    ForEach(store.parts, id: \.self) { part in RoleRow(role: part, person: service.member(for: part), me: store.me.name) }
                }
            }
        }
    }

    @ViewBuilder private var notes: some View {
        let lineup = store.lineup(for: store.state.currentServiceID(serviceID))
        let note = lineup.scriptNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !note.isEmpty {
            PECard(variant: .tint, padding: PESpace.s6) {
                HStack(alignment: .top, spacing: 12) {
                    PEIcon(name: "scroll-text", size: 20, color: PEColor.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notes").font(PEFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PEColor.accentSoftText)
                        Text(note).peText(.subhead)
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
    @Environment(ChurchStore.self) private var store
    @State private var parts: [String] = []
    @State private var newPart = ""

    var body: some View {
        PESheetContent(title: "Roles", onClose: onClose) {
            VStack(alignment: .leading, spacing: PESpace.s4) {
                Text(readOnly ? "These are the roles every date can be filled with." : "These roles show on every date. Dates keep a role's player when you remove it from the list.").peText(.subhead, color: PEColor.textSecondary)
                PEListGroup(inset: false) {
                    ForEach(parts, id: \.self) { part in
                        HStack(spacing: PESpace.s4) {
                            PEIcon(name: ServiceRole.icon(forPart: part), size: 16, color: PEColor.textSecondary)
                            Text(part).peText(.body).frame(maxWidth: .infinity, alignment: .leading)
                            if !readOnly { PEIconButton(icon: "x", size: 36, label: "Remove \(part)") { parts.removeAll { $0 == part } }.disabled(parts.count <= 1) }
                        }
                        .padding(.horizontal, PESpace.s5).padding(.vertical, PESpace.s2).frame(minHeight: PELayout.rowHeight)
                    }
                }
                if !readOnly {
                    PEBesideOrUnder(spacing: PESpace.s4, underSpacing: PESpace.s3) {
                        PETextField(placeholder: store.words.isBand ? "Add a role, such as Sax" : "Add a role, such as Devotion", text: $newPart)
                        PEButton(title: "Add", variant: .tinted, size: .sm, icon: "plus", action: add).disabled(!canAdd)
                    }
                }
            }
        } footer: {
            if readOnly {
                PEButton(title: "Done", variant: .secondary, full: true, action: onClose)
            } else {
                PEButton(title: "Save roles", full: true) { store.setParts(parts); onClose() }.accessibilityIdentifier("save-parts")
            }
        }
        .onAppear { parts = store.parts }
    }

    private var trimmed: String { newPart.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool { !trimmed.isEmpty && trimmed.count <= 40 && parts.count < ChurchStore.maxRoles && !parts.contains { $0.lowercased() == trimmed.lowercased() } }
    private func add() { parts.append(trimmed); newPart = "" }
}

/// Starts stage mode for a date, from wherever its page is open: nil is this Sunday's, a service id is that date's.
struct StartStageAction: Sendable {
    var run: @MainActor @Sendable (String?) -> Void
    @MainActor func callAsFunction(_ serviceID: String?) { run(serviceID) }
}

private struct StartStageKey: EnvironmentKey { static let defaultValue = StartStageAction { _ in } }

extension EnvironmentValues {
    var startStage: StartStageAction {
        get { self[StartStageKey.self] }
        set { self[StartStageKey.self] = newValue }
    }
}
