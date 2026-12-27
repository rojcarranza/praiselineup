import Foundation

@testable import PraiseLineup

// Reads R21's cases, one a line, and prints what the leader's phone (L) and a member's (M) show after each, the page the team is sent to,
// and every change that reached the server for the team, in order. A case is "<key> <tempo> <chord>,... ; <who> <change> <value> ; ...".

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("r21-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0
while let line = readLine() {
    number += 1
    let parts = line.split(separator: ";").map { $0.split(separator: " ").map(String.init) }
    let chart = "{title: Holy}\n{start_of_verse: Verse 1}\n" + parts[0][2].split(separator: ",").map { "[\($0)]la " }.joined() + "\n{end_of_verse}"
    TeamServer.now = TeamServer(key: parts[0][0], tempo: Int(parts[0][1])!, chart: chart)
    let home = folder.appendingPathComponent("\(number)")
    let leader = await Phone("L", in: home)
    let member = await Phone("M", in: home)
    TeamServer.now.sent = []
    for step in parts.dropFirst() {
        let (phone, other) = step[0] == "L" ? (leader, member) : (member, leader)
        await phone.make(step[1], step.count > 2 ? step[2] : "", step.count > 3 ? step[3] : nil)
        await phone.engine.syncLight()
        await other.engine.syncLight()
    }
    let live = TeamServer.now.live.map { "\($0.page)" } ?? "none"
    print("L \(leader.sees) | M \(member.sees) | page \(live) | sent \(TeamServer.now.sent.joined(separator: ","))")
    try? FileManager.default.removeItem(at: home)
}
