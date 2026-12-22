import SwiftUI

/// The schedule (design ScheduleView) on its own screen from This Sunday; the Team tab's Schedule segment shows the same list.
struct ScheduleScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLGroupTitleLine()
                ScheduleList(opensDatesByRoute: true)
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Schedule")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Each Sunday with its time, lineup state and open seats, who plays what, and for the leader an Edit button into the
/// assign sheet and Add service. A member sees "You're on" and a way to tell the leader.
struct ScheduleList: View {
    /// Whether a date's card opens its page through `SundayRoute.date`, as the stacks that show `ScheduleScreen` take it.
    var opensDatesByRoute = false
    @Environment(ChurchStore.self) private var store
    @State private var editing: Service?
    @State private var removing: Service?
    @State private var cantMakeIt: Service?
    @State private var planning = false
    @State private var markingAway = false
    /// The dates shown whole, by the ids they were opened with (read through `currentServiceID`). Until the leader or a member opens or folds one, only the next date is (PLS-82).
    @State private var opened: Set<String>?
    /// The date just planned, whose setlist the leader builds next.
    @State private var planned: Service?
    /// The date page opened from a date's card or from the Earlier list, and whether "All earlier dates" is open.
    @State private var openedDate: String?
    @State private var showingEarlier = false
    /// The church event whose page is open, and whether the New church event sheet is.
    @State private var openEvent: String?
    @State private var addingEvent = false

    var body: some View {
        listBody.onAppear { store.noteScheduleOpened() }
    }

