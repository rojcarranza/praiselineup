/// What `PushModel` asks of the running app. A replay hands the phone its push token itself.
@MainActor
public final class UIApplication {
    public static let shared = UIApplication()
    public func registerForRemoteNotifications() {}
}

@MainActor
public protocol UIApplicationDelegate {}
