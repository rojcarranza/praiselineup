import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

// Replays, on the app's own code, the order that breaks R24 in the spec (proofs/tla/R24.broken.cfg: a phone times a song, its person edits the
// chart, the edit is sent) and its neighbours. Anna's phone times the song and saves its order from the Song order sheet while Anna edits a
// chord, Ben, whose phone has timed the song too, changes the tempo and sends it, and Anna's phone syncs: every order of these moves that
// keeps want, answer, open, save in turn. After each move no beats have left either phone, and an order only once somebody saved it.
//
//   R24Replay <part> <of> <folder>    play one share of the orders, so several run at once, with the phones' files in the folder

struct Broken: Error { var what: String }

enum Move: String, CaseIterable { case want, answer, open, save, edit, sync, ben }

func orders() -> [[Move]] {
    func merge(_ turn: ArraySlice<Move>, _ free: [Move]) -> [[Move]] {
        if turn.isEmpty && free.isEmpty { return [[]] }
        var all: [[Move]] = []
        if let first = turn.first { all += merge(turn.dropFirst(), free).map { [first] + $0 } }
        for move in free { all += merge(turn, free.filter { $0 != move }).map { [move] + $0 } }
        return all
    }
    return merge([.want, .answer, .open, .save], [.edit, .sync, .ben])
}

/// Words only a phone's own timing puts anywhere: the chart line that holds beats, and the names its answer is kept under.
let ofATiming = ["x_beats", "timedChords", "setsOrder"]

@MainActor
func check(_ anna: Phone, _ ben: Phone) throws {
    let saved = anna.savedOrder.map { "{x_order: \($0.joined(separator: "; "))}" }
    let outside = [
        "the group's chart": TeamServer.now.chart, "the chart Anna's phone sends next": anna.song.chordPro, "Ben's chart": ben.song.chordPro,
        "what the phones sent": TeamServer.now.heard.joined(separator: "\n"),
    ]
    for (place, text) in outside {
        for word in ofATiming where text.contains(word) { throw Broken(what: "\(place) holds a timing nobody saved: \(word)") }
        let left = saved.map { text.replacingOccurrences(of: $0, with: "") } ?? text
        if left.contains("x_order") { throw Broken(what: "\(place) holds an order nobody saved") }
    }
}

@MainActor
func play(_ order: [Move], in folder: URL, benTimed: URL) async throws -> (timed: Bool, shared: Bool) {
    TeamServer.now = TeamServer()
    let anna = await Phone("anna", in: folder)
    let ben = await Phone("ben", in: folder, timings: benTimed)
    await ben.want()
    guard ben.showsTiming else { throw Broken(what: "Ben's phone holds no timing, so nothing was tried") }
    var timed = false
    for move in order {
        switch move {
        case .want: await anna.want()
        case .answer: await anna.answer()
        case .open: anna.openOrder()
        case .save: anna.saveOrder()
        case .edit: anna.editChart()
        case .sync: await anna.sync()
        case .ben:
            ben.editTempo()
            await ben.sync()
        }
        timed = timed || anna.showsTiming
        try check(anna, ben)
    }
    // Whoever is asked whose chart to keep keeps their own, so everything a phone still holds goes out.
    for phone in [anna, ben] {
        await phone.sync()
        try check(anna, ben)
        guard !phone.store.conflicts.isEmpty else { continue }
        phone.keepMine()
        await phone.sync()
        try check(anna, ben)
    }
    return (timed, ben.song.chart.order != nil && ben.song.chart.order == anna.savedOrder)
}

let arguments = CommandLine.arguments.dropFirst().compactMap { Int($0) }
let (part, of) = (arguments[0], arguments[1])
let folder = URL(fileURLWithPath: CommandLine.arguments[3])

// Ben's phone timed the song before the replay starts, and reads that back from its file each time, as the app does when it is opened again.
let benTimed = folder.appendingPathComponent("ben-timings.json")
TeamServer.now = TeamServer()
let before = await Phone("ben", in: folder, timings: benTimed)
await before.want()
await before.answer()

var played = 0
var timed = 0
var shared = 0
var broken = 0
for (number, order) in orders().enumerated() where number % of == part {
    let home = folder.appendingPathComponent("\(number)")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    do {
        let result = try await play(order, in: home, benTimed: benTimed)
        timed += result.timed ? 1 : 0
        shared += result.shared ? 1 : 0
    } catch let error as Broken {
        broken += 1
        if broken <= 3 { print("broken: \(order.map(\.rawValue).joined(separator: ", ")): \(error.what)") }
    }
    played += 1
    try? FileManager.default.removeItem(at: home)
}
print("\(played) \(timed) \(shared) \(broken)")
