import Foundation

@testable import PraiseLineup

// Replays orders of song sync on two leaders' phones, one order a line, and holds R2, R3 and R5 after every step. An order is
// "<who> <change> <value> ; ...", where "A while saving <change> <value>" and "A while reading <change> <value>" happen during A's next
// request, "A loses answer" drops the answer to A's next save, and "server delete" removes the song from some other phone. After "server hope"
// and "A joins", A leads a second church, and R2 is held for each new song A makes, in the library A made it for.
// A date's place, its start time ("time 10"), who has a role on it ("role Keys>A"), its setlist, the church's roles ("roles Keys+Bass") and an
// event can be changed too: they are taken as they come, so an order's ending shows R3 for them.
// It prints how the server and both phones end, or the rule that broke and the step that broke it.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("songsync-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0

@MainActor func replay(_ order: String, in home: URL) async -> String {
    ChurchServer.now = ChurchServer()
    (Shown.by, Shown.behind) = ([:], [:])
    let phones = ["A": await Phone("A", in: home), "B": await Phone("B", in: home)]
    var checked = 0
    for (n, text) in order.split(separator: ";").enumerated() {
        let step = text.split(separator: " ").map(String.init)
        let server = ChurchServer.now
        if step == ["server", "delete"] {
            server.delete()
        } else if step == ["server", "hope"] {
            server.startHope()
        } else {
            let phone = phones[step[0]]!
            switch step[1] {
            case "loses": server.losesAnswerOf = step[0]
            case "offline": server.offline.insert(step[0])
            case "online": server.offline.remove(step[0])
            case "while":
                server.meanwhile["\(step[0]) \(step[2] == "saving" ? "save" : "pull")"] = { phone.edit(step[3], step.count > 4 ? step[4] : "") }
            default: await phone.make(step[1], step.count > 2 ? step[2] : "")
            }
        }
        for save in server.taken.dropFirst(checked) {
            phones[save.who]!.settled(save.after)
            if let broken = Shown.broken(save) { return "after step \(n + 1), \(broken)" }
        }
        checked = server.taken.count
        for (who, words) in server.refused { phones[who]!.refused(words) }
        for name in ["A", "B"] { if let broken = phones[name]!.broken { return "after step \(n + 1), \(broken)" } }
    }
    let server = ChurchServer.now
    let pages = Pages.shown(
        place: server.place, hour: server.hour, roles: server.roles,
        setlist: server.setlist.map { $0 == ChurchServer.song ? "Holy" : "Grace" }.joined(separator: "+"), event: server.eventTitle, list: server.parts)
    let others = server.added.map { "new \($0)" }.sorted() + pages
    precondition(server.meanwhile.isEmpty && server.losesAnswerOf == nil, "a step waits for a request that never came")
    let hope = server.hopeSongs.map { ["hope " + ($0.isEmpty ? "nothing new" : $0.map { "\(Words($0))" }.sorted().joined(separator: " + "))] } ?? []
    let held = ([server.held.map { "\($0)" } ?? "no song"] + others + hope).joined(separator: ", ")
    return "server \(held) | A \(phones["A"]!.shows) | B \(phones["B"]!.shows)"
}

while let line = readLine() {
    number += 1
    let home = folder.appendingPathComponent("\(number)")
    print(await replay(line, in: home))
    try? FileManager.default.removeItem(at: home)
}
