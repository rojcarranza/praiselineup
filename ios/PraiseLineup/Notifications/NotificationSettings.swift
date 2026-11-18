import Foundation
import Observation

/// The kinds of push a person can mute one by one (PRD 7.3 screen 22, tech spec 11).
enum NotificationKind: String, CaseIterable, Identifiable, Codable {
    case lineup, rota, reminder, announcement, teamPost
    var id: String { rawValue }

    var title: String {
        switch self {
        case .lineup: "Setlist published"
        case .rota: "Rota changes"
        case .reminder: "Day-before reminders"
        case .announcement: "Announcements"
        case .teamPost: "Team posts"
        }
    }

    var detail: String {
        switch self {
        case .lineup: "A Sunday you play on has its songs"
        case .rota: "Your part on a Sunday changes"
        case .reminder: "The songs you haven't marked Ready"
        case .announcement: "A leader posts to the team"
        case .teamPost: "A teammate shares a post"
        }
    }

    var icon: String {
        switch self {
        case .lineup: "list-music"
        case .rota: "users"
        case .reminder: "calendar-check"
        case .announcement: "megaphone"
        case .teamPost: "sticky-note"
        }
    }

    /// The kind a push belongs to. The server sends `kind` ("post", "lineup", "rota", "unavailable", "moved", "reminder", "report" or "event"); a post push names its post kind in
    /// `postKind`, and one sent before the server did that names it only in the alert's words ("New announcement in Sunday band").
    /// A moved date and someone who can't make it are rota changes, as the server mutes them. Anything else answers nil, and what is not understood is never muted:
    /// a report asks a leader to review it, so no switch silences it.
    static func of(userInfo: [AnyHashable: Any]) -> NotificationKind? {
        switch userInfo["kind"] as? String {
        case "lineup": return .lineup
        case "rota", "moved", "unavailable": return .rota
        case "reminder": return .reminder
        // A new church event is muted with announcements, as the server mutes it.
        case "event": return .announcement
        case "post":
            if let post = userInfo["postKind"] as? String { return post == "announcement" ? .announcement : .teamPost }
            let alert = (userInfo["aps"] as? [String: Any])?["alert"]
            let words = (alert as? String) ?? (alert as? [String: Any])?["body"] as? String ?? ""
            return words.hasPrefix("New announcement") ? .announcement : .teamPost
        default: return nil
        }
    }
}

/// Which kinds this person muted, saved on the device.
@Observable
final class NotificationSettings {
    private let defaults: UserDefaults
    private static let key = "mutedNotificationKinds"

    private(set) var muted: Set<NotificationKind>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        muted = Set((defaults.stringArray(forKey: Self.key) ?? []).compactMap(NotificationKind.init))
    }

    func isMuted(_ kind: NotificationKind) -> Bool { muted.contains(kind) }

    func setMuted(_ kind: NotificationKind, _ isMuted: Bool) {
        if isMuted { muted.insert(kind) } else { muted.remove(kind) }
        defaults.set(muted.map(\.rawValue).sorted(), forKey: Self.key)
    }

    /// The push is shown unless its kind is muted.
    func allows(userInfo: [AnyHashable: Any]) -> Bool {
        NotificationKind.of(userInfo: userInfo).map { !muted.contains($0) } ?? true
    }
}
