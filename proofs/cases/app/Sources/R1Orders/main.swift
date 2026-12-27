import Foundation

@testable import PraiseLineup

// Plays orders of events on a leader's phone that has just made a song, a date or an event, and counts how many the server made of it.
// Reads one order a line, "<song|date|event> <moves>", and prints the line with "made <n> sends <n>". The moves:
//   e  the leader edits it        d  the leader deletes it
//   a  a round: the save is answered          m  the same, and the leader edits it while the save is on its way
//   l  a round: the server takes the save and its answer is lost        c  the same, then the app is closed and opened again
//   r  a round: the server refuses the save
//   p  a round in which the phone refuses to send the song or date itself; its person may again after it
// Two answered rounds end every order. R1_NO_KEY=1 plays them against a server that knows no key, which is R1.broken.cfg.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("r1-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
let keys = ProcessInfo.processInfo.environment["R1_NO_KEY"] == nil
var number = 0
while let line = readLine() {
    number += 1
    let words = line.split(separator: " ")
    let kind = Kind(rawValue: String(words[0]))!
    let home = folder.appendingPathComponent("\(number)")
    OneServer.now = OneServer(minds: kind.collection, keys: keys)
    var phone = await LeaderPhone(kind, in: home)
    var edits = 0
    for move in words[1] + "aa" {
        switch move {
        case "e":
            edits += 1
            phone.edit(edits)
        case "d": phone.delete()
        case "p":
            phone.mayNotSend()
            await phone.engine.syncLight()
            phone.maySend()
        case "a", "m", "l", "c", "r":
            OneServer.now.fate = move == "r" ? .refused : move == "l" || move == "c" ? .lost : .answered
            if move == "m" {
                edits += 1
                let (open, number) = (phone, edits)
                OneServer.now.onTheWay = { open.edit(number) }
            }
            await phone.engine.syncLight()
            // A round with nothing to send leaves its fate unused, and it is not the next round's.
            OneServer.now.fate = .answered
            OneServer.now.onTheWay = nil
            if move == "c" { phone = await LeaderPhone(kind, in: home, reopening: phone) }
        default: fatalError("no move is named \(move)")
        }
    }
    print("\(line) made \(OneServer.now.made) sends \(OneServer.now.firstSaves)")
    try? FileManager.default.removeItem(at: home)
}
