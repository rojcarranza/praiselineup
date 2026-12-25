import Foundation
import os

/// The app's loggers, one category per area, all under the app's subsystem. Log key names, ids and error kinds as public; never a song's words,
/// a person's name or the text of a post.
public enum PLLog: Sendable {
    public static let subsystem = "com.rojcarranza.praiselineup"
    public static let store = Logger(subsystem: subsystem, category: "store")
    public static let sync = Logger(subsystem: subsystem, category: "sync")
    public static let account = Logger(subsystem: subsystem, category: "account")
    public static let practice = Logger(subsystem: subsystem, category: "practice")
    public static let notifications = Logger(subsystem: subsystem, category: "notifications")
    public static let listen = Logger(subsystem: subsystem, category: "listen")
    public static let share = Logger(subsystem: subsystem, category: "share")

    /// Runs a save that may fail and logs the failure kind; `what` is a fixed phrase, never saved text.
    public static func attempt(_ what: StaticString, in log: Logger, _ work: () throws -> Void) {
        do { try work() } catch { log.error("\(what, privacy: .public) failed: \(PLLog.describe(error), privacy: .public)") }
    }

    /// The bytes of a value to save, or nil after logging why not.
    public static func encoded<T: Encodable>(_ value: T, _ what: StaticString, in log: Logger, using encoder: JSONEncoder = JSONEncoder()) -> Data? {
        do { return try encoder.encode(value) } catch {
            log.error("\(what, privacy: .public) could not be encoded: \(PLLog.describe(error), privacy: .public)")
            return nil
        }
    }

    /// Which field failed and why, such as `typeMismatch at prefs.hymn-1.capo: Expected to decode Int but found a string instead.`
    /// It is logged as public so it can be read from a device's logs: the path holds key names and song or group ids, and Foundation's
    /// descriptions name types and enum values, not the words of a song or a person's name.
    public static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        let kind: String
        let context: DecodingError.Context
        switch error {
        case .typeMismatch(_, let c): (kind, context) = ("typeMismatch", c)
        case .valueNotFound(_, let c): (kind, context) = ("valueNotFound", c)
        case .keyNotFound(let key, let c): (kind, context) = ("keyNotFound \(key.stringValue)", c)
        case .dataCorrupted(let c): (kind, context) = ("dataCorrupted", c)
        @unknown default: return String(describing: error)
        }
        let keys = context.codingPath.map(\.stringValue)
        let place = keys.isEmpty ? "the top level" : keys.joined(separator: ".")
        return "\(kind) at \(place): \(context.debugDescription)"
    }

    /// A request path with what follows `invites/` and `devices/` hidden: an invite code and a push token are neither ids nor key names.
    public static func path(_ path: String) -> String {
        var hide = false
        return path.split(separator: "/", omittingEmptySubsequences: false).map { part in
            defer { hide = part == "invites" || part == "devices" }
            return hide ? "<hidden>" : String(part)
        }.joined(separator: "/")
    }
}
