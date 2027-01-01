import Foundation

/// The words of a row, as they stand in its JSON. Two copies of a row are compared word by word.
package typealias Words = [String: AnyHashable]

/// `parts` is a group's own list of the parts a date can have, one row a group; `mine` a person's away days and whom they blocked, which are in no
/// group.
package enum Kind: String, CaseIterable, Sendable { case song, date, event, post, parts, mine }

/// One song in a date's setlist.
package struct SetSong: Equatable {
    package var id: String, songID: String, set: Int, key: String, tempo: Int?, time: String, notes: String

    package init(id: String, songID: String, set: Int = 0, key: String, tempo: Int?, time: String, notes: String = "") {
        (self.id, self.songID, self.set, self.key, self.tempo, self.time, self.notes) = (id, songID, set, key, tempo, time, notes)
    }

    /// What of it only a save of the whole setlist changes.
    var place: String { [id, songID, "\(set)", time, notes].joined(separator: "|") }
}

/// What of a date waits with a leader's edit until it is published again.
package struct Setlist: Equatable {
    package var songs: [SetSong] = [], scriptNote = "", link = ""
}

/// A song, date, event or post of a group. `words` holds what every kind sends as it is; a date has more.
package struct Row {
    package let kind: Kind, id: String
    /// The key its first save came with; a save sent again names it, and is answered with this row.
    package var key: String?
    package var author: String
    package var words: Words
    package var version = 1, gone = false
    /// The count of changes at which it last changed.
    package var changed = 0

    // A date's own.
    package var setlist = Setlist()
    /// The setlist members read while an edit waits; nil while it is published, and on a date never published.
    package var copy: Setlist?
    /// Whether a leader ever published it; members do not see a date that never was.
    package var seen = false
    /// Someone without the app is named by their id.
    package var roles: [(person: String, part: String)] = []
    /// The members who said they cannot make it, the first to say so first, and the count at which that last changed.
    package var cantMake: [String] = [], cantMakeChanged = 0
    package var live: Live?

    // A post's own.
    package var reports: [Report] = []

    /// The parts of a group's list, in its order. Its words say of each part the list ever had, in small letters, whether it has it
    /// now.
    package var parts: [String] = []

    /// Everything a save can change, by name, so a fact can say which of it a save changed.
    package var register: Words {
        var all = words
        if kind == .post {
            for person in Server.people.keys {
                let report = reports.first { $0.by == person }
                all["reported:\(person)"] = report != nil
                all["open:\(person)"] = report?.isOpen == true
            }
        }
        if kind == .song, let chart = words["chordpro"]?.base as? String {
            all["singers"] = chart.matches(of: /x_singer_key: ([^:]+): ([^}]+)\}/).map { "\($0.1) \($0.2)" }
        }
        guard kind == .date else { return all }
        for person in Server.people.keys { all["cantMake:\(person)"] = cantMake.contains(person) }
        all["scriptNote"] = setlist.scriptNote
        all["notes"] = setlist.link
        all["roles"] = roles.map { "\($0.part) \($0.person)" }.sorted()
        all["setlist"] = setlist.songs.map(\.place)
        for song in setlist.songs {
            all["key \(song.songID)"] = song.key
            all["tempo \(song.songID)"] = song.tempo.map(AnyHashable.init) ?? AnyHashable("none")
        }
        all["published"] = seen && copy == nil
        return all
    }
}

/// Someone who serves without the app; `member` once a leader linked them to one. `added` is the name they were added under, and `key` what
/// the phone sent with that add.
package struct Guest {
    package let id: String, key: String?, added: String
    package var name: String, member: String? = nil, gone = false, changed: Int
}

/// One person's report of a post. A leader who keeps the post closes it.
package struct Report {
    package let id: String, by: String, changed: Int
    package var isOpen = true
}

/// Who leads a date in stage mode, on which sign-in and in which run of it.
package struct Live { package let person: String, signIn: String, run: String? }

/// What a person has in no group.
package struct Own {
    package var away: Set<String> = [], blocked: Set<String> = []
    /// The counts at which their away days, whom they blocked, and the list of the groups they are in last changed.
    package var awayChanged = 0, blockedChanged = 0, groupsChanged = 0

    package init() {}

    package var register: Words {
        var all: Words = [:]
        for day in Server.awayDays { all["away:\(day)"] = away.contains(day) }
        for person in Server.people.keys { all["block:\(person)"] = blocked.contains(person) }
        return all
    }
}

package struct Member {
    package var name: String, role: String
    package var leads: Bool { role != "member" }
    /// The color the group has for this person.
    var color = ""
    /// The count at which they joined.
    var joined = 0
    /// The count at which what they read last changed for another reason than the rows: a role, or joining again.
    var readsChanged: Int?
    /// The count until which they led, for one who leads no more.
    var ledUntil: Int?

    package init(name: String, role: String) { (self.name, self.role) = (name, role) }
}

/// An invite a leader made, which the server keeps a week, and how many joined by it.
struct Invite { var code: String, role: String, used = 0 }

package struct Mark {
    package var song: String, person: String, on: Bool
    /// The count of changes at which it last changed.
    package var changed: Int
}

package struct Group {
    package let id: String, team: String, name: String
    /// The invite somebody joins by as a member.
    package internal(set) var code: String
    var invites: [Invite] = [], invitesMade = 0
    package var members: [Member]
    /// The count at which somebody last joined, left or got another role.
    package var membersChanged = 0
    package var rows: [Row] = []
    /// Who marked which setlist song ready.
    package var ready: [Mark] = []
    /// The marks members go on reading on songs that a waiting edit took out, each with its date.
    package var kept: [(date: String, mark: Mark)] = []
    /// The marks that went with their song, and whether members are told.
    var erased: [(mark: Mark, reachedMembers: Bool)] = []
    /// Who left, and whether they had led.
    var left: [String: Bool] = [:]

    package var guests: [Guest] = []
    package var reportsChanged = 0
    /// The app's owner blocked it.
    package var isBlocked = false

    package var parts: [String] { rows.first { $0.kind == .parts }?.parts ?? [] }
    package var openReports: [(post: Row, report: Report)] {
        rows.flatMap { post in post.reports.filter(\.isOpen).map { (post, $0) } }.sorted { $0.1.changed < $1.1.changed }
    }
    package func guest(_ id: String) -> Guest? { guests.first { $0.id == id } }
    /// Whether a part can go to this person: a member, or somebody without the app who is still there and not linked to one.
    package func serves(_ person: String) -> Bool {
        member(person) != nil || guests.contains { $0.id == person && !$0.gone && $0.member == nil }
    }

    package func member(_ name: String) -> Member? { members.first { $0.name == name } }
    package func leads(_ name: String) -> Bool { member(name)?.leads == true }

    /// The rows this person may see.
    package func held(_ kind: Kind, by name: String) -> [Row] {
        guard member(name) != nil else { return [] }
        return rows.filter { $0.kind == kind && !$0.gone && (kind != .date || $0.seen || leads(name)) }
    }
}

/// A save the server took: the row before and after it. `before` is nil for a new row, `after` for one removed.
package struct Taken {
    package let person: String, group: Int, kind: Kind, row: String, key: String?, version: Int
    package let before: Words?, after: Words?
    package let part: Part

    /// Which of the requests that a date's save is made of it was: its words go out first, then its songs, then the publish.
    package enum Part { case words, songs, publish }

    /// The names of the words it changed.
    package var changed: Set<String> {
        guard let before, let after else { return [] }
        return Set(before.keys).union(after.keys).filter { before[$0] != after[$0] }
    }
}
