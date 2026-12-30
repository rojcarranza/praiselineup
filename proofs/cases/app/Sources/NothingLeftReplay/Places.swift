import Domain
import Foundation
import UserNotifications

@testable import PraiseLineup

/// A row of places.tsv: a place the app keeps something, and what each way out leaves of it.
struct PlaceRow {
    enum After: String {
        /// What is a group's leaves, and what is the person's own stays.
        case own
        /// It is as on a new phone.
        case goes
        /// It keeps what it held for the same person's next sign-in, and shows it nowhere. It leaves as another person signs in.
        case waits
        /// Nothing in it is anybody's words, and it stays as it is.
        case stays
        /// It may change, and holds nothing of a group that left.
        case changes
        /// It goes the next time the app opens.
        case launch
    }
    var place: String
    /// After Sign out with Keep my songs, after leaving a group, after a sign-in the server ended, and after the phone is erased.
    var keep: After, leave: After, ended: After, erase: After
    /// Why nothing can be in it, for the few places this program does not fill.
    var empty: String?

    /// The table: tab-separated, a header line first. `places.py` reads the same file.
    static let all: [PlaceRow] = {
        let file = ProcessInfo.processInfo.environment["PL_PLACES"]!
        return try! String(contentsOfFile: file, encoding: .utf8).split(separator: "\n").dropFirst().map { line in
            let cells = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            precondition(cells.count == 7, "places.tsv: not seven columns: \(line)")
            func after(_ cell: String) -> After {
                guard let after = After(rawValue: cell) else { fatalError("places.tsv: \(cell) is no answer: \(line)") }
                return after
            }
            let empty = cells[6].hasPrefix("empty: ") ? String(cells[6].dropFirst(7)) : nil
            return PlaceRow(place: cells[0], keep: after(cells[1]), leave: after(cells[2]), ended: after(cells[3]), erase: after(cells[4]), empty: empty)
        }
    }()
}

/// Everything a phone holds at one moment, by place, as words that read the same each time the same thing is held.
@MainActor
struct Census {
    private(set) var places: [String: String] = [:]
    /// Every field of church.json, one that holds nothing among them.
    private(set) var fields: Set<String> = []

