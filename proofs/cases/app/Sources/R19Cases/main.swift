import Foundation

@testable import PraiseLineup

// Reads R19's cases, one a line, and prints what the person signed in on each phone can see of practice at its end, then every change the
// group's server got, in order. A case's form is in proofs/cases/R19_cases.py.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("r19-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }

@MainActor func play(_ steps: [[String]]) async -> String {
    let host = "r19-\(UUID().uuidString.lowercased())"
    let server = TeamServer()
    TeamServer.byHost[host] = server
    let phones = ["1", "2"].map { TeamPhone($0, host: host, in: folder.appendingPathComponent(host)) }
    defer {
        TeamServer.byHost[host] = nil
        for name in ["1", "2"] { UserDefaults().removePersistentDomain(forName: "\(host)-\(name)") }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(host))
    }
    for step in steps { await phones[Int(step[0])! - 1].make(Array(step.dropFirst())) }
    let shown = phones.enumerated().map { "\($0 + 1) \($1.shows ?? "nobody")" }
    return (shown + ["sent \(server.sent.isEmpty ? "-" : server.sent.joined(separator: ", "))"]).joined(separator: " | ")
}

let cases = AnyIterator { readLine() }.map { $0.split(separator: ";").map { $0.split(separator: " ").map(String.init) } }
var answers = [String](repeating: "", count: cases.count)
var next = 0
// Most of a case is waiting, so several are played side by side.
let players = (0..<6).map { _ in
    Task {
        while next < cases.count {
            let number = next
            next += 1
            answers[number] = await play(cases[number])
        }
    }
}
for player in players { await player.value }
for answer in answers { print(answer) }
