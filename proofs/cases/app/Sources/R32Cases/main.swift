import Foundation

@testable import PraiseLineup

// Reads R32's cases, one a line, and prints what the phone shows after each step that shows something new: the catalog songs Library lists, those
// Add from library offers for the open group's date, and those the date plays. A case's form is in proofs/cases/R32_cases.py.
//
// The app reads the Mac's own clock, so a licence that ends "at 1" ends one real `tick` after the case began and the step "tick" waits for it. A
// case too slow for its tick has shown nothing about the rule: it is played again, on a new phone, with one long enough for its slowest step.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("r32-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }

enum Played {
    case shown(String)
    /// How many seconds went between two ticks at the most.
    case tooSlow(Int)
}

@MainActor func play(_ steps: [[String]], tick: Int) async -> Played {
    let name = "r32-\(UUID().uuidString.lowercased())"
    let server = GroupsServer()
    GroupsServer.byHost[name] = server
    defer {
        GroupsServer.byHost[name] = nil
        UserDefaults().removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }
    let phone = await CatalogPhone(host: name, in: folder.appendingPathComponent(name))
    // The server's dates hold whole seconds.
    let began = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
    let ticks = steps.contains { $0[0] == "tick" || $0[0] == "licence" && $0[2] != "-" }
    var now = 0
    var slowest = 0.0
    func moment(_ time: Int) -> Date { began.addingTimeInterval(Double(time * tick)) }
    var late = false
    var shown = [phone.shows]
    for step in steps {
        let song = step.count > 1 ? step[1] : ""
        switch step[0] {
        case "licence": server.licences[song] = .some(Int(step[2]).map(moment))
        case "end": if server.licences[song] != nil { server.licences[song] = .some(moment(now)) }
        case "on": server.switchedOn.insert(song)
        case "off": server.switchedOn.remove(song)
        case "team": if song != "V", server.dates[song]?.contains(step[2]) != true { server.dates[song, default: []].append(step[2]) }
        case "undo": server.dates[song]?.removeAll { $0 == step[2] }
        case "tick":
            now += 1
            slowest = max(slowest, Date().timeIntervalSince(moment(now - 1)))
            try? await Task.sleep(for: .seconds(moment(now).timeIntervalSinceNow + 0.01))
        case "refresh": await phone.refresh()
        case "open": await phone.open(song)
        case "leave": await phone.leave()
        case "add": await phone.add(song)
        case "drop": await phone.drop(song)
        default: fatalError("no step is named \(step[0])")
        }
        let shows = phone.shows
        if ticks, Date() >= moment(now + 1) { late = true }
        if shows != shown.last { shown.append(shows) }
    }
    slowest = max(slowest, Date().timeIntervalSince(moment(now)))
    return late ? .tooSlow(Int(slowest.rounded(.up))) : .shown(shown.joined(separator: " > "))
}

let cases = AnyIterator { readLine() }.map { $0.split(separator: ";").map { $0.split(separator: " ").map(String.init) } }
var answers = [String?](repeating: nil, count: cases.count)
var next = 0

@MainActor func playOn() async {
    while next < cases.count {
        let number = next
        next += 1
        var tick = 1
        while answers[number] == nil {
            switch await play(cases[number], tick: tick) {
            case .shown(let answer): answers[number] = answer
            case .tooSlow(let seconds): tick = max(2 * tick, 2 * seconds)
            }
        }
    }
}
// Most of a case is waiting, so several are played side by side.
let players = (0..<6).map { _ in Task { await playOn() } }
for player in players { await player.value }
for answer in answers { print(answer!) }
