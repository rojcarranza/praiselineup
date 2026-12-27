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

/// The kinds of push the server sends, read once from a payload's `kind` (backend `PushKind`, the same raw values). A kind this build
/// does not know reads as nil: it is never muted and a tap opens Groups (the device's own practice reminder opens the first tab).
/// Both questions a kind answers, which switch mutes it
/// (`NotificationKind.of`) and where a tap goes (`PushDestination.init`), switch over this enum with no default, so a kind added here
/// does not compile until both say what it means. The server's saved payloads (`PushPayloads/`) are checked against both in `PushKindTests`.
enum PushKind: String, CaseIterable {
    case post, lineup, rota, unavailable, moved, reminder, report, event

    init?(userInfo: [AnyHashable: Any]) {
        guard let raw = userInfo["kind"] as? String, let kind = PushKind(rawValue: raw) else { return nil }
        self = kind
    }
}

/// Where a tapped push goes. The server's payload names the kind, the team and, for a date, the date's id (backend `PushPayload`).
enum PushDestination: Equatable {
    /// Home or Groups, for a new post, a published setlist or rota change that names no date, or a kind this build does not know.
    case section(AppSection)
    /// "A post was reported": the leader's review list, on Members, in the group whose team the push names.
    case reports(team: UUID?)
    /// "Setlist published", "Rota changed", "Someone can't make it", "Schedule changed" or the day-before reminder: that date's own page, in the group that holds it.
    case date(String, team: UUID?)
    /// "New event in Riverside Church": that event's page, in the church the push names.
    case event(String, church: UUID?)

    init(userInfo: [AnyHashable: Any]) {
        let team = (userInfo["teamID"] as? String).flatMap(UUID.init(uuidString:))
        switch PushKind(userInfo: userInfo) {
        case .report:
            self = .reports(team: team)
        case .event:
            // The app keeps a server event under `UUID.uuidString`, whatever case the payload spells it in.
            let church = (userInfo["churchID"] as? String).flatMap(UUID.init(uuidString:))
            if let raw = userInfo["eventID"] as? String, let id = UUID(uuidString: raw) {
                self = .event(id.uuidString, church: church)
            } else {
                self = .section(.lineup)
            }
        case .moved, .reminder, .lineup, .rota, .unavailable:
            // A date's push opens that date's page: a published setlist, a rota change, someone who can't make it, a moved date and the day-before
            // reminder all name it. The app keeps a server date under `UUID.uuidString`, whatever case the payload spells it in; any other id as it is.
            if let raw = userInfo["sundayID"] as? String, !raw.isEmpty {
                self = .date(UUID(uuidString: raw)?.uuidString ?? raw, team: team)
            } else {
                self = .section(.lineup)
            }
        case .post:
            self = .section(.team)
        case nil:
            // The daily practice reminder is made on this device, not sent by the server: it opens the first tab, where Today's practice is.
            self = .section((userInfo["kind"] as? String) == PracticeReminder.kind ? .lineup : .team)
        }
    }

    var section: AppSection {
        switch self {
        case .section(let section): section
        case .reports: .team
        case .date, .event: .lineup
        }
    }

    /// The page inside the section, which the screen showing that section opens.
    var page: PushPage? {
        switch self {
        case .section: nil
        case .reports: .reports
        case .date(let id, _): .date(id)
        case .event(let id, _): .event(id)
        }
    }

    var team: UUID? {
        switch self {
        case .section: nil
        case .reports(let team), .date(_, let team): team
        case .event: nil
        }
    }

    /// The church an event push names, for a church that is not open.
    var church: UUID? { if case .event(_, let church) = self { church } else { nil } }

    var date: String? { if case .date(let id, _) = self { id } else { nil } }
}

/// A page a tapped push opens inside its section; the screen that shows it takes it and clears it.
enum PushPage: Equatable {
    case reports
    case date(String)
    case event(String)
}

/// Push on this phone (backend piece 7): asking permission, giving Apple's token to the server, hiding muted kinds while the
/// app is open, and fetching when a push arrives or is tapped. Pushes name only the team and the kind, never a post; a day-before
/// reminder carries song ids, which the notification extension names from `ReminderSongs`.
@Observable
@MainActor
final class PushModel: NSObject, UNUserNotificationCenterDelegate {
    enum Access: Equatable { case unknown, notDetermined, denied, allowed }

    let settings: NotificationSettings
    private(set) var access: Access = .unknown
    /// What the server knows of this phone's registration; `handle(_:)` is the only writer.
    private(set) var device: PushDevice
    /// Apple's token for this phone, as the server reads it: lowercase hex.
    var deviceToken: String? { device.token }
    /// The signed-in person's client, read when a register goes out.
    var client: (() -> APIClient)?
    /// Where a tapped push goes; the root view takes it, opens its group and section, and hands its page on.
    var opened: PushDestination?
    /// Stage mode is playing: nothing of ours shows over the chart, no banner and no sound; the app still fetches.
    var holdsStage = false
    /// The page a tapped push opens inside its section: the review list or a date's page.
    var page: PushPage?
    /// Runs when a push arrives or is tapped: fetches what changed.
    var onPush: (() async -> Void)?

