import Foundation

@testable import PraiseLineup

// Replays, on the app's own code, changes to a church's dates, events and feed made on Anna's phone and on other people's, and holds R28 and R29
// of proofs/tla/DatesAndFeed.tla after every step. One order a line, its steps parted by ";":
//
//   they <add|edit|remove> <date|event|post>   somebody else changes the last one; "hope" at the end names the group that is not open first
//   they <assign|fill|publish|draft>           they give the last date's keys to the newest member, add a song to its setlist, publish it, or
//                                              plan a date they do not publish
//   they <join|leave|promote|demote>           they bring in a member, the newest member leaves, or they change Anna's role
//   I <add|edit|remove> <date|event|post>      Anna does so on her phone; also "I assign date", and "I miss date" when she
//                                              answers that she cannot make it, and "I resend date" or "I discard date" for a date marked
//                                              Not sent
//   light, full                                the phone's sync rounds
//   reopen, switch                             she closes the app and opens it again, or opens her other group
//   offline, online                            her phone's connection
//   loses answer                               the server takes her next change, and the phone never hears so
//   while saving <step>                        the step happens while her next change is on its way
//   while reading <changes|posts> <step>       or while the open group's next answer of that kind is
//
// It prints "kept", or the step after which a rule was broken and what the phone shows.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dates-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0

@MainActor func replay(_ order: String, in home: URL) async -> String {
    let server = GroupServer()
    GroupServer.now = server
    let phone = await Phone(in: home)
    for (n, text) in order.split(separator: ";").enumerated() {
        var step = text.split(separator: " ").map(String.init)
        let g = step.last == "hope" ? 1 : 0
        if g == 1 { step.removeLast() }
        func kind(_ i: Int) -> GroupServer.Kind? { step.indices.contains(i) ? GroupServer.Kind(rawValue: step[i])! : nil }
        switch step[0] {
        case "they": server.they(step[1], kind(2), in: g)
        case "offline": server.offline = true
        case "online": server.offline = false
        case "loses": server.losesNextSave = true
        case "while":
            // "while saving I edit date", "while reading changes they add event"
            let at = step[1] == "saving" ? 2 : 3
            server.meanwhile[step[1..<at].joined(separator: " ")] = {
                if step[at] == "they" { server.they(step[at + 1], kind(at + 2), in: g) } else { phone.edit(step[at + 1], kind(at + 2)!) }
            }
        case "I": if await !phone.make(step[1], kind(2)) { return "step \(n + 1) cannot be done" }
        default: _ = await phone.make(step[0], nil)
        }
        for (rule, kinds) in [("R28", [GroupServer.Kind.date, .event]), ("R29", [.post])] {
            for kind in kinds { if let broken = phone.broken(kind) { return "\(rule) after step \(n + 1): \(broken)" } }
        }
    }
    if !server.meanwhile.isEmpty || server.losesNextSave { return "a step waits for a request that never came" }
    let last = [GroupServer.Kind.date, .event, .post].filter { !server.isRead($0, in: 0) && !server.isRead($0, in: 1) }
    return last.isEmpty ? "kept" : "kept, with nothing read since the last change"
}

while let line = readLine() {
    number += 1
    let home = folder.appendingPathComponent("\(number)")
    print(await replay(line, in: home))
    try? FileManager.default.removeItem(at: home)
}
