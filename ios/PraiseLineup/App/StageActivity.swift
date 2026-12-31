import ActivityKit
import Domain
import Foundation

/// Starts, updates and ends the "now and next" Live Activity for a running stage mode (PRD 6.3). It never prompts, makes no sound and
/// needs no network, and does nothing when this person turned Live Activities off for the app, so stage mode never depends on it.
@MainActor
final class StageActivity {
    static let shared = StageActivity(liveActivities: .forLaunch(hasDataRoot: DataRoot.current != nil), marks: DataRoot.defaults)

    /// Set from just before this app requests an activity until no activity it started can be left on the Lock Screen.
    private static let mayBeShowingKey = "stageActivityMayBeShowing"

    private let liveActivities: LiveActivities
    private let marks: UserDefaults
    private var activityID: String?
    /// The name that activity was started with, which iOS never lets it change.
    private var shownGroup: String?
    /// The last queued change: each next one waits for it, so the Lock Screen ends on the song stage mode shows.
    private var pending: Task<Void, Never>?

    init(liveActivities: LiveActivities, marks: UserDefaults) {
        self.liveActivities = liveActivities
        self.marks = marks
    }

    /// Shows song `index` of `songs`; starts the activity the first time and updates it afterwards. With no song there it ends, since the
    /// song it shows can have left the phone with its group (issue #1524).
    func show(groupName: String, songs: [(title: String, key: String)], index: Int) {
        guard let state = StageActivityAttributes.state(songs: songs, index: index) else { return end() }
        // Stage mode can go on with the person's own songs after their group left the phone, so a new name takes a new activity.
        if groupName != shownGroup { end() }
        if let id = activityID {
            enqueue { [liveActivities] in await liveActivities.update(id, state) }
            return
        }
        guard liveActivities.enabled() else { return }
        // Marked before the request, so a run stopped straight after it still leaves the mark for the next launch.
        marks.set(true, forKey: Self.mayBeShowingKey)
        activityID = liveActivities.start(StageActivityAttributes(groupName: groupName), state)
        shownGroup = groupName
        endLeftovers()
    }

    /// Ends it as stage mode closes.
    func end() {
        guard let id = activityID else { return }
        activityID = nil
        enqueue { [weak self, liveActivities] in
            await liveActivities.end(id)
            self?.clearMarkIfNoneShowing()
        }
    }

    /// At launch, ends any activity an earlier run left on the Lock Screen, such as one left when the app was stopped during stage mode.
    /// It asks nothing of Live Activities unless an earlier run started one: the app's first request to them makes iOS fetch a
    /// push-to-start token for it, and a token that arrives while the app is stopped makes iOS start the app in the background to hand it
    /// over, outside any launch the person or a test asked for (issue #937).
    func endLeftoversAtLaunch() {
        guard marks.bool(forKey: Self.mayBeShowingKey) else { return }
        endLeftovers()
    }

    /// Waits until every queued change has reached Live Activities.
    func finishQueuedChanges() async {
        await pending?.value
    }

    /// Ends any activity this run did not start.
    private func endLeftovers() {
        enqueue { [weak self, liveActivities] in
            await liveActivities.endAll(self?.activityID)
            self?.clearMarkIfNoneShowing()
        }
    }

    private func clearMarkIfNoneShowing() {
        if activityID == nil { marks.removeObject(forKey: Self.mayBeShowingKey) }
    }

    private func enqueue(_ step: @escaping @MainActor @Sendable () async -> Void) {
        pending = Task { [previous = pending] in
            await previous?.value
            await step()
        }
    }
}

/// What `StageActivity` asks of the system's Live Activities, so its order and its launch mark can be tested without them.
struct LiveActivities: Sendable {
    var enabled: @MainActor @Sendable () -> Bool
    /// Requests an activity and answers its id, or nil when the system refused it.
    var start: @MainActor @Sendable (StageActivityAttributes, StageActivityAttributes.ContentState) -> String?
    var update: @Sendable (_ id: String, StageActivityAttributes.ContentState) async -> Void
    var end: @Sendable (_ id: String) async -> Void
    /// Ends every activity of this app except the one with that id.
    var endAll: @Sendable (_ allBut: String?) async -> Void
}

extension LiveActivities {
    /// A launch with a data root (the UI tests) gets stand-ins. A real activity outlives its test, and iOS opens the app by itself to
    /// tell it of one, which can take the place of the next run's launch and lose its arguments (issue #1297).
    static func forLaunch(hasDataRoot: Bool) -> LiveActivities { hasDataRoot ? .standIn : .system }

    static let standIn = LiveActivities(
        enabled: { true }, start: { _, _ in "stand-in" }, update: { _, _ in }, end: { _ in }, endAll: { _ in })

    // An activity is looked up by id off the main actor, so no activity value crosses between actors.
    static let system = LiveActivities(
        enabled: { ActivityAuthorizationInfo().areActivitiesEnabled },
        start: { attributes, state in
            try? Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: nil)).id
        },
        update: { id, state in
            await Activity<StageActivityAttributes>.activities.first { $0.id == id }?.update(ActivityContent(state: state, staleDate: nil))
        },
        end: { id in
            await Activity<StageActivityAttributes>.activities.first { $0.id == id }?.end(nil, dismissalPolicy: .immediate)
        },
        endAll: { id in
            for activity in Activity<StageActivityAttributes>.activities where activity.id != id {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        })
}
