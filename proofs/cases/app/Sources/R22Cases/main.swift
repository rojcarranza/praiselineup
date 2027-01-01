import Domain
import Foundation

@testable import PraiseLineup

// Reads R22's cases, one a line, and prints every signal that left the phone, in order. A case's form is in proofs/cases/R22_cases.py.
//
// The app has one `Analytics` and one `SessionMirror`, so the cases are played one after another, each on a new store after an erase.

setvbuf(stdout, nil, _IOLBF, 0)
// Before anything reads the date, and before `Analytics.shared` is made: it then sends to that address in place of TelemetryDeck's.
PLClock.pinToTestDay()
// Its random number is kept in the settings. Started by hand, without settings-in-memory.sh, programs of one name share those on a Mac whatever
// their home folder, so each has its own data root.
let root = "r22-\(UUID().uuidString)"
UserDefaults.standard.register(defaults: ["plAnalyticsEcho": SignalService.address, "plDataRoot": root])
precondition(DataRoot.current?.id == root, "the program has no settings of its own")
defer { UserDefaults().removePersistentDomain(forName: DataRoot.suiteName(for: root)) }
URLProtocol.registerClass(SignalService.self)
precondition(ProcessInfo.processInfo.environment["LIBDISPATCH_COOPERATIVE_POOL_STRICT"] == "1", "run this through proofs/cases/R22.sh")

let folder = FileManager.default.temporaryDirectory.appendingPathComponent("r22-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0
while let line = readLine() {
    number += 1
    let phone = CountedPhone(in: folder.appendingPathComponent("\(number)"))
    for step in line.split(separator: ";") {
        await phone.make(step.split(separator: " ").map(String.init))
        await SignalService.settle()
    }
    print(SignalService.said)
}
