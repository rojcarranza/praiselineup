import SwiftUI
import WidgetKit

struct ThisSundayEntry: TimelineEntry {
    let date: Date
    let snapshot: ThisSundaySnapshot?
}

struct ThisSundayProvider: TimelineProvider {
    func placeholder(in context: Context) -> ThisSundayEntry { ThisSundayEntry(date: .now, snapshot: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (ThisSundayEntry) -> Void) {
        completion(ThisSundayEntry(date: .now, snapshot: context.isPreview ? Self.sample : ThisSundaySnapshot.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ThisSundayEntry>) -> Void) {
        let snapshot = ThisSundaySnapshot.read()
        // Look again once the service is over, and at the latest tomorrow; the app also asks for a reload whenever This Sunday changes.
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now.addingTimeInterval(86_400)
        let over = snapshot?.date.map { $0.addingTimeInterval(4 * 3600) }
        let next = [tomorrow, over].compactMap { $0 }.filter { $0 > .now }.min() ?? tomorrow
        completion(Timeline(entries: [ThisSundayEntry(date: .now, snapshot: snapshot)], policy: .after(next)))
    }

    static let sample = ThisSundaySnapshot(
        groupName: "Sunday band", isPractice: false,
        date: Calendar.current.date(byAdding: .day, value: 3, to: .now), place: "",
        songs: [
            .init(title: "Amazing Grace", key: "G"), .init(title: "How Great Thou Art", key: "C"),
            .init(title: "It Is Well", key: "D"), .init(title: "Come Thou Fount", key: "A"),
        ])
}

struct ThisSundayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThisSundayEntry

    private var snapshot: ThisSundaySnapshot? { entry.snapshot }
    private var past: Bool { snapshot?.isPast(now: entry.date) ?? false }
    private var songs: [ThisSundaySnapshot.Song] { past ? [] : snapshot?.songs ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if snapshot == nil || past {
                Text("Open PraiseLineup to see what you play next.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if songs.isEmpty {
                Text(snapshot?.isPractice == true ? "Add songs to your setlist." : "No songs yet.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                let shown = family == .systemSmall ? 3 : 4
                ForEach(Array(songs.prefix(shown).enumerated()), id: \.offset) { _, song in
                    HStack {
                        Text(song.title).font(.subheadline).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(song.key).font(.caption.monospaced().weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                if songs.count > shown {
                    Text("+\(songs.count - shown) more").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(ThisSundaySnapshot.stageURL)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder private var header: some View {
        if let snapshot, !past {
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.isPractice ? "Practice" : "This Sunday").font(.caption.weight(.semibold)).foregroundStyle(.tint)
                if let date = snapshot.date {
                    Text(date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    Text(snapshot.groupName).font(.headline).lineLimit(1)
                }
            }
        } else {
            Text("This Sunday").font(.headline)
        }
    }
}

struct ThisSundayWidget: Widget {
    let kind = "ThisSundayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThisSundayProvider()) { entry in
            ThisSundayView(entry: entry)
        }
        .configurationDisplayName("This Sunday")
        .description("The songs you play next. Tap to open stage mode.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct PraiseLineupWidgets: WidgetBundle {
    var body: some Widget {
        ThisSundayWidget()
        StageActivityWidget()
    }
}
