import CryptoKit
import Domain
import Foundation

/// The only anonymous usage signals the app sends (PRD 10, tech spec 14). A signal is one of these cases and nothing else: the
/// type has no title, text, name or id to fill in, so a call site cannot add one. The `screen` of a screen-opened signal is
/// one of the app's own section names, never what is on it.
enum AnalyticsSignal: Equatable, Sendable {
    case screenOpened(AnalyticsScreen)
    case practiceStarted(AnalyticsPractice, AnalyticsPracticeContext)
    case stageModeUsed
    case setlistPublished

    var type: String {
        switch self {
        case .screenOpened: "PraiseLineup.screenOpened"
        case .practiceStarted: "PraiseLineup.practiceStarted"
        case .stageModeUsed: "PraiseLineup.stageModeUsed"
        case .setlistPublished: "PraiseLineup.setlistPublished"
        }
    }

    /// Fixed words only.
    var payload: [String: String] {
        switch self {
        case .screenOpened(let screen): ["screen": screen.rawValue]
        case .practiceStarted(let tool, let context): ["tool": tool.rawValue, "group": context.group.rawValue, "nextDate": context.nextDate.rawValue]
        case .stageModeUsed, .setlistPublished: [:]
        }
    }
}

enum AnalyticsScreen: String, CaseIterable, Sendable { case sunday, library, tools, team, settings }
/// Where practice started. `metronome` is the Tools metronome, the one value sent before the other starts were counted, so it keeps its word.
/// `loop` is a section looped on the song page and `ladder` the tempo ladder turned on inside that loop (`PracticeLoop`).
enum AnalyticsPractice: String, CaseIterable, Sendable { case songClick, backingBand, metronome, tuner, loop, ladder }

/// Sends signals to TelemetryDeck's HTTP intake (no SDK, so nothing is added to a signal that is not listed above). The person is
/// a random number made on this install and hashed here: it is tied to no account, name or advertising id. Signals
/// leave the phone only while a person is signed in, as diagnostics do: Just me keeps everything on the device (PRD 10).
final class Analytics: @unchecked Sendable {
    static let shared: Analytics = {
        if let echo = echoEndpoint {
            return Analytics(appID: "local-check", signedIn: { SessionMirror.shared.isSignedIn }) { await Analytics.post($0, to: echo) }
        }
        return Analytics(appID: Analytics.configuredAppID, signedIn: { SessionMirror.shared.isSignedIn }) { await Analytics.post($0, to: endpoint) }
    }()
    static let endpoint = URL(string: "https://nom.telemetrydeck.com/v2/")!

    /// `-plAnalyticsEcho <url>` (Debug builds only) sends the signals to that address instead of TelemetryDeck, under a stand-in app id and
    /// even in a test launch, so a UI test can read what the app would send. Signed out, nothing is sent, as always.
    static var echoEndpoint: URL? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "plAnalyticsEcho").flatMap(URL.init(string:))
        #else
            nil
        #endif
    }
    private static let installKey = "plAnalyticsInstall"

    typealias Send = @Sendable (_ body: Data) async -> Void
    private let appID: String
    private let send: Send
    private let signedIn: @Sendable () -> Bool
    private let defaults: UserDefaults
    private var session = UUID().uuidString
    private let lock = NSLock()
    private var enabled: Bool
    private var lastScreen: AnalyticsScreen?

    /// Without an app id (the project's `TelemetryDeck.local.xcconfig`) or while `enabled` is false, nothing is sent.
    init(appID: String, enabled: Bool = true, defaults: UserDefaults = DataRoot.defaults, signedIn: @escaping @Sendable () -> Bool, send: @escaping Send) {
        self.appID = appID
        self.signedIn = signedIn
        self.enabled = enabled && !appID.isEmpty
        self.defaults = defaults
        self.send = send
    }

    static var configuredAppID: String {
        (Bundle.main.object(forInfoDictionaryKey: "PLTelemetryDeckAppID") as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    /// Off in tests and routed launches (pictures), which must send nothing, except to a `-plAnalyticsEcho` listener in a Debug build.
    func disable() { lock.withLock { enabled = false } }

    /// This device is erased (`DeviceErase`): the install's random number is forgotten and the session ends, so the next signal counts
    /// as a new install's and nothing ties it to the person before.
    func forgetInstall() {
        lock.withLock {
            defaults.removeObject(forKey: Self.installKey)
            session = UUID().uuidString
            lastScreen = nil
        }
    }

    func signal(_ signal: AnalyticsSignal) {
        guard let body = body(for: signal) else { return }
        post(body)
    }

    /// A screen-opened signal once per change of screen, not on every redraw. A screen opened while signals are off is not
    /// remembered, so it counts when it is next opened with them on.
    func screenOpened(_ screen: AnalyticsScreen) {
        guard let body = body(for: .screenOpened(screen)) else { return }
        let changed = lock.withLock { () -> Bool in
            defer { lastScreen = screen }
            return lastScreen != screen
        }
        if changed { post(body) }
    }

    private func post(_ body: Data) {
        let send = send
        Task.detached(priority: .utility) { await send(body) }
    }

    /// The JSON the intake takes, or nil when signals are off or no one is signed in.
    func body(for signal: AnalyticsSignal) -> Data? {
        guard lock.withLock({ enabled }), signedIn() else { return nil }
        let (user, session) = lock.withLock { (clientUser, session) }
        let entry: [String: Any] = [
            "appID": appID, "clientUser": user, "sessionID": session, "type": signal.type, "payload": signal.payload,
        ]
        return try? JSONSerialization.data(withJSONObject: [entry])
    }

    private var clientUser: String {
        let id: String
        if let saved = defaults.string(forKey: Self.installKey) {
            id = saved
        } else {
            id = UUID().uuidString
            defaults.set(id, forKey: Self.installKey)
        }
        return SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func post(_ body: Data, to url: URL) async {
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        _ = try? await URLSession.shared.data(for: request)
    }
}
