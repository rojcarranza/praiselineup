import Domain
import Foundation
import Observation

/// The kinds of push a person can mute one by one (PRD 7.3 screen 22, tech spec 11).
enum NotificationKind: String, CaseIterable, Identifiable, Codable {
    case lineup, rota, reminder, announcement, teamPost
    var id: String { rawValue }

    func title(isBand: Bool) -> String {
        switch self {
        case .lineup: "Setlist published"
        case .rota: isBand ? "Schedule changes" : "Rota changes"
        case .reminder: "Day-before reminders"
        case .announcement: "Announcements"
        case .teamPost: isBand ? "Band posts" : "Team posts"
        }
    }

    func detail(isBand: Bool) -> String {
        switch self {
        case .lineup: isBand ? "A gig you play on has its songs" : "A Sunday you play on has its songs"
        case .rota: isBand ? "Your part in a gig changes" : "Your part on a Sunday changes"
        case .reminder: "The songs you haven't marked Ready"
        case .announcement: isBand ? "A leader posts to the band or adds an event" : "A leader posts to the team or adds an event"
        case .teamPost: isBand ? "A bandmate shares a post" : "A teammate shares a post"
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

    /// The kind a push belongs to, from the server's `kind` (`PushKind`). A post push names its post kind in `postKind`, and one sent before
    /// the server did that names it only in the alert's words ("New announcement in Sunday band"). A moved date and someone who can't make it
    /// are rota changes, and a new church event is muted with announcements, as the server mutes them. A report and a kind this build does not
    /// know answer nil, and what is not understood is never muted: a report asks a leader to review it, so no switch silences it.
    static func of(userInfo: [AnyHashable: Any]) -> NotificationKind? {
        switch PushKind(userInfo: userInfo) {
        case .lineup: return .lineup
        case .rota, .moved, .unavailable: return .rota
        case .reminder: return .reminder
        case .event: return .announcement
        case .post:
            if let post = userInfo["postKind"] as? String { return post == "announcement" ? .announcement : .teamPost }
            let alert = (userInfo["aps"] as? [String: Any])?["alert"]
            let words = (alert as? String) ?? (alert as? [String: Any])?["body"] as? String ?? ""
            return words.hasPrefix("New announcement") ? .announcement : .teamPost
        case .report, nil: return nil
        }
    }
}

/// Which kinds this person muted, and this phone's push token while they are signed in, saved on the device.
@Observable
final class NotificationSettings {
    private let defaults: UserDefaults
    private static let key = "mutedNotificationKinds"
    private static let tokenKey = "pushToken"

    private(set) var muted: Set<NotificationKind>
    /// Apple's token as the last launch knew it; `PushModel` is its only writer.
    var pushToken: String? { defaults.string(forKey: Self.tokenKey) }

    init(defaults: UserDefaults = DataRoot.defaults) {
        self.defaults = defaults
        muted = Set((defaults.stringArray(forKey: Self.key) ?? []).compactMap(NotificationKind.init))
    }

    func isMuted(_ kind: NotificationKind) -> Bool { muted.contains(kind) }

    func setMuted(_ kind: NotificationKind, _ isMuted: Bool) {
        if isMuted { muted.insert(kind) } else { muted.remove(kind) }
        defaults.set(muted.map(\.rawValue).sorted(), forKey: Self.key)
    }

    func keepPushToken(_ token: String?) { defaults.set(token, forKey: Self.tokenKey) }

    /// This device is erased (`DeviceErase`): no kind is muted, as on a new install. `PushModel.mutesChanged` tells the registration.
    func forget() {
        muted = []
        defaults.removeObject(forKey: Self.key)
        defaults.removeObject(forKey: Self.tokenKey)
    }

    /// The push is shown unless its kind is muted.
    func allows(userInfo: [AnyHashable: Any]) -> Bool {
        NotificationKind.of(userInfo: userInfo).map { !muted.contains($0) } ?? true
    }
}
