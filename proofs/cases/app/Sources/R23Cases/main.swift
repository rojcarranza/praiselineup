import Foundation

@testable import PraiseLineup

// Reads R23's cases, one a line, plays each on a phone of its own and prints everything the phone keeps at the end, by where it is kept.
// A case is "<step> ; <step> ; ..."; `R23_cases.py` says what each step is.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("r23-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0
while let line = readLine() {
    number += 1
    let phone = Phone(in: folder.appendingPathComponent("\(number)"))
    for step in line.split(separator: ";") { await phone.make(step.split(separator: " ").map(String.init)) }
    print(phone.left.joined(separator: " "))
    phone.putAway()
}
