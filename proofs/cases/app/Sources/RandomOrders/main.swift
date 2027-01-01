import Foundation
import PretendServer

@testable import PraiseLineup

// Plays orders of changes on three phones of the app's own store, sign-in and sync, against a pretend server of two groups, and holds these
// facts after every step and once every phone has sent and read all it can, for a group's rows (Facts) and for what a person keeps for
// themselves (OwnFacts):
//
//   shown    a phone with nothing left to send shows what the server holds for its person; each full round that ends well reads their away
//            days, whether or not the open group is blocked
//   lost     a change somebody made reaches the server, or their phone says that it did not; one of their own things, which are in no
//            group, with the first round that ends well, whether or not the open group is blocked
//   undone   the server takes no save that changes words its sender did not change since their last one, as a save sent again would,
//            and holds somebody without the app once however often a leader added them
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
//   A is Anna's phone, who leads both groups; B is Ben's, who leads Grace and is a member of Hope; C is a new phone with nobody signed in,
//   where a person changes only what they keep for themselves
//   A offline, A online                      the phone's connection
//   A light, A full                          its two sync rounds
//   A loses the answer                       the server takes its next save, and the phone never hears so
//   A light held saving|reading, A hears     the answer to the round's next save or read is on its way until "hears", and is lost
//                                            with "A hears nothing"
//   A switches, A reopens                    the other group is opened; the app is closed and opened again
//   A leaves, A joins hope                   the group that is open, and one the person is not in; the answer to "A leaves held" is on
//                                            its way until "A hears of leaving"
//   A signs out [and erases], A signs in cas, A loses-sign-in
//   dana promotes|demotes|removes ben hope, cas joins|leaves grace, owner blocks|unblocks grace (the app's owner)
//   A adds|renames|times|removes|opens song 1, A saves song, A keeps song mine|theirs
//   A adds|moves|places|removes date 1, A assigns date 1 cas, A resends|discards date
//   A plays|drops|notes|beats|keys|readies date 1 song 2, A turns|scripts|links|publishes date 1
//   A adds|edits|removes event 1, A writes post|announcement, A removes|retries post 1
//   A adds person [again], A renames|removes person 1, A links person 1 cas, A assigns date 1 person 2: people without the app
//   A adds part [cello] ("cello" and "Cello" are one part), A removes part 2, A marks|unmarks away 1 (a day of Server.awayDays), and anna marks|unmarks away 1 on a third phone
//   A misses|makes date 1 ("can't make it"), A leads date 1, A stops leading (stage mode)
//   server knows runs                        it ends only the run an end names, as it will once PL-399 is done; no random order says so
//   A reports post 1, A keeps|rejects post 1 (the reported posts), dana keeps post 1 grace, A blocks|unblocks ben
//   C plays-alone                            Just me, before anybody signed in
//   A shows|hides songbook                   the Starter songs switch
//   A corrects song 1, A sings song 1        the name of its key, with no chord moved; a singer's saved key
//   A picks|capos|sizes|marks song 1         the person's own key, capo, text size and progress mark
//   A jots|unjots song 1 line 1              a typed note on the first line; line 2 is the heading of its section
//   A draws|erases song 1
//   A capos starter 1, A jots mine 1 line 1  the same on a Songbook song, which takes no note or drawing, and on a song of the person's own
//   A adds mine                              a song of the person's own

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
