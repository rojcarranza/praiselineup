import Foundation
import PretendServer

@testable import PraiseLineup

// Plays orders of changes on two phones of the app's own store, sign-in and sync, against a pretend server of two groups, and holds these
// facts after every step and once every phone has sent and read all it can:
//
//   shown    a phone with nothing left to send shows what the server holds for its person
//   lost     a change somebody made reaches the server, or their phone says that it did not
//   undone   the server takes no save that changes words its sender did not change since their last one, as a save sent again would
//   leaked   what is typed in one group, or by one person, shows only where the server sent it
//   asked    a question about a song comes only when somebody else changed the song
//
// RandomOrders                                plays the orders on standard input, one a line, and prints "kept" or what broke for each
// RandomOrders random <seed> <first> <count>  makes up that many orders. An order's seed is <seed> plus its number, so parts can run apart.
//                                             It prints each order that breaks a fact in its shortest form, and stops at the first, or
//                                             after PL_ORDER_FAILURES of them.
// RandomOrders kinds                          prints the kinds of change the orders must queue
//
// PL_ORDER_RECORD names a file that gets everything the pretend server heard and answered (PretendServer/Record.swift).
//
// An order that meets a fault another task mends (Facts.known) prints that task's key, and breaks no fact by it.
//
// An order's steps are parted by ";". Rows are counted from 1, as the phone lists them:
//
//   A is Anna's phone, who leads both groups; B is Ben's, who leads Grace and is a member of Hope
//   A offline, A online                      the phone's connection
//   A light, A full                          its two sync rounds
//   A loses the answer                       the server takes its next save, and the phone never hears so
//   A light held saving|reading, A hears     the answer to the round's next save or read is on its way until "hears"
//   A switches, A reopens                    the other group is opened; the app is closed and opened again
//   A leaves, A joins hope                   the group that is open, and one the person is not in
//   A signs out [and erases], A signs in cas, A loses-sign-in
//   dana promotes|demotes ben hope, cas joins|leaves grace
//   A adds|renames|times|removes|opens song 1, A saves song, A keeps song mine|theirs
//   A adds|moves|places|removes date 1, A assigns date 1 cas, A resends|discards date
//   A plays|drops|notes|beats|keys|readies date 1 song 2, A turns|scripts|links|publishes date 1
//   A adds|edits|removes event 1, A writes post|announcement, A removes|retries post 1

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("orders-\(UUID().uuidString)")
let player = Player(folder: folder)
let words = Array(CommandLine.arguments.dropFirst())
var isKept = true
if let path = ProcessInfo.processInfo.environment["PL_ORDER_RECORD"], !path.isEmpty {
    // Programs run side by side, and two that wrote one file would lose each other's orders.
    try Data().write(to: URL(fileURLWithPath: path), options: .withoutOverwriting)
    Server.record = Record(to: FileHandle(forWritingAtPath: path)!)
}

if words == ["kinds"] {
    for kind in PlayedKind.allCases { print(kind.rawValue) }
} else if words.first == "random", words.count == 4, let seed = UInt64(words[1]), let first = UInt64(words[2]), let count = UInt64(words[3]) {
    var failuresLeft = Int(ProcessInfo.processInfo.environment["PL_ORDER_FAILURES"] ?? "") ?? 1
    var queued: Set<String> = []
    var known: [String: Int] = [:]
    for number in first..<first + count {
        var generator = Generator(seed: seed &+ number)
        let outcome = await player.play { await generator.next($0) }
        Server.now.ended(order: "\(number) of seed \(seed)")
        queued.formUnion(outcome.queued)
        if let task = outcome.known { known[task, default: 0] += 1 }
        guard outcome.broken != nil else { continue }
        let record = Server.record
        Server.record = nil
        let shortest = await player.shortest(outcome)
        Server.record = record
        print("problem: \(shortest.broken!.how): \(shortest.steps.joined(separator: " ; ")) (order \(number) of seed \(seed))")
        isKept = false
        failuresLeft -= 1
        if failuresLeft == 0 { break }
    }
    for (task, count) in known { print("met \(task) in \(count) orders") }
    for kind in queued.sorted() { print("queued \(kind)") }
} else {
    while let line = readLine() {
        let outcome = await player.play(line.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) })
        Server.now.ended(order: line)
        print(outcome.refused.map { "no screen offers \"\($0)\"" } ?? outcome.broken?.how ?? outcome.known ?? "kept")
    }
}
try? FileManager.default.removeItem(at: folder)
exit(isKept ? 0 : 1)