    @ViewBuilder private var listBody: some View {
        let services = store.services
        let mineCount = services.filter { !store.myRoles(in: $0).isEmpty }.count
        VStack(spacing: PLSpace.s5) {
            // Add service goes under the month where they do not fit on one line, since beside it a word broke to share the width (PREB-54).
            PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s3) {
                Text(
                    store.words.isBand
                        ? String(localized: "\(services.count) dates · you play on \(mineCount)")
                        : String(localized: "You serve \(mineCount) of \(services.count)")
                )
                .font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if store.isLeader, store.words.isBand {
                    PLButton(title: "Plan a gig", variant: .tinted, size: .sm, icon: "plus") { planning = true }.accessibilityIdentifier("plan-a-gig")
                } else if store.isLeader {
                    PLButton(title: "Add service", variant: .tinted, size: .sm, icon: "plus") { store.addService() }
                }
            }
            .padding(.horizontal, 4)
            AwayDatesRow { markingAway = true }
            if store.canEditEvents {
                PLButton(title: "New church event", variant: .tinted, size: .sm, icon: "plus") { addingEvent = true }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).accessibilityIdentifier("new-church-event")
            }
            if store.words.isBand && !store.hasPlannedDate {
                PLCard {
                    VStack(alignment: .leading, spacing: PLSpace.s3) {
                        Text("Nothing planned").plText(.headline)
                        Text(store.isLeader ? "Plan a gig or a rehearsal and the band sees it here." : "Your leader hasn't planned a gig or a rehearsal yet.")
                            .plText(.subhead, color: PLColor.textSecondary)
                    }
                }
            } else {
                // A date opened before its first save was answered keeps its card when the server's id takes its place.
                let openIDs = opened.map(store.currentServiceIDs) ?? Set(services.first.map { [$0.id] } ?? [])
                let items = services.map(ScheduleItem.service) + store.comingChurchEvents().map(ScheduleItem.event)
                PLList(style: .plain(spacing: PLSpace.s5), items: monthGroups(items)) { group in
                    VStack(alignment: .leading, spacing: PLSpace.s3) {
                        // The month keeps 14 points above its first date, 8 more than the dates keep between them. At 6, an open date's
                        // card shadow reached into the heading, and on the iPad the audit's contrast check failed it in any colour (PLS-167).
                        Text(group.title).plText(.overline, color: PLColor.textSecondary).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
                            .padding(.bottom, PLSpace.s4)
                        ForEach(group.items) { item in
                            switch item {
                            case .event(let event):
                                ChurchEventRow(event: event) { openEvent = event.id }
                            case .service(let service):
                                let toggle = {
                                    withAnimation(PLMotion.easeOutFast) {
                                        var ids = openIDs
                                        if !ids.insert(service.id).inserted { ids.remove(service.id) }
                                        opened = ids
                                    }
                                }
                                if openIDs.contains(service.id) {
                                    ServiceCard(
                                        service: service, onEdit: { editing = service }, onRemove: { removing = service },
                                        onCantMakeIt: { cantMakeIt = service }, onFold: toggle, onOpen: opensDatesByRoute ? nil : { openedDate = service.id })
                                } else {
                                    ServiceRow(service: service, onOpen: toggle, onEdit: { editing = service }, onRemove: { removing = service })
                                }
                            }
                        }
                    }
                }
            }
            // A person in one group has no Lineup page, so the Earlier list ends their Schedule.
            if store.isSynced, !store.hasSeveralGroups, store.account?.church != nil {
                EarlierDatesBlock(onOpen: { openedDate = $0.date.id }, onAll: { showingEarlier = true })
            }
        }
        .navigationDestination(item: $openedDate) { DatePageScreen(serviceID: $0) }
        .navigationDestination(item: $openEvent) { ChurchEventScreen(eventID: $0) }
        .plSheet(isPresented: $addingEvent, detent: .large, takesTyping: true) { ChurchEventFormSheet(editing: nil, onClose: { addingEvent = false }) }
        .navigationDestination(isPresented: $showingEarlier) { EarlierDatesScreen() }
        .plSheet(isPresented: $planning, detent: .large, takesTyping: true) {
            DateFormSheet(editing: nil, onClose: { planning = false }, onPlanned: { planned = $0 })
        }
        .navigationDestination(item: $planned) { LineupEditorScreen(serviceID: $0.id) }
        .plSheet(isPresented: $markingAway, detent: .large) { AwayDatesSheet(onClose: { markingAway = false }) }
        .plSheet(item: $editing, detent: .large, smokeItems: Array(store.services.prefix(1))) { service in
            AssignSheet(
                service: service, onClose: { editing = nil },
                onRemove: {
                    store.removeService(service.id)
                    editing = nil
                }
            ) { assignments in
                store.assign(assignments, to: service.id)
                editing = nil
            }
        }
        .removeServiceDialog(service: $removing)
        .alert("Can't make it?", isPresented: Binding(get: { cantMakeIt != nil }, set: { if !$0 { cantMakeIt = nil } }), presenting: cantMakeIt) { service in
            let leader = store.leaderToTell(about: service)
            if !store.isSynced {
                Button("OK") {}
            } else if store.cantMake(service) {
                Button("I can make it") { store.setCantMake(false, for: service) }
                Button("Cancel", role: .cancel) {}
            } else {
                Button("Tell \(leader)") { store.setCantMake(true, for: service) }
                Button("Cancel", role: .cancel) {}
            }
        } message: { service in
            let leader = store.leaderToTell(about: service)
            if !store.isSynced {
                Text("This is a sample church, so no one is told.")
            } else if store.cantMake(service) {
                Text("You told \(leader) you can't make \(service.longDate). Can you make it after all?")
            } else {
                Text("\(leader) will see your name on the Schedule and get a note that someone can't make \(service.longDate).")
            }
        }
    }
}

/// The dates under one month heading, in order. The year joins the heading when it is not this year's.
private struct MonthGroup: Identifiable {
    let id: String
    let title: String
    let items: [ScheduleItem]
}

/// What the schedule lists: a date, or a church event (PLS-309) between the dates by its time.
private enum ScheduleItem: Identifiable {
    case service(Service)
    case event(ChurchEvent)
    var id: String {
        switch self {
        case .service(let s): s.id
        case .event(let e): "event-\(e.id)"
        }
    }
    var date: Date {
        switch self {
        case .service(let s): s.date
        case .event(let e): e.startsAt
        }
    }
}

