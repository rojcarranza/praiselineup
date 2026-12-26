import Foundation

/// A library that is no group's, by the key the server keeps its look under.
public enum LookLibrary: String, CaseIterable, Codable, Hashable, Sendable {
    case mine, catalog, songbook
}

/// One library's look as an account answer lists it, by key (`GroupIcon`, `LookColor`).
public struct LibraryLookKeys: Codable, Hashable, Sendable {
    public var library: String
    public var icon: String
    public var color: String

    public init(library: String, icon: String, color: String) {
        self.library = library
        self.icon = icon
        self.color = color
    }
}

/// The looks this person gave Mine, the catalog and the Songbook. They are kept with the account and shown from this device, so a pick shows at
/// once, with or without a connection.
///
/// Two rules hold whatever the order of picks, answers, relaunches and sign-ins:
/// - a pick made here is never replaced by an account answer that was asked for before the server had the pick;
/// - the server ends with the last pick. A pick made signed out goes to the account only where the account has no look of its own.
public struct LibraryLooks: Codable, Hashable, Sendable {
    private struct Entry: Codable, Hashable, Sendable {
        /// nil is the library's original look.
        var icon: String?
        var color: String?
        /// `clock` when this entry last changed here or was last taken by the server.
        var changed: Int
        var unsent: Bool
        /// Whose look it is; nil when it was picked signed out.
        var owner: UUID?
    }

    /// A pick on its way to the server.
    public struct Send: Hashable, Sendable {
        public let library: LookLibrary
        /// nil asks for the original look.
        public let icon: String?
        public let color: String?
        fileprivate let changed: Int
    }

    private var entries: [String: Entry] = [:]
    /// Counts the changes made here. An account answer carries the count it was asked at (`adopt`), which says what it cannot know yet.
    public private(set) var clock = 0

    public init() {}

    /// The look to draw; nil is the original look, also for a pick from a newer version that this one cannot draw.
    public func look(of library: LookLibrary) -> GroupLook? {
        guard let entry = entries[library.rawValue], let icon = entry.icon, let color = entry.color else { return nil }
        return GroupLook(iconKey: icon, colorKey: color)
    }

    /// Keeps a pick made on this device by `person`, nil when signed out; a nil look goes back to the original.
    public mutating func pick(_ look: GroupLook?, for library: LookLibrary, by person: UUID?) {
        clock += 1
        if look == nil, person == nil {
            entries[library.rawValue] = nil
            return
        }
        entries[library.rawValue] = Entry(icon: look?.icon.rawValue, color: look?.color.key, changed: clock, unsent: true, owner: person)
    }

    /// The next pick of `person` that the server has not taken, leaving out the libraries already tried.
    public func next(for person: UUID, after tried: Set<LookLibrary> = []) -> Send? {
        for library in LookLibrary.allCases where !tried.contains(library) {
            guard let entry = entries[library.rawValue], entry.unsent, entry.owner == person else { continue }
            return Send(library: library, icon: entry.icon, color: entry.color, changed: entry.changed)
        }
        return nil
    }

    /// The server took `send`. A pick made since stays unsent. The count moves on, so an answer asked for while this was on its way is not
    /// taken: it may have been written before the server had the pick.
    public mutating func sent(_ send: Send) {
        guard entries[send.library.rawValue]?.changed == send.changed else { return }
        clock += 1
        entries[send.library.rawValue]?.unsent = false
        entries[send.library.rawValue]?.changed = clock
    }

    /// The account answered with its looks, asked for when `clock` was `asked`. nil is a server that keeps no looks yet and changes nothing.
    public mutating func adopt(_ answer: [LibraryLookKeys]?, asked: Int, for person: UUID) {
        guard let answer else { return }
        for library in LookLibrary.allCases {
            if let entry = entries[library.rawValue], entry.unsent || entry.changed > asked { continue }
            take(answer, library, for: person)
        }
    }

    /// `person` signed in, and the account answered with its looks. Their own unsent picks stay, another person's looks leave, and a pick made
    /// signed out becomes theirs where the account has no look for that library.
    public mutating func signedIn(_ person: UUID, _ answer: [LibraryLookKeys]?) {
        for library in LookLibrary.allCases {
            let entry = entries[library.rawValue]
            if let entry, entry.unsent, entry.owner == person { continue }
            if let entry, entry.unsent, entry.owner == nil, !(answer ?? []).contains(where: { $0.library == library.rawValue }) {
                entries[library.rawValue]?.owner = person
                continue
            }
            if answer == nil, entry?.owner == person { continue }
            take(answer ?? [], library, for: person)
        }
    }

    /// Every library shows its original look again.
    public mutating func clear() {
        clock += 1
        entries = [:]
    }

    /// A library the answer does not list keeps an entry with no look, not no entry: its count turns away an older answer that arrives later.
    private mutating func take(_ answer: [LibraryLookKeys], _ library: LookLibrary, for person: UUID) {
        let found = answer.first { $0.library == library.rawValue }
        entries[library.rawValue] = Entry(icon: found?.icon, color: found?.color, changed: clock, unsent: false, owner: person)
    }
}
