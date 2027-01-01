import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

// Reads orders of changes to one setlist, one a line, and plays each on two leaders' phones (anna, ben) and a member's (ruth). The setlist
// starts published, or never published when the line starts with "draft"; "catalog" makes its song one of the licensed catalog, which "owner
// keyname <key>" and "owner songkey <key>" change on the server. A step is "<who> <change>", "<who> syncs", "<who> offline",
// "<who> online", "<who> opens band" or "<who> opens church" (their other group, and back), "<who> refreshes" (a whole round, which also
// reads the group that is not open, where "syncs" reads the open one), "<who> refused" (the server refuses what only leaders do), "<who>
// refused <request>" (it refuses the next such request, whoever sends it), "<who> out" or "<who> back" (a leader takes them out of the
// church, and it has them again), "<who> loses <request>" (the server takes it and its answer is lost), "<who> during <request> <change> +
// <change>" (made after the server took the request and before the phone hears so) or "<who> says <badge>", which the leader's phone must
// show at that moment.
// Printed: what the team reads, whether an edit waits, and each badge that was another; a tab; whether each phone with nothing left to send
// shows what the server holds for that person.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("setlist-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }

@MainActor func words(_ setlist: SetlistServer.Setlist) -> String {
    var words = setlist.rows.map { row in
        "\(SetlistServer.songs.first { $0.value == row.songID }!.key)/\(row.key)/\(row.tempo)/set\(row.set + 1)"
            + (row.time == "4/4" ? "" : "/\(row.time)") + (row.notes.isEmpty ? "" : "/\(row.notes)")
            // The chart starts on the chord its key is named after, until a leader corrects the name.
            + (row.chords.hasPrefix(KeyNames.chordPro(row.key) + " ") ? "" : " plays \(row.chords)")
    }
    if words.isEmpty { words = ["no songs"] }
    if !setlist.scriptNote.isEmpty { words.append("note \(setlist.scriptNote)") }
    if !setlist.link.isEmpty { words.append("link \(setlist.link)") }
    return (words + ["sets \(max(setlist.sets.count, 1))"]).joined(separator: " ")
}

/// The badge the setlist editor shows for a phase.
func badge(_ phase: SetlistPhase) -> String {
    switch phase {
    case .none: "Empty"
    case .draft: "Draft"
    case .publishing, .publishingEdit: "Publishing"
    case .published: "Published"
    case .editWaiting: "Edited"
    }
}

var number = 0
while let line = readLine() {
    number += 1
    var steps = line.split(separator: ";").map { $0.split(separator: " ").map(String.init) }
    let start = Set(steps.prefix { $0.count == 1 }.map { $0[0] })
    steps.removeFirst(start.count)
    SetlistServer.now = SetlistServer(published: !start.contains("draft"), catalog: start.contains("catalog"))
    SetlistServerLink.offline = []
    let home = folder.appendingPathComponent("\(number)")
    var phones: [String: Phone] = [:]
    var wrongBadges = ""
    for name in ["anna", "ben", "ruth"] { phones[name] = await Phone(name, in: home) }
    for step in steps {
        if step[0] == "owner" {
            SetlistServer.now.ownerSaves(Array(step.dropFirst()))
            continue
        }
        let phone = phones[step[0]]!
        switch step[1] {
        case "syncs": await phone.engine.syncLight()
        case "refreshes": await phone.engine.syncNow()
        case "opens": try await phone.open(step[2])
        case "online": SetlistServerLink.offline.remove(step[0])
        case "loses": SetlistServerLink.loses = step[2]
        case "refused" where step.count == 3: SetlistServer.now.refusesNext = step[2]
        case "refused": SetlistServer.now.refuses.insert(step[0])
        case "out": SetlistServer.now.out.insert(step[0])
        case "back": SetlistServer.now.out.remove(step[0])
        case "says": if badge(phone.phase) != step[2] { wrongBadges += ", \(step[0]) read \(badge(phone.phase)), not \(step[2])" }
        case "during":
            SetlistServerLink.during.append((step[2], { for change in step.dropFirst(3).split(separator: "+") { phone.make(Array(change)) } }))
        default: phone.make(Array(step.dropFirst()))
        }
    }
    // A step that waited for a request nobody made would leave the case checking less than it says.
    guard SetlistServerLink.loses == nil, SetlistServerLink.during.isEmpty, SetlistServer.now.refusesNext == nil else {
        fatalError("a request was never made: \(line)")
    }
    let server = SetlistServer.now
    let shown = phones.sorted { $0.key < $1.key }.map { name, phone in
        if phone.waits > 0 { return "\(name) waits" }
        guard let held = server.reads(name) else { return "\(name) \(phone.shows == nil ? "agrees" : "shows a date the server does not")" }
        guard let shows = phone.shows else { return "\(name) shows no date, server \(words(held))" }
        let phase = server.phase(for: name)
        if phone.own != server.own(of: name) { return "\(name) shows own \(phone.own ?? "none"), server \(server.own(of: name) ?? "none")" }
        if shows.played == held.played, phone.phase == phase { return "\(name) agrees" }
        return "\(name) shows \(words(shows)) \(badge(phone.phase)), server \(words(held)) \(badge(phase))"
    }
    let team = server.reads("ruth").map(words) ?? "nothing"
    let own = phones.keys.sorted().compactMap { name in server.own(of: name).map { ", \(name)'s own \($0)" } }.joined()
    print("\(team)\(own), \(server.phase(for: "anna") == .published ? "published" : "edit waits")\(wrongBadges)\t\(shown.joined(separator: "; "))")
    try? FileManager.default.removeItem(at: home)
}
