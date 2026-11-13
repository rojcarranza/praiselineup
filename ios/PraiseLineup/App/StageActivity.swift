import ActivityKit
import Foundation

/// Starts, updates and ends the "now and next" Live Activity for a running stage mode (PRD 6.3). It never prompts, makes no sound and
/// needs no network, and does nothing when this person turned Live Activities off for the app, so stage mode never depends on it.
@MainActor
final class StageActivity {
    static let shared = StageActivity()

    private var activity: Activity<StageActivityAttributes>?
    /// The last queued change: each next one waits for it, so the Lock Screen ends on the song stage mode shows.
    private var pending: Task<Void, Never>?

    /// Shows song `index` of `songs`; starts the activity the first time and updates it afterwards.
    func show(groupName: String, songs: [(title: String, key: String)], index: Int) {
        guard let state = StageActivityAttributes.state(songs: songs, index: index) else { return }
        if let id = activity?.id {
            enqueue { await Self.update(id: id, to: state) }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(attributes: StageActivityAttributes(groupName: groupName),
                                         content: ActivityContent(state: state, staleDate: nil))
        endLeftovers()
    }

    /// Ends it as stage mode closes.
    func end() {
        guard let id = activity?.id else { return }
        activity = nil
        enqueue { await Self.end(id: id) }
    }

    /// Ends any activity this run did not start, such as one left on the Lock Screen when the app was stopped during stage mode.
    func endLeftovers() {
        enqueue { [weak self] in await Self.end(allBut: self?.activity?.id) }
    }

    private func enqueue(_ step: @escaping @MainActor @Sendable () async -> Void) {
        pending = Task { [previous = pending] in
            await previous?.value
            await step()
        }
    }

    // An activity is looked up by id off the main actor, so no activity value crosses between actors.
    private nonisolated static func update(id: String, to state: StageActivityAttributes.ContentState) async {
        await Activity<StageActivityAttributes>.activities.first { $0.id == id }?.update(ActivityContent(state: state, staleDate: nil))
    }

    private nonisolated static func end(id: String) async {
        await Activity<StageActivityAttributes>.activities.first { $0.id == id }?.end(nil, dismissalPolicy: .immediate)
    }

    private nonisolated static func end(allBut id: String?) async {
        for activity in Activity<StageActivityAttributes>.activities where activity.id != id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
