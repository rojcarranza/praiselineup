import Foundation
import os

/// The app's loggers, one category per area, all under the app's subsystem. Log key names, ids and error kinds as public; never a song's words,
/// a person's name or the text of a post.
enum PLLog {
    static let subsystem = "com.rojcarranza.praiselineup"
    static let store = Logger(subsystem: subsystem, category: "store")
    static let sync = Logger(subsystem: subsystem, category: "sync")
    static let account = Logger(subsystem: subsystem, category: "account")
    static let practice = Logger(subsystem: subsystem, category: "practice")
    static let notifications = Logger(subsystem: subsystem, category: "notifications")
    static let listen = Logger(subsystem: subsystem, category: "listen")
    static let share = Logger(subsystem: subsystem, category: "share")

    /// Runs a save that may fail and logs the failure kind; `what` is a fixed phrase, never saved text.
    static func attempt(_ what: StaticString, in log: Logger, _ work: () throws -> Void) {
        do { try work() } catch { log.error("\(what, privacy: .public) failed: \(StoreFile.describe(error), privacy: .public)") }
    }

    /// The bytes of a value to save, or nil after logging why not.
    static func encoded<T: Encodable>(_ value: T, _ what: StaticString, in log: Logger, using encoder: JSONEncoder = JSONEncoder()) -> Data? {
        do { return try encoder.encode(value) } catch {
            log.error("\(what, privacy: .public) could not be encoded: \(StoreFile.describe(error), privacy: .public)")
            return nil
        }
    }

    /// A request path with what follows `invites/` and `devices/` hidden: an invite code and a push token are neither ids nor key names.
    static func path(_ path: String) -> String {
        var hide = false
        return path.split(separator: "/", omittingEmptySubsequences: false).map { part in
            defer { hide = part == "invites" || part == "devices" }
            return hide ? "<hidden>" : String(part)
        }.joined(separator: "/")
    }
}
