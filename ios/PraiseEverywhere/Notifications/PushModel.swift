import Foundation
import Observation
import UIKit
import UserNotifications

/// What the server's `PUT /devices/{token}` takes: which Apple push service this build talks to, and the kinds this person muted.
struct DeviceBody: Encodable {
    var environment: String
    var muted: [String]

    /// A debug build is signed with the development push entitlement, a release build with the production one.
    static var environment: String {
        #if DEBUG
        "sandbox"
        #else
        "production"
        #endif
    }
}

/// Push on this phone (backend piece 7): asking permission, giving Apple's token to the server, hiding muted kinds while the
/// app is open, and fetching when a push arrives or is tapped. Pushes name only the team and the kind, never a post.
@Observable
@MainActor
final class PushModel: NSObject, UNUserNotificationCenterDelegate {
    enum Access: Equatable { case unknown, notDetermined, denied, allowed }

    let settings: NotificationSettings
    private(set) var access: Access = .unknown
    /// Apple's token for this phone, as the server reads it: lowercase hex.
    private(set) var deviceToken: String?
    /// Where a tapped push goes; the shell takes it and clears it.
    var opened: AppSection?
    /// Runs when a push arrives or is tapped: fetches what changed.
    var onPush: (() async -> Void)?
    private var registered: String?

    init(settings: NotificationSettings = NotificationSettings()) {
        self.settings = settings
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    // MARK: Permission

    func refreshAccess() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        switch status {
        case .notDetermined: access = .notDetermined
        case .denied: access = .denied
        default:
            access = .allowed
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    /// Asks once; a person who said no is sent to the Settings app by the screen instead.
    func turnOn() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refreshAccess()
    }

    // MARK: The server

    func didRegister(deviceToken data: Data) {
        deviceToken = data.map { String(format: "%02x", $0) }.joined()
    }

    /// Gives the server this phone's token and muted kinds, again whenever either changes. Does nothing without a token.
    func register(using api: APIClient) async {
        guard let token = deviceToken else { return }
        let body = DeviceBody(environment: DeviceBody.environment, muted: settings.muted.map(\.rawValue).sorted())
        let signature = "\(token) \(body.muted)"
        guard registered != signature else { return }
        do {
            try await api.run(.put, "devices/\(token)", body: body)
            registered = signature
        } catch {}
    }

    /// Stops push to this phone for the person who was signed in; `api` still holds their session.
    func unregister(using api: APIClient) {
        guard let token = deviceToken else { return }
        registered = nil
        Task { try? await api.run(.delete, "devices/\(token)") }
    }

    // MARK: Arrival

    /// A push while the app is open: shown as a banner unless its kind is muted, and the app fetches either way.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // A push's userInfo is a property list nobody changes after it arrives; the system does not mark it Sendable.
        nonisolated(unsafe) let userInfo = notification.request.content.userInfo
        return await present(userInfo: userInfo)
    }

    private func present(userInfo: [AnyHashable: Any]) -> UNNotificationPresentationOptions {
        Task { await onPush?() }
        return settings.allows(userInfo: userInfo) ? [.banner, .sound] : []
    }

    /// A tap on a push opens the part of the app it is about.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        nonisolated(unsafe) let userInfo = response.notification.request.content.userInfo
        await open(userInfo: userInfo)
    }

    private func open(userInfo: [AnyHashable: Any]) {
        opened = Self.section(for: userInfo)
        Task { await onPush?() }
    }

    static func section(for userInfo: [AnyHashable: Any]) -> AppSection {
        switch NotificationKind.of(userInfo: userInfo) {
        case .lineup, .rota: .sunday
        default: .team
        }
    }
}

/// Gives the phone's token to `PushModel`; SwiftUI has no callback for it.
final class PushAppDelegate: NSObject, UIApplicationDelegate {
    @MainActor static weak var push: PushModel?

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in Self.push?.didRegister(deviceToken: deviceToken) }
    }
}
