import Foundation

@testable import PraiseLineup

// Plays orders of events, one a line, on the app's own code for two leaders' phones, and prints what each phone shows and what the server holds after
// every step. An order is "<step> <who>, <step> <who>, ...", with the steps named as in proofs/tla/FollowTheLeader.tla.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("follow-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0
while let line = readLine() {
    number += 1
    LiveChurch.now = LiveChurch()
    let home = folder.appendingPathComponent("\(number)")
    let phones = ["anna": await LeaderPhone("anna", in: home), "ben": await LeaderPhone("ben", in: home)]
    var seen: [String] = []
    for step in line.split(separator: ",") {
        let words = step.split(separator: " ").map(String.init)
        do { try await phones[words[1]]!.take(words[0], name: words[1]) } catch {
            seen.append("stuck: \((error as? Stuck)?.why ?? "\(error)")")
            break
        }
        let live = LiveChurch.now.position.map { "\($0.by) \($0.page + 1)" } ?? "nobody"
        seen.append("anna \(phones["anna"]!.shows), ben \(phones["ben"]!.shows), leads \(live), ends \(phones["anna"]!.ends) \(phones["ben"]!.ends)")
    }
    print(seen.joined(separator: "; "))
    try? FileManager.default.removeItem(at: home)
}
