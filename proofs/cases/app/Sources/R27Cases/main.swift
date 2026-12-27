import Domain
import Foundation

@testable import PraiseLineup

// Reads R27's cases, one a line, and prints the app's reminders that arrived, each with its kind (p for practice, d for day before) and time. A
// case's form is in proofs/cases/R27_cases.py.

setvbuf(stdout, nil, _IOLBF, 0)
// Day 0 is the test day, Wednesday 11 November 2026: no zone a case names changes its clocks in the days after it.
PLClock.pinToTestDay()
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("r27-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }

let dayZero = ISO8601DateFormatter().date(from: "2026-11-11T00:00:00Z")!
let zones = [
    "amsterdam": "Europe/Amsterdam", "london": "Europe/London", "newyork": "America/New_York", "kolkata": "Asia/Kolkata", "tokyo": "Asia/Tokyo",
]

/// "3-20:30": 20:30 UTC on day 3.
func moment(_ text: String) -> Date {
    let parts = text.split(separator: "-")
    return dayZero.addingTimeInterval(Double(Int(parts[0])! * 1440 + minute(String(parts[1]))) * 60)
}
func minute(_ text: String) -> Int {
    let parts = text.split(separator: ":").map { Int($0)! }
    return parts[0] * 60 + parts[1]
}
func text(_ time: Date) -> String {
    let minutes = Int(time.timeIntervalSince(dayZero)) / 60
    return String(format: "%d-%02d:%02d", minutes / 1440, minutes % 1440 / 60, minutes % 60)
}

while let line = readLine() {
    let name = "r27-\(UUID().uuidString)"
    let phone = await PlayersPhone(in: folder.appendingPathComponent(name), name: name, at: moment("0-08:00"))
    for step in line.split(separator: ";").map({ $0.split(separator: " ").map(String.init) }) {
        switch step[0] {
        case "date": await phone.hear(step[1], at: moment(step[2]), songs: step.count > 3)
        case "drop": await phone.drop(step[1])
        case "remind": await phone.remind(step[1] == "off" ? nil : minute(step[1]))
        case "stage": await phone.stage(true)
        case "exit": await phone.stage(false)
        case "behind": await phone.go(toFront: false)
        case "front": await phone.go(toFront: true)
        case "close": await phone.close()
        case "zone": PlayersPhone.travel(to: zones[step[1]]!)
        case "until": await phone.wait(until: moment(step[1]))
        case "push": phone.dayBefore()
        case "slow": phone.hold(Int(step[1])!)
        case "added": await phone.letGo()
        default: fatalError("no step is named \(step[0])")
        }
    }
    print(phone.arrived.isEmpty ? "-" : phone.arrived.map { "\($0.kind) \(text($0.time))" }.joined(separator: ", "))
    UserDefaults().removePersistentDomain(forName: name)
}
