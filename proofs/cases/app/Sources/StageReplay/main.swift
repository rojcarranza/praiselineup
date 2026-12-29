import Foundation

@testable import PraiseLineup

// Replays, on the app's own code, a set started and played with and without a connection, and holds R25 of proofs/tla/StageOffline.tla and R26 of
// proofs/tla/StageQuiet.tla after every step. Anna's phone is in two groups, the choir, which is open, and the band, which she has not opened. One
// order a line, its steps parted by ";":
//
//   plan <group>, edit <group>   a teammate publishes a date with songs, or saves the group's song
//   full, light                  the phone's sync rounds
//   offline, online              her phone's connection
//   goes after <group> <list>    it goes once the server has answered that request of the next round, as "goes after band sundays"
//   open <group>, reopen         she opens a group, or closes the app and opens it again
//   start <group> [n]            Start stage mode on the group's first or nth date that Home lists
//   exit                         she holds "Hold to exit"
//   save, answer                 she saves the open group's song, or picks Keep theirs in the question about it
//   comes <kind>                 a push of that kind arrives, or "practice", the phone's own reminder
//
// It prints how the order ends, or the step after which a rule was broken.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0

@MainActor func replay(_ order: String, in home: URL) async -> String {
    let server = StageServer()
    StageServer.now = server
    let phone = await StagePhone(in: home)
    for (n, text) in order.split(separator: ";").enumerated() {
        let step = text.split(separator: " ").map(String.init)
        let wasPlaying = phone.isPlaying
        func broken(_ rule: String, _ what: String) -> String { "\(rule) after step \(n + 1): \(what)" }
        switch step[0] {
        case "plan": server.plan(in: server.index(step[1]))
        case "edit": server.edit(in: server.index(step[1]))
        case "full", "light": await phone.round(full: step[0] == "full")
        case "offline", "online": server.offline = step[0] == "offline"
        case "goes": server.goesAfter = step[2...].joined(separator: " ")
        case "open": phone.open(step[1])
        case "reopen": await phone.reopen()
        case "start":
            let place = step.count > 2 ? Int(step[2])! : 1
            let dates = phone.listed(step[1])
            guard dates.indices.contains(place - 1) else { return "step \(n + 1) cannot be done: Home lists \(dates.count) dates of the \(step[1])" }
            let date = dates[place - 1]
            let answer = phone.start(date)
            guard answer == .none else {
                if server.offline { return broken("R25", "no songs to play with no connection, for a date of the \(step[1]) Home lists") }
                return "step \(n + 1): no songs to play yet, with a connection"
            }
        case "exit": phone.exit()
        case "save": phone.saveSong()
        case "answer": phone.answer()
        case "comes": if phone.arrives(step[1]), phone.isPlaying { return broken("R26", "a \(step[1]) notification shows and sounds") }
        default: fatalError("no step is named \(step[0])")
        }
        let personEnds = ["exit", "reopen"].contains(step[0])
        if wasPlaying, !phone.isPlaying, !personEnds, phone.asks, let question = phone.question {
            return broken("R26", "\(question) closes the set and takes its place")
        }
        if !phone.isPlaying, !phone.asks, let question = phone.question { return broken("AskedAfterwards", "\(question) is not on the screen") }
        if wasPlaying, !phone.isPlaying, !personEnds { return broken("R25", "the set ended by itself") }
        guard phone.isPlaying else { continue }
        if phone.charts.isEmpty { return broken("R25", "the set plays with no chart to show") }
        if phone.asks, let question = phone.question { return broken("R26", "\(question) shows over the chart") }
    }
    if server.goesAfter != nil { return "a step waits for a request that never came" }
    return phone.isPlaying ? "plays \(phone.charts.joined(separator: ", "))" : phone.question.map { "closed, and shows \($0)" } ?? "closed"
}

while let line = readLine() {
    number += 1
    let home = folder.appendingPathComponent("\(number)")
    print(await replay(line, in: home))
    try? FileManager.default.removeItem(at: home)
}