/// Months and years are read in the calendar that writes the month's name, so an English phone set to the Japanese or Buddhist
/// calendar reads "January 2027", not "January 9" or "January 2570" (issue #459).
private func monthGroups(_ items: [ScheduleItem]) -> [MonthGroup] {
    let calendar = Service.displayCalendar
    let thisYear = calendar.component(.year, from: PLClock.now)
    var groups: [MonthGroup] = []
    // Dates keep their own order; an event goes before the first date that starts after it (a stable sort by time).
    for item in items.enumerated().sorted(by: { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }).map(\.element) {
        let service = Service(id: item.id, date: item.date)
        let parts = calendar.dateComponents([.year, .month], from: item.date)
        let id = "\(parts.year ?? 0)-\(parts.month ?? 0)"
        if let last = groups.last, last.id == id {
            groups[groups.count - 1] = MonthGroup(id: id, title: last.title, items: last.items + [item])
        } else {
            groups.append(MonthGroup(id: id, title: parts.year == thisYear ? service.monthName : "\(service.monthName) \(parts.year ?? 0)", items: [item]))
        }
    }
    return groups
}

/// A date folded to one line: the day, the time, what is open and whether this person plays. Tap opens it whole.
private struct ServiceRow: View {
    let service: Service
    var onOpen: () -> Void
    var onEdit: () -> Void
    var onRemove: () -> Void
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let mine = !store.myRoles(in: service).isEmpty
        let open = service.openRoles(in: store.parts)
        let rota = store.rota(for: service)
        let away = store.isLeader ? rota.cantMakeWithPart : []
        let marked = store.isLeader ? rota.awayWithPart : []
        Button(action: onOpen) {
            PLBesideOrUnder(spacing: 10, underSpacing: PLSpace.s2) {
                PLFlowLayout(alignment: .center, spacing: 8) {
                    Text(service.shortDate).font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.textPrimary)
                    Text(service.time).plText(.subhead, color: PLColor.textSecondary)
                }
                PLFlowLayout(alignment: .center, spacing: 6, lineSpacing: 6) {
                    if open > 0 { PLBadge(text: String(localized: "\(open) open"), tone: .warning, compact: true) }
                    if !away.isEmpty { PLBadge(text: String(localized: "\(away.count) can't make it"), tone: .warning, compact: true) }
                    if !marked.isEmpty { PLBadge(text: String(localized: "\(marked.count) away"), tone: .warning, compact: true) }
                    if mine { PLBadge(text: store.isLeader ? "You play" : "You're on", tone: .solid, compact: true) }
                    PLIcon(name: "chevron-down", size: 16, color: PLColor.textTertiary)
                }
            }
            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: PLLayout.hitMin, alignment: .leading).padding(.vertical, 4)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
            .overlay { if mine { RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous).strokeBorder(PLColor.accent, lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .contextMenu {
            if store.isLeader {
                Button(store.words.editMenuItem, systemImage: "pencil", action: onEdit)
                Button(store.words.removeMenuItem(service.kind), systemImage: "trash", role: .destructive, action: onRemove)
            }
        }
        .accessibilityLabel(
            [
                service.longDate, service.time,
                open > 0 ? String(localized: "\(open) open") : nil,
                away.isEmpty ? nil : String(localized: "\(away.count) can't make it"),
                marked.isEmpty ? nil : String(localized: "\(marked.count) away"),
                mine ? String(localized: "you play") : nil,
            ].compactMap { $0 }.joined(separator: ", ")
        )
        .accessibilityHint("Shows who plays")
        .accessibilityIdentifier("service-\(service.id)")
    }
}

/// One Sunday on the schedule, outlined in the accent when this person plays.
private struct ServiceCard: View {
    let service: Service
    var onEdit: () -> Void
    var onRemove: () -> Void
    var onCantMakeIt: () -> Void
    /// Folds the date back to its one line.
    var onFold: () -> Void
    /// Opens the date's page; nil opens it through `SundayRoute.date`.
    var onOpen: (() -> Void)?
    @Environment(ChurchStore.self) private var store

    private var openLabel: some View {
        HStack {
            Text("Open \(service.kind.title.lowercased())").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
            PLIcon(name: "chevron-right", size: 16, color: PLColor.accent)
        }
        .frame(maxWidth: .infinity, minHeight: PLLayout.hitMin)
        .contentShape(Rectangle())
    }