    init(_ phone: Phone) {
        for (key, value) in phone.kept(settings: true) { add("settings \(Self.key(key))", key + " " + Self.words(value)) }
        for (key, value) in phone.kept(settings: false) { add("panel settings \(Self.key(key))", key + " " + Self.words(value)) }
        let files = FileManager.default.enumerator(atPath: phone.home.path)!.compactMap { $0 as? String }.sorted()
        for path in files {
            let url = phone.home.appendingPathComponent(path)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), !isFolder.boolValue else { continue }
            let data = try! Data(contentsOf: url)
            guard path == "store/church.json" else {
                add("file \(Self.name(path))", path + " " + Self.words(data))
                continue
            }
            do { addStore(try JSONDecoder().decode(SavedState.self, from: data)) } catch { add("file store/church.json", "unreadable \(error)") }
        }
        if let token = phone.signIn.token { add("sign-in", token) }
        if let tokens = phone.spotify.tokens { add("Spotify sign-in", "\(tokens)") }
        if let cookies = phone.pageCookies { add("a shared page's own data", cookies) }
        for page in Phone.pages where phone.web.cachedResponse(for: page) != nil { add("web answers", page.url!.path) }
        for entry in phone.paper.entries.values { add("calendar", "\(entry)") }
        if let words = phone.lock.words { add("Lock Screen", words) }
        for words in UNUserNotificationCenter.current().plannedWords { add("practice reminders", words) }
    }

    private mutating func add(_ place: String, _ words: String) { places[place, default: ""] += words + "\n" }

    private mutating func addStore(_ state: SavedState) {
        // A field that says what an empty store says holds nothing.
        for field in Mirror(reflecting: state).children {
            let name = "church.json \(field.label!)"
            switch field.value {
            case let groups as [String: ParkedGroup]:
                for part in groups.values.flatMap({ Mirror(reflecting: $0).children }) {
                    if let rows = part.value as? GroupRows { nameRows(rows, "\(name).rows") } else { fields.insert("\(name).\(part.label!)") }
                }
            case let rows as GroupRows: nameRows(rows, name)
            default: fields.insert(name)
            }
        }
        let empty = Mirror(reflecting: SavedState()).children.map { String(describing: $0.value) }
        for (field, empty) in zip(Mirror(reflecting: state).children, empty) where String(describing: field.value) != empty {
            let name = "church.json \(field.label!)"
            switch field.value {
            case let groups as [String: ParkedGroup]:
                for (id, group) in groups.sorted(by: { $0.key < $1.key }) {
                    for part in Mirror(reflecting: group).children {
                        if let rows = part.value as? GroupRows { addRows(rows, "\(name).rows") } else { addValue("\(name).\(part.label!)", part.value, id) }
                    }
                }
            case let rows as GroupRows: addRows(rows, name)
            default: addValue(name, field.value)
            }
        }
    }

    private mutating func nameRows(_ rows: GroupRows, _ name: String) {
        for part in Mirror(reflecting: rows).children { fields.insert("\(name).\(part.label!)") }
    }

    private mutating func addRows(_ rows: GroupRows, _ name: String) {
        for part in Mirror(reflecting: rows).children { addValue("\(name).\(part.label!)", part.value) }
    }

    private mutating func addValue(_ place: String, _ value: Any, _ id: String = "") {
        let words = String(describing: value)
        if !["nil", "[]", "[:]", "false"].contains(words) { add(place, id + " " + words) }
    }

    /// A setting kept for each song or date has its name without the id.
    private static func key(_ key: String) -> String {
        (DeviceKeys.songPrefixes + DeviceKeys.datePrefixes).first { key.hasPrefix($0) }.map { $0 + "*" } ?? key
    }
    private static func name(_ path: String) -> String {
        path.replacing(/[0-9A-Fa-f]{8}-[0-9A-Fa-f-]{27}/, with: "*").replacing(/\d{8}T\d{6}Z/, with: "*").replacing(/\*-\d+\./, with: "*.")
    }

    private static func words(_ value: Any) -> String {
        switch value {
        case let data as Data:
            if let json = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) { return words(json) }
            return String(decoding: data, as: UTF8.self)
        case let list as [String: Any]: return list.sorted { $0.key < $1.key }.map { "\($0.key): \(words($0.value))" }.joined(separator: "; ")
        case let list as [Any]: return list.map(words).joined(separator: ", ")
        default: return "\(value)"
        }
    }

    // MARK: Whose it is

    static let own = "own", groups = GroupsServer.groups.map(\.name)

    /// Whose things the words hold: Anna's own, or a group's, by its mark or by the id of something of it. What the app keeps under a title keeps
    /// only the title's letters, so there the mark may stand without its dash. With a space it is no mark: the catalog has a song that ends in "in"
    /// and one that begins with "Grace", and a starter song may well sing "in grace".
    private static func readOwners(_ words: String) -> Set<String> {
        let lower = words.lowercased()
        let plain = lower.filter { $0.isLetter || $0.isNumber }
        var found: Set<String> = []
        if plain.contains("mine1") || plain.contains("annasown") { found.insert(own) }
        for (name, _, letters) in marks {
            let marked = lower.contains("in-\(name)") || lower.contains("in\(name)")
            if marked || letters.contains(where: plain.contains) { found.insert(name) }
        }
        return found
    }

    /// The same for what the app's pages show, which is the text itself. An order reads the pages after each of its many restarts, and they hold
    /// every starter song's words, so these are searched as they stand.
    static func ownersOnPage(_ words: String) -> Set<String> {
        let bytes = Array(words.utf8)
        func shows(_ part: String) -> Bool { memmem(bytes, bytes.count, part, part.utf8.count) != nil }
        var found = Set(marks.filter { name, ids, _ in shows("in-\(name)") || ids.contains { shows($0) || shows($0.lowercased()) } }.map(\.0))
        if shows("mine-1") || shows("Anna's own") { found.insert(own) }
        return found
    }
    /// Each group's name and ids, and the ids as `owners` reads them.
    private static let marks = GroupsServer.groups.map { group in
        let ids = [group.id, group.song, group.date, group.post, group.team, group.place, group.tom]
        return (group.name, ids, ids.map { $0.lowercased().filter { $0 != "-" } })
    }

    /// The two readings, `readOwners` and `readPlain`, of each text met so far: hundreds of phones in an order hold the same ones.
    private static var ownersRead: [String: Set<String>] = [:], plainRead: [String: [Substring]] = [:]
    static func owners(_ words: String) -> Set<String> {
        if let read = ownersRead[words] { return read }
        let read = readOwners(words)
        ownersRead[words] = read
        return read
    }
    static func plain(_ words: String?) -> [Substring] {
        let words = words ?? ""
        if let read = plainRead[words] { return read }
        let read = readPlain(words)
        plainRead[words] = read
        return read
    }
    func owners(_ place: String) -> Set<String> { Self.owners(places[place] ?? "") }

    /// The words without their order, which a dictionary does not keep, and without the time, which differs between two phones.
    private static func readPlain(_ words: String) -> [Substring] {
        words.replacing(/\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d(\.\d+)?( \+0000|Z)?|\d{9,}(\.\d+)?/, with: "time").split { " ,[]():\n".contains($0) }
            .sorted()
    }
}