    /// `signedIn`: the app is opened with a sign-in it already held. Only then is the token kept from an earlier launch this phone's own: a
    /// backup carries the app's settings to another phone, and never the sign-in.
    init(settings: NotificationSettings = NotificationSettings(), signedIn: Bool = false) {
        self.settings = settings
        device = PushDevice(muted: settings.muted.map(\.rawValue).sorted(), token: signedIn ? settings.pushToken : nil)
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
        let token = data.map { String(format: "%02x", $0) }.joined()
        Task { await handle(.token(token)) }
    }

    /// The muted kinds as the server takes them.
    func mutesChanged() async { await handle(.mutesChanged(settings.muted.map(\.rawValue).sorted())) }

    /// The calls on their way, with every call their answers lead to.
    private var running: Task<Void, Never>?

    /// Moves the registration one step and makes the calls that step asks for, one after another. A sign-out returns only once
    /// the calls on their way, and the unregister they lead to, have been tried, so the session it ends is still live for them.
    func handle(_ event: PushDevice.Event) async {
        let (next, calls) = device.after(event)
        device = next
        keepToken(after: event)
        guard !calls.isEmpty else {
            if case .signedOut = event, let running { await running.value }
            return
        }
        let task = Task { for call in calls { if let answer = await run(call) { await handle(answer) } } }
        running = task
        await task.value
        if running == task { running = nil }
    }

    /// A sign-out in an app just opened again needs the token before Apple has given it to this launch.
    private func keepToken(after event: PushDevice.Event) {
        switch event {
        case .signedIn, .token: if device.signedIn { settings.keepPushToken(device.token) }
        case .signedOut, .sessionGone: settings.keepPushToken(nil)
        case .mutesChanged, .appActive, .putDone, .putFailed, .deleteDone, .deleteFailed: break
        }
    }

    /// Makes one call; the event is the server's answer, for a call the registration waits on.
    private func run(_ call: PushDevice.Call) async -> PushDevice.Event? {
        guard let client = client?() else {
            switch call {
            case .put(let token, let muted): return .putFailed(token: token, muted: muted)
            case .delete: return .deleteFailed(retry: true)
            case .endSession: return nil
            }
        }
        switch call {
        case .put(let token, let muted):
            do {
                try await client.run(.put, "devices/\(token)", body: DeviceBody(environment: DeviceBody.environment, muted: muted))
                return .putDone(token: token, muted: muted)
            } catch { return .putFailed(token: token, muted: muted) }
        case .delete(let token, let session):
            // The old person's session, kept in memory only until this request lands.
            var ending = client
            ending.token = { session }
            do {
                try await ending.run(.delete, "devices/\(token)")
                return .deleteDone
            } catch let error as APIError {
                // A refusal means the session is gone or the row is: sending it again cannot help.
                return .deleteFailed(retry: error.isOffline || (error.status ?? 500) >= 500)
            } catch { return .deleteFailed(retry: true) }
        case .endSession(let session):
            await client.endSession(session)
            return nil
        }
    }

    // MARK: Arrival

    /// A push while the app is open: shown as a banner unless its kind is muted, and the app fetches either way.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions
    {
        // A push's userInfo is a property list nobody changes after it arrives; the system does not mark it Sendable.
        nonisolated(unsafe) let userInfo = notification.request.content.userInfo
        return await present(userInfo: userInfo)
    }

    func present(userInfo: [AnyHashable: Any]) -> UNNotificationPresentationOptions {
        Task { await onPush?() }
        return !holdsStage && settings.allows(userInfo: userInfo) ? [.banner, .sound] : []
    }

    /// A tap on a push opens the part of the app it is about. The system's completion runs on the main thread: called from a
    /// background thread, as the async form of this method does, UIKit stops the app when the tap brings it to the front.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // The payload and the system's completion are used once, on the main actor; neither is marked Sendable.
        nonisolated(unsafe) let userInfo = response.notification.request.content.userInfo
        nonisolated(unsafe) let done = completionHandler
        Task { @MainActor in
            open(userInfo: userInfo)
            done()
        }
    }

    /// What a tap does; `-plOpenPush` calls it at launch for tests and pictures.
    func open(userInfo: [AnyHashable: Any]) {
        opened = PushDestination(userInfo: userInfo)
        Task { await onPush?() }
    }
}

/// Gives the phone's token to `PushModel`; SwiftUI has no callback for it.
final class PushAppDelegate: NSObject, UIApplicationDelegate {
    @MainActor static weak var push: PushModel?

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in Self.push?.didRegister(deviceToken: deviceToken) }
    }
}