    var body: some View {
        let mine = !store.myRoles(in: service).isEmpty
        let rota = store.rota(for: service)
        let away = store.isLeader ? rota.cantMakeWithPart : []
        let marked = store.isLeader ? rota.awayWithPart : []
        PLCard(padding: 14) {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                // Edit or You're on goes under the badges where it does not fit on one line with the date, since beside it the
                // date and a badge broke their words to share the width (PREB-54).
                PLBesideOrUnder(spacing: 10, underSpacing: PLSpace.s3, alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        if service.kind != .service {
                            Text(service.place.isEmpty ? service.kind.title : "\(service.kind.title) · \(service.place)").plText(
                                .overline, color: PLColor.accent)
                        }
                        Button(action: onFold) {
                            HStack(spacing: 8) {
                                Text(service.shortDate).plText(.displayS)
                                PLIcon(name: "chevron-up", size: 16, color: PLColor.textTertiary)
                            }
                        }
                        .buttonStyle(PLPressStyle(dims: false)).accessibilityLabel("Fold \(service.longDate)")
                        PLFlowLayout(alignment: .center, spacing: 6, lineSpacing: 6) {
                            PLBadge(text: service.time, icon: "clock")
                            if service.sets.count > 0 { PLBadge(text: String(localized: "\(service.sets.count) sets"), icon: "list-music") }
                            switch service.lineup {
                            case .published: PLBadge(text: "Setlist published", tone: .accent, icon: "list-music")
                            case .editWaiting: PLBadge(text: "Setlist edited", tone: .warning, icon: "pencil")
                            case .publishing, .publishingEdit: PLBadge(text: "Setlist publishing", tone: .warning, icon: "megaphone")
                            case .draft: PLBadge(text: "Setlist draft", tone: .warning)
                            case .none: PLBadge(text: "No setlist yet")
                            }
                            if service.openRoles(in: store.parts) > 0 {
                                PLBadge(text: String(localized: "\(service.openRoles(in: store.parts)) open"), tone: .warning, icon: "user-round-x")
                            }
                            if !away.isEmpty { PLBadge(text: String(localized: "\(away.count) can't make it"), tone: .warning, icon: "user-round-x") }
                            if !marked.isEmpty { PLBadge(text: String(localized: "\(marked.count) away"), tone: .warning, icon: "calendar-x") }
                        }
                        // The badges wrap, so they have no say in whether the date and the button fit on one line.
                        .frame(idealWidth: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if store.isLeader {
                        PLButton(title: store.words.isBand ? "Parts" : "Edit", variant: .secondary, size: .sm, icon: "pencil", action: onEdit)
                            .accessibilityLabel(
                                store.words.isBand ? String(localized: "Parts for \(service.longDate)") : String(localized: "Edit \(service.longDate)"))
                    } else if mine {
                        PLBadge(text: "You're on", tone: .solid, icon: "check")
                    }
                }
                .padding(.horizontal, 4).padding(.top, 2)
                VStack(spacing: 0) {
                    ForEach(store.parts, id: \.self) { part in
                        let person = service.member(for: part)
                        RoleRow(role: part, person: person, standing: rota.standing(ofPart: part))
                    }
                }
                if store.words.isBand {
                    // In the Schedule's own screen a route, which every stack that shows it takes: on iPad the page opens over the Schedule in its
                    // column, and its songs open in the chart's column beside it. The Team tab's Schedule, whose stacks take no Sunday route,
                    // opens the page as a destination of the list. A view link on iPad replaced the open chart without asking.
                    Group {
                        if let onOpen {
                            Button(action: onOpen) { openLabel }
                        } else {
                            NavigationLink(value: SundayRoute.date(service.id)) { openLabel }
                        }
                    }
                    .accessibilityIdentifier("open-\(service.id)")
                }
                // On the server only a published date takes the notice: members see no other.
                if !store.isLeader && mine && (!store.isSynced || service.lineup.teamSees) {
                    let leader = store.leaderToTell(about: service)
                    PLButton(
                        title: store.cantMake(service)
                            ? String(localized: "You told \(leader) you can't make it. Undo") : String(localized: "Can't make it? Tell \(leader)"),
                        variant: .plain, size: .sm, action: onCantMakeIt
                    )
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .overlay { if mine { RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous).strokeBorder(PLColor.accent, lineWidth: 1.5) } }
        .contextMenu {
            if store.isLeader {
                Button(store.words.editMenuItem, systemImage: "pencil", action: onEdit)
                Button(store.words.removeMenuItem(service.kind), systemImage: "trash", role: .destructive, action: onRemove)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("service-\(service.id)")
    }
}

/// A role with who plays it: "You" on the accent when it is this person, "Unassigned" in warning text when nobody does.
struct RoleRow: View {
    let role: String
    /// Who plays it: a member by account, so of two members with one name only this person's own parts read You (PLS-587).
    var person: PersonKey?
    var expanded = false
    /// Where the person stands on the date (`Rota`): a leader sees a notice that they cannot make it for anyone, and away for anyone; a member sees away for themselves.
    var standing: Rota.Standing = .free
    private var cantMake: Bool { standing.saidCantMake }
    private var away: Bool { standing.markedAway }
    var onTap: (() -> Void)?
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let mine = self.person != nil && self.person == store.me.key
        let person = self.person.flatMap(store.name(of:))
        let row = HStack(spacing: 12) {
            PLIcon(name: ServiceRole.icon(forPart: role), size: 15, color: mine ? PLColor.textOnAccent : PLColor.textSecondary).frame(width: 28, height: 28)
                .background(mine ? PLColor.accentFill : PLColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            // The role and the person on one line where they fit, then the person under the role, then the avatar under the name,
            // since side by side a word broke to share the width (PREB-54). The person keeps to the row's right edge throughout.
            PLBesideOrUnder(spacing: 12, underSpacing: PLSpace.s2, underAlignment: .trailing) {
                Text(plLocalizedString(role)).plText(.subhead, color: PLColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                if let person, cantMake {
                    Text("\(String(person.split(separator: " ").first ?? Substring(person))) can't make it")
                        .font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.warningSoftText)
                } else if let person, away {
                    PLBesideOrUnder(spacing: 6, underSpacing: PLSpace.s2, underAlignment: .trailing) {
                        PLIcon(name: "calendar-x", size: 15, color: PLColor.warningSoftText)
                        Text(
                            mine
                                ? String(localized: "You're away")
                                : String(localized: "\(String(person.split(separator: " ").first ?? Substring(person))) is away")
                        )
                        .font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.warningSoftText)
                    }
                } else if let person {
                    PLBesideOrUnder(spacing: 8, underSpacing: PLSpace.s2, underAlignment: .trailing) {
                        Text(mine ? String(localized: "You") : String(person.split(separator: " ").first ?? Substring(person)))
                            .font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(mine ? PLColor.accentSoftText : PLColor.textPrimary)
                        PLAvatar(name: person, userID: self.person?.account, size: 24)
                    }
                } else {
                    Text("Unassigned").font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.warningSoftText)
                }
            }
            if onTap != nil { PLIcon(name: expanded ? "chevron-up" : "chevron-down", size: 16, color: PLColor.textTertiary) }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(minHeight: PLLayout.hitMin)
        .background(mine ? PLColor.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        if let onTap {
            Button(action: onTap) { row }.buttonStyle(PLPressStyle(dims: false))
                .accessibilityLabel(
                    "\(plLocalizedString(role)), \(person.map { mine ? String(localized: "you") : $0 } ?? String(localized: "unassigned"))\(awayWords)"
                )
                .accessibilityHint("Choose who plays \(plLocalizedString(role).lowercased())")
        } else {
            row.accessibilityElement(children: .combine)
                .accessibilityLabel(
                    "\(plLocalizedString(role)), \(person.map { mine ? String(localized: "you") : $0 } ?? String(localized: "unassigned"))\(awayWords)")
        }
    }

    /// What the row adds for VoiceOver when the person cannot come.
    private var awayWords: String {
        guard person != nil else { return "" }
        if cantMake { return ", " + String(localized: "can't make it") }
        return away ? ", " + String(localized: "away") : ""
    }
}

/// The leader's assign sheet (design EditSheet): tap a role to pick who plays it, then Save and notify team.
struct AssignSheet: View {
    let service: Service
    var onClose: () -> Void
    var onRemove: (() -> Void)?
    var onSave: ([String: PersonKey]) -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var assignments: [String: PersonKey]
    @State private var confirmingRemove: Service?

    /// At the two largest text sizes on a phone the caption goes to the end of the list. Fixed under the list, the footer took half the
    /// sheet and still cut the caption, and on an iPhone SE the button too (PREB-56). An iPad's sheet holds it whole at every size.
    private var captionScrolls: Bool { UIDevice.current.userInterfaceIdiom == .phone && typeSize >= .accessibility4 }

    init(service: Service, onClose: @escaping () -> Void, onRemove: (() -> Void)? = nil, onSave: @escaping ([String: PersonKey]) -> Void) {
        self.service = service
        self.onClose = onClose
        self.onRemove = onRemove
        self.onSave = onSave
        _assignments = State(initialValue: service.assignments)
    }

    var body: some View {
        PLSheetContent(title: service.longDate, onClose: onClose) {
            VStack(spacing: PLSpace.s4) {
                AwayLine(date: service.date)
                PartsPicker(assignments: $assignments, date: service.date, cantMake: store.isLeader ? store.unavailable(service) : [])
                AddRoleRow()
                if onRemove != nil {
                    PLButton(title: store.words.removeThis(service.kind), variant: .destructive, icon: "trash", full: true) { confirmingRemove = service }
                        .accessibilityIdentifier("remove-service").padding(.top, PLSpace.s4)
                }
                if captionScrolls { caption }
            }
        } footer: {
            VStack(spacing: PLSpace.s4) {
                PLButton(title: store.words.isBand ? String(localized: "Save and notify the band") : String(localized: "Save and notify team"), full: true) {
                    onSave(assignments)
                }
                if !captionScrolls { caption }
            }
        }
        .removeServiceDialog(service: $confirmingRemove) { _ in onRemove?() }
    }

    private var caption: some View {
        Text("Changes show in each member's calendar the next time their app syncs.").plText(.caption, color: PLColor.textTertiary)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}

/// The last row of the assign sheet: a leader names a role the list lacks, such as Devotion, and it joins every date, unassigned until filled.
struct AddRoleRow: View {
    @Environment(ChurchStore.self) private var store
    @State private var open = false
    @State private var name = ""
    @FocusState private var focused: Bool

    private var full: Bool { store.parts.count >= ChurchStore.maxRoles }

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Button {
                withAnimation(PLMotion.easeOutFast) { open.toggle() }
                focused = open
            } label: {
                HStack(spacing: PLSpace.s4) {
                    PLIcon(name: "plus", size: 16, color: PLColor.accentSoftText)
                    Text("Add a role").plText(.body, color: PLColor.accentSoftText).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12).frame(minHeight: PLLayout.rowHeight).contentShape(Rectangle())
            }
            .buttonStyle(PLPressStyle(dims: false)).disabled(full)
            .accessibilityIdentifier("add-role")
            if open {
                PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s3) {
                    PLTextField(placeholder: store.words.isBand ? "Such as Sax" : "Such as Devotion", text: $name).focused($focused)
                    PLButton(title: "Add", variant: .tinted, size: .sm, icon: "plus") {
                        if store.addRole(name) {
                            name = ""
                            open = false
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).accessibilityIdentifier("add-role-confirm")
                }
                .padding(.horizontal, 12)
                Text("Every date gets this role, unassigned until you fill it.").plText(.caption, color: PLColor.textTertiary).padding(.horizontal, 12)
            }
        }
    }
}

/// Who plays each of the group's parts on one date: tap a part, then pick a person or Unassigned.
struct PartsPicker: View {
    @Binding var assignments: [String: PersonKey]
    /// The date being filled: who marked its day away shows on their row and chip (PLS-327).
    var date: Date?
    /// The people who told the leader they can't make this date: they show on their row and chip too, so a part is not given to them unseen.
    var cantMake: [PersonKey] = []
    @Environment(ChurchStore.self) private var store
    @State private var open: String?

    var body: some View {
        let rota = rota
        VStack(spacing: 2) {
            ForEach(store.parts, id: \.self) { role in
                RoleRow(role: role, person: assignments[role], expanded: open == role, standing: rota.standing(ofPart: role)) {
                    withAnimation(PLMotion.easeOutFast) { open = open == role ? nil : role }
                }
                .accessibilityIdentifier("assign-\(role)")
                if open == role {
                    PLFlowLayout(alignment: .center, spacing: 6) {
                        ForEach(store.assignablePeople) { person in chip(person, role: role, standing: rota.standing(of: person.key)) }
                        chip(nil, role: role, standing: .free)
                    }
                    .padding(.leading, 52).padding(.trailing, 12).padding(.top, 6).padding(.bottom, 12)
                    .accessibilityElement(children: .contain)
                }
            }
        }
    }

    private var rota: Rota {
        let people = Set(store.assignablePeople.map(\.key)).union(assignments.values)
        let away = date.map { date in Array(people.filter { store.isAway($0, on: date) }) } ?? []
        return Rota(assignments: assignments, cantMake: cantMake, away: away)
    }

    private func chip(_ member: Member?, role: String, standing: Rota.Standing) -> some View {
        let on = assignments[role] == member?.key
        let person = member?.name
        let first = person.map { String($0.split(separator: " ").first ?? Substring($0)) } ?? String(localized: "Unassigned")
        let cannot = standing.saidCantMake
        let away = standing.markedAway
        return Button {
            assignments[role] = member?.key
            withAnimation(PLMotion.easeOutFast) { open = nil }
        } label: {
            HStack(spacing: 6) {
                if let person { PLAvatar(name: person, userID: member?.key.account, size: 24) }
                Text(first).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(on ? PLColor.textOnAccent : PLColor.textPrimary)
                if cannot {
                    PLIcon(name: "user-round-x", size: 13, color: on ? PLColor.textOnAccent : PLColor.warningSoftText)
                    Text("can't make it").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(on ? PLColor.textOnAccent : PLColor.warningSoftText)
                } else if away {
                    PLIcon(name: "calendar-x", size: 13, color: on ? PLColor.textOnAccent : PLColor.warningSoftText)
                    Text("away").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(on ? PLColor.textOnAccent : PLColor.warningSoftText)
                }
            }
            .padding(.leading, person == nil ? 12 : 4).padding(.trailing, 12).frame(minHeight: 32)
            .background(on ? PLColor.accentFill : PLColor.surfaceSunken, in: Capsule())
            .frame(minHeight: PLLayout.hitMin).contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .accessibilityLabel(
            person.map { cannot ? "\($0), " + String(localized: "can't make it") : away ? "\($0), " + String(localized: "away") : $0 }
                ?? String(localized: "Unassigned")
        )
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension View {
    /// The one confirmation before a date is removed. Removing deletes its setlist and who plays for good, so there is no undo.
    func removeServiceDialog(service: Binding<Service?>, onRemove: ((Service) -> Void)? = nil) -> some View {
        modifier(RemoveServiceDialog(service: service, onRemove: onRemove))
    }
}

private struct RemoveServiceDialog: ViewModifier {
    @Binding var service: Service?
    var onRemove: ((Service) -> Void)?
    @Environment(ChurchStore.self) private var store

    func body(content: Content) -> some View {
        content.confirmationDialog(
            service.map { String(localized: "Remove \($0.longDate)?") } ?? String(localized: "Remove this date?"),
            isPresented: Binding(get: { service != nil }, set: { if !$0 { service = nil } }),
            titleVisibility: .visible, presenting: service
        ) { service in
            Button("Remove for good", role: .destructive) {
                if let onRemove { onRemove(service) } else { store.removeService(service.id) }
            }
            Button("Keep it", role: .cancel) {}
        } message: { service in
            if case .ended = store.lookup(service.id) {
                Text("Its setlist and who played are deleted for good. This can't be undone.")
            } else {
                Text("Its setlist and who plays are deleted for good. This can't be undone.")
            }
        }
    }
}
