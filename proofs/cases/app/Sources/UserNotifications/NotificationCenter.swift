import Foundation

// The part of UserNotifications the app's notification code names. The real one stops a program that is no app bundle, as a replay is, at its
// first call. It keeps the notifications the app plans, as the system does, and shows none: a replay reads what would come.

public protocol UNUserNotificationCenterDelegate: AnyObject {}

public enum UNAuthorizationStatus: Sendable { case notDetermined, denied, authorized }

public struct UNNotificationSettings: Sendable {
    public var authorizationStatus: UNAuthorizationStatus
}

public struct UNAuthorizationOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let badge = Self(rawValue: 1), sound = Self(rawValue: 2), alert = Self(rawValue: 4)
}

public struct UNNotificationPresentationOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let sound = Self(rawValue: 2), banner = Self(rawValue: 16)
}

public enum UNNotificationSound { case `default` }

public class UNNotificationContent {
    public var title = "", body = "", sound: UNNotificationSound?, userInfo: [AnyHashable: Any] = [:]
}
public final class UNMutableNotificationContent: UNNotificationContent { public override init() {} }

public struct UNCalendarNotificationTrigger {
    public var dateComponents: DateComponents
    public init(dateMatching: DateComponents, repeats: Bool) { dateComponents = dateMatching }
}

public struct UNNotificationRequest {
    public var identifier: String, content: UNNotificationContent, trigger: UNCalendarNotificationTrigger?
    public init(identifier: String, content: UNNotificationContent, trigger: UNCalendarNotificationTrigger?) {
        (self.identifier, self.content, self.trigger) = (identifier, content, trigger)
    }
}
public struct UNNotification { public var request: UNNotificationRequest }
public struct UNNotificationResponse { public var notification: UNNotification }

/// Called from any thread, as the system's own is.
public final class UNUserNotificationCenter: @unchecked Sendable {
    private static let center = UNUserNotificationCenter()
    public static func current() -> UNUserNotificationCenter { center }
    private let lock = NSLock()
    private var requests: [String: UNNotificationRequest] = [:]
    @MainActor public weak var delegate: (any UNUserNotificationCenterDelegate)?
    nonisolated init() {}
    /// Runs before each notification is added, as the call to the system's own process takes its time: a replay can hold one there.
    @MainActor public var beforeAdding: (@MainActor () async -> Void)?

    public func notificationSettings() async -> UNNotificationSettings { UNNotificationSettings(authorizationStatus: .authorized) }
    public func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { true }

    /// Every planned notification: a replay that stops an app and opens it again puts them back, as the system keeps them meanwhile.
    public var planned: [String: UNNotificationRequest] {
        get { lock.withLock { requests } }
        set { lock.withLock { requests = newValue } }
    }

    /// The words of each planned notification.
    public var plannedWords: [String] { lock.withLock { requests.values.map { "\($0.content.title) \($0.content.body)" } } }

    public func pendingNotificationRequests() async -> [UNNotificationRequest] { lock.withLock { Array(requests.values) } }
    public func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        lock.withLock { for id in identifiers { requests[id] = nil } }
    }
    public func add(_ request: UNNotificationRequest) async throws {
        await beforeAdding?()
        lock.withLock { requests[request.identifier] = request }
    }
    public func setBadgeCount(_ count: Int) async throws {}
}
