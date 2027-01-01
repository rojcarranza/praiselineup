import Domain
import SwiftUI

/// A church event among the dates (PLS-309): a card marked Church event with its title, time and place, and no setlist. A tap opens its page.
struct GroupEventRow: View {
    let event: GroupEvent
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: PLSpace.s4) {
                VStack(alignment: .leading, spacing: 6) {
                    PLBadge(text: "Church event", tone: .accent, icon: "calendar", compact: true)
                    Text(event.title).plText(.headline)
                    Text(subtitle).plText(.subhead, color: PLColor.textSecondary)
                    if event.deliveryState.refusal != nil {
                        Text("Not sent").plText(.footnote, color: PLColor.danger).accessibilityIdentifier("church-event-row-refused-\(event.id)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PLIcon(name: "chevron-right", size: 16, color: PLColor.textTertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, PLSpace.s4).frame(maxWidth: .infinity, minHeight: PLLayout.hitMin, alignment: .leading)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Church event, \(event.title), \(event.day), \(event.time)\(event.place.isEmpty ? "" : ", \(event.place)")")
        .accessibilityValue(event.deliveryState.refusal != nil ? Text("Not sent") : Text(""))
        .accessibilityHint("Shows the event")
        .accessibilityIdentifier("church-event-\(event.id)")
    }

    private var subtitle: String {
        [event.shortWhen, event.place.isEmpty ? nil : event.place].compactMap { $0 }.joined(separator: " · ")
    }
}

extension GroupEvent {
    /// "Thu 24 Dec · 19:00" as the Schedule's own date line writes it.
    var shortWhen: String { "\(GroupDate(id: id, date: startsAt).shortDate) · \(time)" }
}

/// An event's own page: when, where and the note. A leader or church admin edits or deletes it here, and its person deletes one the server
/// never took, whatever their role is now.
struct GroupEventScreen: View {
    let eventID: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var deleting = false

    var body: some View {
        ScrollView {
            switch store.eventLookup(eventID) {
            case .here(let event):
                VStack(alignment: .leading, spacing: PLSpace.s6) {
                    PLBadge(text: "Church event", tone: .accent, icon: "calendar")
                    Text(event.title).plText(.displayS).accessibilityIdentifier("church-event-title")
                    if let why = event.deliveryState.refusal { refused(why) }
                    PLCard {
                        VStack(alignment: .leading, spacing: PLSpace.s5) {
                            fact(icon: "calendar", label: "When", text: "\(event.day) · \(event.timeRange)")
                            if !event.place.isEmpty { fact(icon: "map-pin", label: "Where", text: event.place) }
                        }
                    }
                    if !event.note.isEmpty {
                        VStack(alignment: .leading, spacing: PLSpace.s3) {
                            Text("Note").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                            Text(event.note).plText(.body)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if store.canDeleteEvent(event.id) {
                        VStack(spacing: PLSpace.s3) {
                            if store.canEditEvents {
                                PLButton(title: "Edit", variant: .secondary, icon: "pencil", full: true) { editing = true }.accessibilityIdentifier(
                                    "edit-church-event")
                            }
                            PLButton(title: "Delete this event", variant: .plainDestructive, full: true) { deleting = true }
                                .accessibilityIdentifier("delete-church-event")
                                .confirmationDialog("Delete this event?", isPresented: $deleting, titleVisibility: .visible) {
                                    Button("Delete for good", role: .destructive) {
                                        store.deleteGroupEvent(eventID)
                                        dismiss()
                                    }
                                    Button("Keep it", role: .cancel) {}
                                } message: {
                                    if event.deliveryState.refusal != nil {
                                        Text("It is only on this device. This can't be undone.")
                                    } else {
                                        Text("It leaves everyone's Schedule and the congregation's calendar link. This can't be undone.")
                                    }
                                }
                        }
                    }
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
            case .arriving:
                // A New event notice can open the page before the pull that brings the event.
                PendingPageCard(words: "Loading this event…", id: "church-event-loading")
            case .gone:
                PLCard { Text("This event was removed.").plText(.subhead, color: PLColor.textSecondary) }
                    .padding(.horizontal, PLLayout.screenMargin).accessibilityIdentifier("church-event-removed")
            }
        }
        .plScreenBackground()
        .navigationTitle("Church event")
        .navigationBarTitleDisplayMode(.inline)
        .plForm(isPresented: $editing, draft: store.draftKey(.event(eventID)), detent: .large, takesTyping: true) { close in
            if let event = store.churchEvent(eventID) { GroupEventFormSheet(editing: event, onClose: close) }
        }
    }

    /// An event the server turned down stays here, marked, so its leader can edit it to send it again or delete it (PLS-529 change C, answer event_refused);
    /// somebody who no longer leads can only delete it.
    private func refused(_ why: String) -> some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text("Not sent. The church has not seen this event.").plText(.footnote, color: PLColor.danger)
                .accessibilityIdentifier("church-event-refused")
            if !why.isEmpty { Text(why).plText(.footnote, color: PLColor.textSecondary) }
        }
        .accessibilityElement(children: .combine)
    }

    private func fact(icon: String, label: LocalizedStringKey, text: String) -> some View {
        HStack(alignment: .top, spacing: PLSpace.s4) {
            PLIcon(name: icon, size: 18, color: PLColor.textSecondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).plText(.footnote, color: PLColor.textSecondary)
                Text(text).plText(.body)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// New church event, and the same form to edit one: a title, when it starts and optionally ends, a place and a note.
struct GroupEventFormSheet: View {
    /// nil adds a new event.
    var editing: GroupEvent?
    var onClose: () -> Void
    @Environment(Store.self) private var store
    @Drafted private var title: String
    @Drafted private var start: Date
    @Drafted private var hasEnd: Bool
    @Drafted private var end: Date
    @Drafted private var place: String
    @Drafted private var note: String
    /// Which words the filter held back on the last Save, so each field says so until it is changed.
    @State private var held: Set<String> = []

    init(editing: GroupEvent?, onClose: @escaping () -> Void) {
        self.editing = editing
        self.onClose = onClose
        let start = editing?.startsAt ?? Self.nextEvening()
        _title = Drafted(wrappedValue: editing?.title ?? "", "title")
        _start = Drafted(wrappedValue: start, "start")
        _hasEnd = Drafted(wrappedValue: editing?.endsAt != nil, "hasEnd")
        _end = Drafted(wrappedValue: editing?.endsAt ?? start.addingTimeInterval(CalendarPlan.length), "end")
        _place = Drafted(wrappedValue: editing?.place ?? "", "place")
        _note = Drafted(wrappedValue: editing?.note ?? "", "note")
    }

    /// Tomorrow at seven in the evening, in the current calendar.
    private static func nextEvening(now: Date = PLClock.now) -> Date {
        Calendar.current.nextDate(after: now, matching: DateComponents(hour: 19, minute: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }

    private var removed: String? {
        guard let editing, store.churchEvent(editing.id) == nil else { return nil }
        return String(localized: "This event was removed, so this can't be saved.")
    }

    private var endsAt: Date? { hasEnd ? end : nil }

    private var isValid: Bool { Store.eventIsValid(title: title, startsAt: start, endsAt: endsAt, place: place, note: note) }

    var body: some View { GroupForm(store, removed: removed) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: editing == nil ? String(localized: "New church event") : String(localized: "Edit church event"), onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                PLTextField(
                    label: "Title", placeholder: "Christmas Eve service", text: $title,
                    helper: String(localized: "Every member sees it. The notification names only the church."),
                    error: held.contains("title") ? WordFilter.eventMessage : nil)
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    DatePicker("Starts", selection: $start, displayedComponents: [.date, .hourAndMinute]).tint(PLColor.accent)
                        .onChange(of: start) { old, new in end = end.addingTimeInterval(new.timeIntervalSince(old)) }
                    Toggle("Ends at a set time", isOn: $hasEnd).tint(PLColor.accent)
                    if hasEnd { DatePicker("Ends", selection: $end, in: start..., displayedComponents: [.date, .hourAndMinute]).tint(PLColor.accent) }
                }
                .font(PLFont.sans(500, 16, relativeTo: .body))
                PLTextField(label: "Place", placeholder: "Main hall", text: $place, error: held.contains("place") ? WordFilter.eventMessage : nil)
                PLTextField(
                    label: "Note", placeholder: "Doors open at 18:15", text: $note, error: held.contains("note") ? WordFilter.eventMessage : nil,
                    multiline: true, rows: 3)
            }
            .onChange(of: title) { held = [] }
            .onChange(of: place) { held = [] }
            .onChange(of: note) { held = [] }
        } footer: {
            PLButton(title: "Save", full: true) { save(to: group) }.disabled(!isValid).accessibilityIdentifier("save-church-event")
        }
    }

    private func save(to group: FormGroup) {
        // The server refuses an event whose title, place or note holds a filtered word: it is held back here, as a post is, never queued.
        let filtered = Set(["title": title, "place": place, "note": note].filter { WordFilter.isFiltered($0.value) }.keys)
        guard filtered.isEmpty else {
            held = filtered
            return
        }
        group.save(in: store) {
            if let editing {
                store.updateGroupEvent(editing.id, title: title, startsAt: start, endsAt: endsAt, place: place, note: note)
            } else {
                store.addGroupEvent(title: title, startsAt: start, endsAt: endsAt, place: place, note: note)
            }
            onClose()
        }
    }
}

/// A church event on Home: weekday and day, its title with its church's tag, and "Church event" with the time.
struct LineupEventRow: View {
    let item: LineupEvent
    var action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(Store.self) private var store

    var body: some View {
        let look = store.look(of: item.group.id)
        let event = item.event
        let weekday = event.startsAt.formatted(.dateTime.weekday(.abbreviated)).uppercased()
        let day = event.startsAt.formatted(.dateTime.day())
        Button(action: action) {
            HStack(spacing: PLSpace.s5) {
                VStack(spacing: 0) {
                    Text(weekday).font(PLFont.sans(600, 11, relativeTo: .caption2))
                    Text(day).font(PLFont.sans(700, 20, relativeTo: .title3))
                }
                .foregroundStyle(look.color.text)
                .frame(width: 48, height: 52)
                .background(look.color.soft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    let tagName = store.tagName(of: item.group.id)
                    let titleLine =
                        typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: PLSpace.s3)) : AnyLayout(HStackLayout(spacing: PLSpace.s3))
                    titleLine {
                        Text(event.title).plText(.headline)
                        PLGroupTag(look: look, name: tagName.isEmpty ? item.group.church.name : tagName, spoken: item.group.church.name)
                    }
                    Text(
                        "\(String(localized: "Church event")) · \(event.time)\(event.deliveryState.refusal != nil ? " · " + String(localized: "Not sent") : "")"
                    ).plText(.subhead, color: PLColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PLIcon(name: "chevron-right", size: 18, color: PLColor.textTertiary)
            }
            .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4)
            .frame(minHeight: PLLayout.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PLRowPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(event.day), \(event.title), \(item.group.church.name), church event, \(event.time)")
        .accessibilityValue(event.deliveryState.refusal != nil ? Text("Not sent") : Text(verbatim: ""))
        .accessibilityIdentifier("lineup-event-\(item.id)")
    }
}
