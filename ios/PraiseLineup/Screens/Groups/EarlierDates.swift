import SwiftUI

/// Lineup's Earlier list under Coming up (and the end of Schedule for a person in one group): each group's last two dates before today,
/// newest first, and a row that opens every earlier date. A tap opens that date's read-only page. Nothing shows when no group has one.
struct EarlierDatesBlock: View {
    var onOpen: (LineupDate) -> Void
    var onAll: () -> Void
    /// Set for Schedule, which shows the open group's dates only.
    var group: UUID?

    @Environment(ChurchStore.self) private var store

    var body: some View {
        let dates = store.earlierDates(perGroup: 2, group: group)
        if !dates.isEmpty {
            PLListGroup(header: "Earlier", inset: false) {
                ForEach(dates) { date in
                    LineupDateRow(date: date, earlier: true) { onOpen(date) }
                }
                Button(action: onAll) {
                    HStack(spacing: PLSpace.s5) {
                        Text("All earlier dates").plText(.body, color: PLColor.accent).frame(maxWidth: .infinity, alignment: .leading)
                        PLIcon(name: "chevron-right", size: 18, color: PLColor.textTertiary)
                    }
                    .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4)
                    .frame(minHeight: PLLayout.hitMin)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PLRowPressStyle())
                .accessibilityIdentifier("earlier-all")
            }
        }
    }
}

/// Every date before today of every group, newest first under month headings. The year joins a month of another year, as Schedule does.
struct EarlierDatesScreen: View {
    /// Lineup opens the date's group and pushes its page itself; nil (Schedule) lets this page push the date's page above it.
    var onOpen: ((LineupDate) -> Void)?
    var group: UUID?

    @Environment(ChurchStore.self) private var store
    @State private var opened: String?

    var body: some View {
        let months = Self.months(store.earlierDates(group: group))
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                if months.isEmpty {
                    PLCard(variant: .tint) { Text("No earlier dates yet.").plText(.body) }
                }
                ForEach(months, id: \.id) { month in
                    PLListGroup(header: month.title, inset: false) {
                        ForEach(month.dates) { date in LineupDateRow(date: date, earlier: true) { if let onOpen { onOpen(date) } else { opened = date.date.id } } }
                    }
                }
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .plScreenBackground()
        .navigationDestination(item: $opened) { DatePageScreen(serviceID: $0) }
        .navigationTitle("All earlier dates")
        .navigationBarTitleDisplayMode(.inline)
    }

    struct Month { let id: String; let title: String; let dates: [LineupDate] }

    /// The dates under one month heading, in the order given.
    static func months(_ dates: [LineupDate], thisYear: Int = Calendar.current.component(.year, from: .now)) -> [Month] {
        let calendar = Calendar.current
        var months: [Month] = []
        for date in dates {
            let parts = calendar.dateComponents([.year, .month], from: date.date.date)
            let id = "\(parts.year ?? 0)-\(parts.month ?? 0)"
            if let last = months.last, last.id == id {
                months[months.count - 1] = Month(id: id, title: last.title, dates: last.dates + [date])
            } else {
                let name = date.date.date.formatted(.dateTime.month(.wide))
                months.append(Month(id: id, title: parts.year == thisYear ? name : "\(name) \(parts.year ?? 0)", dates: [date]))
            }
        }
        return months
    }
}
