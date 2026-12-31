import Domain
import Foundation

/// Empty files in a folder beside church.json, one for each group this phone holds and one for each person it holds them for. A phone with no
/// free space refuses every write, so a new church.json cannot say who left; a delete needs no space. So whoever leaves is taken off here
/// first, and that delete is the moment they are gone: a launch that finds the old church.json forgets everybody whose mark is missing
/// (`SavedState.forgetUnmarked`). The folder itself says this phone has a store: church.json missing beside it means Start over was cut short.
struct HeldMarks {
    static let folderName = "church-held"
    private let folder: URL
    /// The marks on the disk; nil when they could not be read, so nobody is taken as gone.
    private(set) var made: Set<String>?
    var isInUse: Bool { FileManager.default.fileExists(atPath: folder.path) }

    init(beside file: URL) {
        folder = file.deletingLastPathComponent().appendingPathComponent(Self.folderName, isDirectory: true)
        made = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)).map(Set.init)
    }

    static func group(_ id: String) -> String { "group-\(id)" }
    static func person(_ id: UUID) -> String { "person-\(id.uuidString)" }

    /// People go first: with their mark gone, all of theirs is, wherever the app is stopped.
    mutating func remove(_ marks: Set<String>) {
        for mark in marks.sorted(by: >) where made?.contains(mark) == true {
            PLLog.attempt("Taking a mark off", in: PLLog.store) { try FileManager.default.removeItem(at: folder.appendingPathComponent(mark)) }
            made?.remove(mark)
        }
    }

    /// Makes the ones that are missing. One that cannot be made is not in `made`, and church.json then says nothing of it.
    mutating func add(_ marks: Set<String>) {
        guard made?.isSuperset(of: marks) != true else { return }
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch { return }
        for mark in marks.subtracting(made ?? []) where FileManager.default.createFile(atPath: folder.appendingPathComponent(mark).path, contents: nil) {
            made = (made ?? []).union([mark])
        }
        if made == nil { made = [] }
    }

    mutating func removeAll() {
        made = nil
        guard isInUse else { return }
        PLLog.attempt("Taking the marks off", in: PLLog.store) { try FileManager.default.removeItem(at: folder) }
    }
}

extension SavedState {
    /// The marks this state asks for: every group on the phone, and every person who is signed in or whose groups wait here.
    var holders: Set<String> {
        var marks = Set(groups.keys.map(HeldMarks.group))
        var people = groups.values.compactMap(\.owner)
        if let person { people.append(person.user.id) }
        if case .ended(let user) = session { people.append(user) }
        marks.formUnion(people.map(HeldMarks.person))
        return marks
    }

    /// Forgets everybody church.json says had a mark that is not there any more: a person as signing out for good does, a group as leaving it does.
    mutating func forgetUnmarked(_ made: Set<String>?) {
        guard let made else { return }
        let gone = Set(marks).subtracting(made)
        // Signed in, or the one whose sign-in the server ended: whoever left by choice goes the same way.
        if let me = settingsOwner, gone.contains(HeldMarks.person(me)) { signOutForGood() }
        for (id, group) in groups where gone.contains(HeldMarks.group(id)) || group.owner.map({ gone.contains(HeldMarks.person($0)) }) == true {
            forgetGroup(id)
        }
    }

    mutating func forgetGroup(_ id: String) {
        if id == openGroupID?.uuidString { forgetOpenGroup() }
        groups[id] = nil
        groupGuide[id] = nil
    }

    /// What the phone holds by id, the songs every phone has among them: whatever else is kept for another id belongs to nothing here.
    var heldThings: HeldThings {
        var things = HeldThings(songs: Set(SampleGroup.bundled.map(\.id) + ownSongs.map(\.id)), dates: [], groups: Set(groups.keys))
        for rows in groups.values.map(\.rows) + [looseRows] {
            things.songs.formUnion(rows.songs.map(\.id) + (rows.sync?.catalog ?? []).map(\.id) + (rows.sync?.starters ?? []).map(\.id))
            things.dates.formUnion((rows.services ?? []).map(\.id))
        }
        things.dates.formUnion(groups.values.flatMap(\.dates).map(\.id))
        return things
    }

    /// A group has left: what the person made of its songs, their drawings, line notes, saved versions and settings, leaves with it.
    mutating func forgetMarksOfNoSong() {
        let songs = heldThings.songs
        forgetMarks(exceptOn: songs.contains)
    }
}

/// The ids of the songs, dates and groups on this phone.
struct HeldThings {
    var songs: Set<String>, dates: Set<String>, groups: Set<String>
}
