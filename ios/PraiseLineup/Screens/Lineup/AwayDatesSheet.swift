import Domain
import SwiftUI

/// The Schedule's row into this person's away dates (PLS-327), with the next range or how many there are.
struct AwayDatesRow: View {
    var onOpen: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        let ranges = store.myAway.filter { !$0.hasEnded() }
        PLListGroup(inset: false) {
            PLListRow(icon: "calendar-x", title: "Away dates", subtitle: summary(ranges), accessory: .chevron, action: onOpen)
                .accessibilityIdentifier("away-dates")
        }
    }

    private func summary(_ ranges: [AwayRange]) -> String {
        guard let first = ranges.first else { return store.words.awayPrompt }
        return ranges.count == 1 ? first.label() : String(localized: "\(first.label()) and \(ranges.count - 1) more")
    }
}

/// This person's away dates (PLS-327): the days they can't serve, marked ahead of time once for every group they are in. Their leaders
/// see them while they fill the rota; no other member does. A range that has ended leaves the list.
struct AwayDatesSheet: View {
    var onClose: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.plSheetLock) private var lock
    @Environment(\.draft) private var kept
    @Drafted("first") private var first = AwayDatesSheet.today
    @Drafted("last") private var last = AwayDatesSheet.today
    /// Who sees these days, in the words of the group on the server the sheet opened in: it goes on saying so once another group is open, or
    /// none. nil in the sample church.
    @State private var reason: String?

    /// Noon today, so a date picker's day never slips across midnight.
    private static var today: Date { AwayRange.date(AwayRange.day(PLClock.now)) ?? PLClock.now }
    /// A range is at most a year: the server keeps no longer one.
    private var latest: Date { AwayRange.dayCalendar.date(byAdding: .day, value: AwayRange.maxDays - 1, to: first) ?? first }
    private var full: Bool { store.myAway.filter { !$0.hasEnded() }.count >= AwayRange.maxRanges }

    var body: some View {
        let ranges = store.myAway.filter { !$0.hasEnded() }
        PLSheetContent(title: "Away dates", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                Text(
                    verbatim: reason ?? (store.isSynced ? store.words.awayReason : String(localized: "This is a sample church, so no leader sees them."))
                )
                .plText(.subhead, color: PLColor.textSecondary)
                if ranges.isEmpty {
                    Text("No away dates yet.").plText(.body, color: PLColor.textTertiary).accessibilityIdentifier("away-none")
                } else {
                    PLListGroup(inset: false) {
                        ForEach(ranges) { range in
                            PLListRow(icon: "calendar-x", tile: .warning, title: range.label()) {
                                PLIconButton(icon: "trash", variant: .plain, size: 36, label: plSentence(String(localized: "Remove \(range.label())"))) {
                                    withAnimation(PLMotion.easeOutFast) { store.removeAway(range) }
                                }
                                .accessibilityIdentifier("away-remove-\(range.id)")
                            }
                            .accessibilityIdentifier("away-\(range.id)")
                        }
                    }
                }
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    Text("Add days").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary).accessibilityAddTraits(.isHeader)
                    DatePicker("From", selection: $first, in: Self.today..., displayedComponents: .date).tint(PLColor.accent)
                        .accessibilityIdentifier("away-from")
                        .onChange(of: first) { _, new in last = min(max(last, new), latest) }
                    DatePicker("To", selection: $last, in: first...latest, displayedComponents: .date).tint(PLColor.accent)
                        .accessibilityIdentifier("away-to")
                }
                .font(PLFont.sans(500, 16, relativeTo: .body))
                PLButton(title: "Add away days", variant: .tinted, icon: "plus", full: true) {
                    withAnimation(PLMotion.easeOutFast) { store.addAway(AwayRange(from: first, to: last)) }
                    kept?.done()
                }
                .disabled(full || lock != nil).accessibilityIdentifier("away-add")
            }
        }
        .onAppear { if store.isSynced, reason == nil { reason = store.words.awayReason } }
    }
}

/// The line at the top of the rota editor naming who marked the date's day away (PLS-327), so the leader fills it around them.
struct AwayLine: View {
    let date: Date
    @Environment(Store.self) private var store
    @Environment(\.formPeople) private var formPeople

    var body: some View {
        let names = store.isLeader ? store.awayPeople(on: date, among: formPeople?.people).map(\.name) : []
        if !names.isEmpty {
            let firsts = names.map { String($0.split(separator: " ").first ?? Substring($0)) }.formatted(.list(type: .and))
            HStack(alignment: .firstTextBaseline, spacing: PLSpace.s3) {
                PLIcon(name: "calendar-x", size: 15, color: PLColor.warningSoftText)
                Text("Away this day: \(firsts)").plText(.subhead, color: PLColor.warningSoftText).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(PLColor.warningSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("away-line")
        }
    }
}
