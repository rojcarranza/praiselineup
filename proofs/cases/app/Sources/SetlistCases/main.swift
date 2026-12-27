import Foundation

@testable import PraiseLineup

// Reads orders of changes to one published setlist, one a line, and plays each on two leaders' phones (anna, ben) and a member's (ruth). A
// step is "<who> <change>", "<who> syncs", "<who> offline", "<who> online", "<who> refused" (the server refuses what only leaders do),
// "<who> loses <request>" (the server takes it and its answer is lost) or "<who> during <request> <change> + <change>" (made after the
// server took the request and before the phone hears so). Printed: what the team reads and whether an edit waits; a tab; whether each phone
// with nothing left to send shows what the server holds for that person.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("setlist-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }

@MainActor func words(_ setlist: SetlistServer.Setlist) -> String {
    let rows = setlist.rows.map { row in "\(SetlistServer.songs.first { $0.value == row.songID }!.key)/\(row.key)/\(row.tempo)/set\(row.set + 1)" }
    return rows.joined(separator: " ") + (setlist.scriptNote.isEmpty ? "" : " note \(setlist.scriptNote)") + " sets \(max(setlist.sets.count, 1))"
}

var number = 0
while let line = readLine() {
    number += 1
    SetlistServer.now = SetlistServer()
    SetlistServerLink.offline = []
    let home = folder.appendingPathComponent("\(number)")
    var phones: [String: Phone] = [:]
    for name in ["anna", "ben", "ruth"] { phones[name] = await Phone(name, in: home) }
    for step in line.split(separator: ";").map({ $0.split(separator: " ").map(String.init) }) {
        let phone = phones[step[0]]!
        switch step[1] {
        case "syncs": await phone.engine.syncLight()
        case "online": SetlistServerLink.offline.remove(step[0])
        case "loses": SetlistServerLink.loses = step[2]
        case "refused": SetlistServer.now.refuses.insert(step[0])
        case "during":
            SetlistServerLink.during = (step[2], { step.dropFirst(3).split(separator: "+").forEach { phone.make(Array($0)) } })
        default: phone.make(Array(step.dropFirst()))
        }
    }
    // A step that waited for a request nobody made would leave the case checking less than it says.
    guard SetlistServerLink.loses == nil, SetlistServerLink.during == nil else { fatalError("a request was never made: \(line)") }
    let server = SetlistServer.now
    let shown = phones.sorted { $0.key < $1.key }.map { name, phone in
        if phone.waits > 0 { return "\(name) waits" }
        let leads = SetlistServer.people[name]!.role != "member"
        let badge = leads && server.copy != nil ? "editWaiting" : "published"
        if phone.shows == server.reads(name), phone.phase.rawValue == badge { return "\(name) agrees" }
        return "\(name) shows \(words(phone.shows)) \(phone.phase), server \(words(server.reads(name))) \(badge)"
    }
    print("\(words(server.reads("ruth"))), \(server.copy == nil ? "published" : "edit waits")\t\(shown.joined(separator: "; "))")
    try? FileManager.default.removeItem(at: home)
}
