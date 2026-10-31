import SwiftUI

/// The schedule (design ScheduleView) on its own screen from This Sunday; the Team tab's Schedule segment shows the same list.
struct ScheduleScreen: View {
    var body: some View {
        ScrollView {
            ScheduleList().padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
        }
        .peScreenBackground()
        .navigationTitle("Schedule")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Each Sunday with its time, lineup state and open seats, who plays what, and for the leader an Edit button into the
/// assign sheet and Add service. A member sees "You're on" and a way to tell the leader.
struct ScheduleList: View {
    @Environment(ChurchStore.self) private var store
    @State private var editing: Service?
    @State private var cantMakeIt: Service?

    var body: some View {
        let services = store.services
        let mineCount = services.filter { !store.myRoles(in: $0).isEmpty }.count
        VStack(spacing: PESpace.s5) {
            // Add service goes under the month where they do not fit on one line, since beside it a word broke to share the width (PREB-54).
            BesideOrUnder(spacing: PESpace.s4, underSpacing: PESpace.s3) {
                Text("\(services.first?.monthName ?? "") · you serve \(mineCount) of \(services.count)")
                    .font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if store.isLeader { PEButton(title: "Add service", variant: .tinted, size: .sm, icon: "plus") { store.addService() } }
            }
            .padding(.horizontal, 4)
            ForEach(services) { service in
                ServiceCard(service: service, onEdit: { editing = service }, onCantMakeIt: { cantMakeIt = service })
            }
        }
        .peSheet(item: $editing, detent: .large) { service in
            AssignSheet(service: service, onClose: { editing = nil }) { assignments in
                store.assign(assignments, to: service.id)
                editing = nil
            }
        }
        .alert("Can't make it?", isPresented: Binding(get: { cantMakeIt != nil }, set: { if !$0 { cantMakeIt = nil } }), presenting: cantMakeIt) { _ in
            Button("OK") {}
        } message: { service in
            let leader = store.leaderToTell(about: service)
            Text("Telling \(leader) needs your church's connection, which comes with a later build. For now, let \(leader) know in person.")
        }
    }
}

/// Two views on one line where they fit at their full widths, otherwise the second under the first, so neither breaks a word to
/// share the width. They stay the same views at every width: as `ViewThatFits` candidates, every text that moved from one
/// arrangement to the other failed the Dynamic Type check of the accessibility audit (PREB-54).
private struct BesideOrUnder: Layout {
    var spacing: CGFloat
    var underSpacing: CGFloat
    var alignment: VerticalAlignment = .center
    var underAlignment: HorizontalAlignment = .leading

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(width: proposal.width, subviews: subviews).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        guard subviews.count == 2 else {
            let only = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
            return (only, [CGRect(origin: .zero, size: only)])
        }
        let firstIdeal = subviews[0].sizeThatFits(.unspecified), secondIdeal = subviews[1].sizeThatFits(.unspecified)
        if firstIdeal.width + spacing + secondIdeal.width <= width ?? .infinity {
            let first = subviews[0].sizeThatFits(ProposedViewSize(width: width.map { $0 - spacing - secondIdeal.width }, height: nil))
            let height = max(first.height, secondIdeal.height)
            func y(_ size: CGSize) -> CGFloat { alignment == .top ? 0 : (height - size.height) / 2 }
            return (CGSize(width: first.width + spacing + secondIdeal.width, height: height), [
                CGRect(origin: CGPoint(x: 0, y: y(first)), size: first),
                CGRect(origin: CGPoint(x: first.width + spacing, y: y(secondIdeal)), size: secondIdeal),
            ])
        }
        let first = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let second = subviews[1].sizeThatFits(ProposedViewSize(width: min(width ?? .infinity, secondIdeal.width), height: nil))
        let total = max(first.width, second.width)
        func x(_ size: CGSize) -> CGFloat { underAlignment == .trailing ? total - size.width : 0 }
        return (CGSize(width: total, height: first.height + underSpacing + second.height), [
            CGRect(origin: CGPoint(x: x(first), y: 0), size: first),
            CGRect(origin: CGPoint(x: x(second), y: first.height + underSpacing), size: second),
        ])
    }
}

/// One Sunday on the schedule, outlined in the accent when this person plays.
private struct ServiceCard: View {
    let service: Service
    var onEdit: () -> Void
    var onCantMakeIt: () -> Void
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let mine = !store.myRoles(in: service).isEmpty
        PECard(padding: 14) {
            VStack(alignment: .leading, spacing: PESpace.s4) {
                // Edit or You're on goes under the badges where it does not fit on one line with the date, since beside it the
                // date and a badge broke their words to share the width (PREB-54).
                BesideOrUnder(spacing: 10, underSpacing: PESpace.s3, alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(service.shortDate).peText(.displayS).accessibilityAddTraits(.isHeader)
                        PEFlowLayout(alignment: .center, spacing: 6) {
                            PEBadge(text: service.time, icon: "clock")
                            switch service.lineup {
                            case .published: PEBadge(text: "Lineup published", tone: .accent, icon: "list-music")
                            case .draft: PEBadge(text: "Lineup draft", tone: .warning)
                            case .none: PEBadge(text: "No lineup yet")
                            }
                            if service.openRoles > 0 { PEBadge(text: "\(service.openRoles) open", tone: .warning, icon: "user-round-x") }
                        }
                        // The badges wrap, so they have no say in whether the date and the button fit on one line.
                        .frame(idealWidth: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if store.isLeader {
                        PEButton(title: "Edit", variant: .secondary, size: .sm, icon: "pencil", action: onEdit)
                            .accessibilityLabel("Edit \(service.longDate)")
                    } else if mine {
                        PEBadge(text: "You're on", tone: .solid, icon: "check")
                    }
                }
                .padding(.horizontal, 4).padding(.top, 2)
                VStack(spacing: 0) {
                    ForEach(ServiceRole.allCases) { role in
                        RoleRow(role: role, person: service.member(for: role), me: store.me.name)
                    }
                }
                if !store.isLeader && mine {
                    PEButton(title: "Can't make it? Tell \(store.leaderToTell(about: service))", variant: .plain, size: .sm, action: onCantMakeIt)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .overlay { if mine { RoundedRectangle(cornerRadius: PERadius.card, style: .continuous).strokeBorder(PEColor.accent, lineWidth: 1.5) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("service-\(service.id)")
    }
}

/// A role with who plays it: "You" on the accent when it is this person, "Unassigned" in warning text when nobody does.
struct RoleRow: View {
    let role: ServiceRole
    var person: String?
    var me: String?
    var expanded = false
    var onTap: (() -> Void)?

    var body: some View {
        let mine = person != nil && person == me
        let row = HStack(spacing: 12) {
            PEIcon(name: role.icon, size: 15, color: mine ? PEColor.textOnAccent : PEColor.textSecondary).frame(width: 28, height: 28)
                .background(mine ? PEColor.accent : PEColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            // The role and the person on one line where they fit, then the person under the role, then the avatar under the name,
            // since side by side a word broke to share the width (PREB-54). The person keeps to the row's right edge throughout.
            BesideOrUnder(spacing: 12, underSpacing: PESpace.s2, underAlignment: .trailing) {
                Text(role.rawValue).peText(.subhead, color: PEColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                if let person {
                    BesideOrUnder(spacing: 8, underSpacing: PESpace.s2, underAlignment: .trailing) {
                        Text(mine ? "You" : String(person.split(separator: " ").first ?? Substring(person)))
                            .font(PEFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(mine ? PEColor.accentSoftText : PEColor.textPrimary)
                        PEAvatar(name: person, size: 24)
                    }
                } else {
                    Text("Unassigned").font(PEFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PEColor.warningSoftText)
                }
            }
            if onTap != nil { PEIcon(name: expanded ? "chevron-up" : "chevron-down", size: 16, color: PEColor.textTertiary) }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(minHeight: PELayout.hitMin)
        .background(mine ? PEColor.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        if let onTap {
            Button(action: onTap) { row }.buttonStyle(PEPressStyle(dims: false))
                .accessibilityLabel("\(role.rawValue), \(person.map { mine ? "you" : $0 } ?? "unassigned")")
                .accessibilityHint("Choose who plays \(role.rawValue.lowercased())")
        } else {
            row.accessibilityElement(children: .combine)
                .accessibilityLabel("\(role.rawValue), \(person.map { mine ? "you" : $0 } ?? "unassigned")")
        }
    }
}

/// The leader's assign sheet (design EditSheet): tap a role to pick who plays it, then Save and notify team.
struct AssignSheet: View {
    let service: Service
    var onClose: () -> Void
    var onSave: ([String: String]) -> Void

    @Environment(ChurchStore.self) private var store
    @State private var assignments: [String: String]
    @State private var open: ServiceRole?


    init(service: Service, onClose: @escaping () -> Void, onSave: @escaping ([String: String]) -> Void) {
        self.service = service
        self.onClose = onClose
        self.onSave = onSave
        _assignments = State(initialValue: service.assignments)
    }

    var body: some View {
        PESheetContent(title: service.longDate, onClose: onClose) {
            VStack(spacing: 2) {
                ForEach(ServiceRole.allCases) { role in
                    RoleRow(role: role, person: assignments[role.rawValue], me: store.me.name, expanded: open == role) {
                        withAnimation(PEMotion.easeOutFast) { open = open == role ? nil : role }
                    }
                    .accessibilityIdentifier("assign-\(role.id)")
                    if open == role {
                        PEFlowLayout(alignment: .center, spacing: 6) {
                            ForEach(store.assignablePeople, id: \.self) { person in chip(person, role: role) }
                            chip(nil, role: role)
                        }
                        .padding(.leading, 52).padding(.trailing, 12).padding(.top, 6).padding(.bottom, 12)
                        .accessibilityElement(children: .contain)
                    }
                }
            }
        } footer: {
            VStack(spacing: PESpace.s4) {
                PEButton(title: "Save and notify team", full: true) { onSave(assignments) }
                Text("Changes show in each member's calendar the next time their app syncs.").peText(.caption, color: PEColor.textTertiary)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
    }

    private func chip(_ person: String?, role: ServiceRole) -> some View {
        let on = assignments[role.rawValue] == person
        let first = person.map { String($0.split(separator: " ").first ?? Substring($0)) } ?? "Unassigned"
        return Button {
            assignments[role.rawValue] = person
            withAnimation(PEMotion.easeOutFast) { open = nil }
        } label: {
            HStack(spacing: 6) {
                if let person { PEAvatar(name: person, size: 24) }
                Text(first).font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(on ? PEColor.textOnAccent : PEColor.textPrimary)
            }
            .padding(.leading, person == nil ? 12 : 4).padding(.trailing, 12).frame(minHeight: 32)
            .background(on ? PEColor.accent : PEColor.surfaceSunken, in: Capsule())
            .frame(minHeight: PELayout.hitMin).contentShape(Capsule())
        }
        .buttonStyle(PEPressStyle(dims: false))
        .accessibilityLabel(person ?? "Unassigned")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
