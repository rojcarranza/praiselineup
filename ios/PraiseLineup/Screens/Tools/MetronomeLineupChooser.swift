import SwiftUI

/// The date whose lineup the metronome plays, under the Lineup | Free switch: its day, what it is and how many songs it has, and a Change
/// button that opens the chooser. A date before today says so, since its songs, tempos and times are what that day played.
struct MetronomeDateRow: View {
    let service: Service
    let past: Bool
    var onChange: (() -> Void)?
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let entry = (store.lineupDates() + store.earlierDates()).first { $0.group.isOpen && $0.date.id == service.id }
        let songs = store.lineupSongs(for: service.id).count
        let details = [entry?.title, store.hasSeveralGroups ? entry?.group.church.name : nil, String(localized: "\(songs) songs"), service.time]
            .compactMap { $0 }.joined(separator: " · ")
        PLCard(padding: PLSpace.s5) {
            HStack(spacing: PLSpace.s5) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(past ? "Earlier date" : "Next date").plText(.overline, color: past ? PLColor.warningSoftText : PLColor.accent)
                    Text(service.longDate).plText(.headline)
                    Text(details).plText(.subhead, color: PLColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("metronome-date")
                if let onChange {
                    PLButton(title: "Change", variant: .secondary, size: .sm, action: onChange).fixedSize()
                        .accessibilityIdentifier("metronome-date-change")
                }
            }
        }
    }
}

/// A Just me player's setlist in the date row's place: they have no dates, and the Lineup side plays their setlist. It has no Change,
/// since a Just me player keeps one setlist.
struct MetronomeSetlistRow: View {
    @Environment(ChurchStore.self) private var store

    var body: some View {
        PLCard(padding: PLSpace.s5) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Setlist").plText(.overline, color: PLColor.accent)
                Text(store.setlist.name).plText(.headline)
                Text(ChurchStore.setlistSummary(count: store.setlistSongs.count)).plText(.subhead, color: PLColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("metronome-setlist")
        }
    }
}

/// Choose a lineup: each group's next date, then every earlier date of every group, newest first under month headings, in the rows
/// Lineup uses. A date with no songs on this phone is greyed, except the open group's next date. A date of another group opens that group, as Lineup does.
struct MetronomeLineupChooser: View {
    /// The date shown now, by the id its page goes by.
    let current: String
    var onPick: (LineupDate) -> Void
    var onClose: () -> Void
    @Environment(ChurchStore.self) private var store

    /// A date whose song count this phone does not know yet stays pickable, and so does the open group's next date even with no songs:
    /// it is the way back from an earlier date, and picking it shows the page's "No songs on the next date yet" message.
    private func isPickable(_ date: LineupDate, earlier: Bool) -> Bool {
        (date.date.songs ?? 1) > 0 || (!earlier && date.group.isOpen)
    }

    private func row(_ date: LineupDate, earlier: Bool) -> some View {
        LineupDateRow(date: date, highlight: date.date.id == current && date.group.isOpen, earlier: earlier) { onPick(date) }
            .disabled(!isPickable(date, earlier: earlier))
            .opacity(isPickable(date, earlier: earlier) ? 1 : 0.4)
            .accessibilityAddTraits(date.date.id == current && date.group.isOpen ? .isSelected : [])
    }

    var body: some View {
        var seen = Set<UUID>()
        let next = store.lineupDates().filter { seen.insert($0.group.id).inserted }
        let months = EarlierDatesScreen.months(store.earlierDates())
        PLSheetContent(title: "Choose a lineup", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                if next.isEmpty && months.isEmpty {
                    Text("No dates yet.").plText(.body, color: PLColor.textTertiary)
                }
                if !next.isEmpty {
                    PLList(header: "Next date", inset: false, items: next) { row($0, earlier: false) }
                }
                PLList(style: .plain(spacing: PLSpace.s6), items: months) { month in
                    PLList(header: month.title, inset: false, items: month.dates) { row($0, earlier: true) }
                }
            }
        }
    }
}
