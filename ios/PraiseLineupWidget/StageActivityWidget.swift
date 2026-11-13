import ActivityKit
import SwiftUI
import WidgetKit

struct StageActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StageActivityAttributes.self) { context in
            StageActivityLockScreen(groupName: context.attributes.groupName, state: context.state)
                .widgetURL(ThisSundaySnapshot.stageURL)
                .activityBackgroundTint(.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Now").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        Text(state.title).font(.headline).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(state.key).font(.title3.monospaced().weight(.semibold))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let next = state.nextTitle {
                        HStack {
                            Text("Next").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(next).font(.subheadline).lineLimit(1)
                            Spacer(minLength: 4)
                            if let key = state.nextKey { Text(key).font(.caption.monospaced()).foregroundStyle(.secondary) }
                        }
                    } else {
                        Text("Last song").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Text(state.key).font(.caption.monospaced().weight(.semibold))
            } compactTrailing: {
                Text("\(state.number)/\(state.count)").font(.caption.monospacedDigit())
            } minimal: {
                Text(state.key).font(.caption2.monospaced().weight(.semibold))
            }
            .widgetURL(ThisSundaySnapshot.stageURL)
        }
    }
}

struct StageActivityLockScreen: View {
    let groupName: String
    let state: StageActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(groupName).font(.caption.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 4)
                Text("Song \(state.number) of \(state.count)").font(.caption.monospacedDigit())
            }
            .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(state.title).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(state.key).font(.title3.monospaced().weight(.semibold))
            }
            if let next = state.nextTitle {
                HStack {
                    Text("Next").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(next).font(.subheadline).lineLimit(1)
                    Spacer(minLength: 4)
                    if let key = state.nextKey { Text(key).font(.caption.monospaced()).foregroundStyle(.secondary) }
                }
            } else {
                Text("Last song").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(16)
    }
}
