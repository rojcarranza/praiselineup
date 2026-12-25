import AppIntents
import Domain
import SwiftUI
import UserNotifications

/// What the Stage Focus asks of the app while it is on (PRD 6.1 F, TECH-SPEC 10): open to stage mode and hide feed badges.
/// iOS lets an app react to a Focus but never turn one on, so the person turns it on themselves or with the Shortcuts
/// automation that Settings > Stage Focus setup walks them through.
@MainActor @Observable
final class StageFocusState {
    static let shared = StageFocusState()

    private let defaults: UserDefaults
    private let clock: () -> Date
    private static let key = "stageFocus"
    private static let onTimeKey = "stageFocusOnTime"
    private static let staleThreshold: TimeInterval = 12 * 60 * 60

    /// True while the person's Stage Focus is on.
    private(set) var isOn: Bool
    /// What the person chose on the filter: open stage mode when the Focus turns on.
    private(set) var opensStage: Bool
    /// What the person chose on the filter: hide the feed's new-post badges.
    private(set) var hidesBadges: Bool

    init(defaults: UserDefaults = DataRoot.defaults, clock: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.clock = clock
        let saved = defaults.dictionary(forKey: Self.key)
        var shouldBeOn = saved?["on"] as? Bool ?? false
        if shouldBeOn {
            if let onTime = defaults.object(forKey: Self.onTimeKey) as? Date {
                let age = clock().timeIntervalSince(onTime)
                if age > Self.staleThreshold {
                    shouldBeOn = false
                }
            } else {
                shouldBeOn = false
            }
        }
        isOn = shouldBeOn
        opensStage = saved?["opensStage"] as? Bool ?? Self.opensStageUntilTold
        hidesBadges = saved?["hidesBadges"] as? Bool ?? Self.hidesBadgesUntilTold
    }

    private static let opensStageUntilTold = true, hidesBadgesUntilTold = true

    /// This device is erased (`DeviceErase`): the app keeps nothing of the Focus, as on a new install. The filter's own choices live in iOS
    /// Settings, which hands them over again when the Focus next turns on or off.
    func forget() {
        isOn = false
        opensStage = Self.opensStageUntilTold
        hidesBadges = Self.hidesBadgesUntilTold
        defaults.removeObject(forKey: Self.key)
        defaults.removeObject(forKey: Self.onTimeKey)
    }

    /// Badges the app shows for new feed posts: none while the Focus is on and the person kept "Hide feed badges".
    func badge(_ count: Int) -> Int { isOn && hidesBadges ? 0 : count }

    /// The Focus turned on, with the filter's choices. Returns true when stage mode should open now.
    @discardableResult
    func turnOn(opensStage: Bool, hidesBadges: Bool) -> Bool {
        let wasOn = isOn
        isOn = true
        self.opensStage = opensStage
        self.hidesBadges = hidesBadges
        defaults.set(clock(), forKey: Self.onTimeKey)
        save()
        return opensStage && !wasOn
    }

    func turnOff() {
        guard isOn else { return }
        isOn = false
        defaults.removeObject(forKey: Self.onTimeKey)
        save()
    }

    private func save() {
        defaults.set(["on": isOn, "opensStage": opensStage, "hidesBadges": hidesBadges], forKey: Self.key)
    }
}

/// The Stage Focus filter: Settings > Focus > Stage > Focus Filters > PraiseLineup.
struct StageFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Stage Focus"
    static let description = IntentDescription("While this Focus is on, PraiseLineup can open in stage mode and hide new-post badges.")

    // Both default to off: iOS runs the filter with its default values when the Focus ends, so a filter with both off
    // reads as "the Focus is not on", and a person who switches either one on has chosen what the Focus does.
    @Parameter(title: "Open stage mode", default: false)
    var opensStage: Bool

    @Parameter(title: "Hide feed badges", default: false)
    var hidesBadges: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "Stage Focus", subtitle: opensStage ? (hidesBadges ? "Stage mode, no badges" : "Stage mode") : (hidesBadges ? "No badges" : "No changes"))
    }

    @MainActor func perform() async throws -> some IntentResult {
        let state = StageFocusState.shared
        if opensStage || hidesBadges {
            if state.turnOn(opensStage: opensStage, hidesBadges: hidesBadges) { StageRequest.shared.request() }
            if hidesBadges { Task { try? await UNUserNotificationCenter.current().setBadgeCount(0) } }
        } else {
            state.turnOff()
        }
        return .result()
    }
}
