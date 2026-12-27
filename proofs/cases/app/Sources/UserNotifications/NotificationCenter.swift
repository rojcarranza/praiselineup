import Foundation

// The part of UserNotifications the app's push code names. The real one stops a program that is no app bundle, as a replay is, at its first call.
// Nothing here arrives or asks: a replay is about what the server is told, not about what the system shows.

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

public struct UNNotificationContent { public var userInfo: [AnyHashable: Any] }
public struct UNNotificationRequest { public var content: UNNotificationContent }
public struct UNNotification { public var request: UNNotificationRequest }
public struct UNNotificationResponse { public var notification: UNNotification }

@MainActor
public final class UNUserNotificationCenter {
    private static let center = UNUserNotificationCenter()
    public static func current() -> UNUserNotificationCenter { center }
    public weak var delegate: (any UNUserNotificationCenterDelegate)?
    public func notificationSettings() async -> UNNotificationSettings { UNNotificationSettings(authorizationStatus: .authorized) }
    public func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { true }
}
