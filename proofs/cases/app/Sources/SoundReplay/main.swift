import Foundation

// Replays, on the app's own tuner and audio session, orders of pages, calls and answers on one phone. It holds three rules of
// proofs/tla/SoundSession.tla: R12 and ChimeFits after every step, and TunerComesBack after every order, once its call has ended, its notes are over and its
// questions are answered. One order a line, its steps parted by ";" or ",":
//
//   show, leave                 the Tuner page shows; it is left, or stage mode covers it
//   behind, front               the app goes behind another app or the lock screen, and comes back
//   allow, refuse               the person answers the microphone question
//   call, end, end without offer    a call takes the audio; it ends, with iOS offering the audio back or not
//   note, note ends, retune     Hear the note plays and ends; another tuning is picked
//   finish, chime ends          a string finishes and its chime plays; the chime is over
//   headphones                  headphones come or go, and iOS stops the microphone's engine
//
// After ";" the work the app left waiting runs before the next step; after "," the next step comes first. The line prints whether the tuner
// listens in the end, or the rule that was broken.
//
// "every <n> after <order>" plays every order of up to n more of those steps after that one, each parted both ways.

setvbuf(stdout, nil, _IOLBF, 0)

typealias Step = (name: String, waits: Bool)

@MainActor func replay(_ order: [Step]) -> (ending: String, opened: Bool, chimed: Bool, next: [String], broken: Bool) {
    let phone = TunerPhone()
    var broken: String?
    for (n, step) in order.enumerated() {
        phone.make(step.name)
        if !phone.keepsR12 { broken = "R12 broken after step \(n + 1), \(step.name)" }
        if !phone.keepsChimeFits { broken = "ChimeFits broken after step \(n + 1), \(step.name)" }
        if broken == nil, step.waits {
            phone.rest()
            if !phone.keepsR12 { broken = "R12 broken after step \(n + 1), \(step.name), once the waiting work ran" }
            if !phone.keepsChimeFits { broken = "ChimeFits broken after step \(n + 1), \(step.name), once the waiting work ran" }
        }
        if broken != nil { break }
    }
    let result = (phone.ending, phone.everOpen, phone.everSounded, phone.next)
    if broken == nil, !phone.comesBack() { broken = "TunerComesBack broken: \(phone.ending) after the call ended" }
    if broken == nil, !phone.keepsR12 { broken = "R12 broken once the call ended" }
    // What a broken tuner keeps, the next order would start with, so none is played after it.
    if broken == nil, !phone.close() { broken = "R12 broken, or the audio session kept, after the page was left at the end" }
    return (broken ?? result.0, result.1, result.2, result.3, broken != nil)
}

@MainActor func every(_ depth: Int, after start: [Step]) -> String {
    var orders = [start]
    var played = 0
    var opened = 0
    var chimed = 0
    for length in 0...depth {
        var longer: [[Step]] = []
        for order in orders {
            let result = replay(order)
            guard !result.broken else { return "\(result.ending): \(order.map { $0.name + ($0.waits ? ";" : ",") }.joined(separator: " "))" }
            played += 1
            if result.opened { opened += 1 }
            if result.chimed { chimed += 1 }
            if length < depth { longer += result.next.flatMap { step in [true, false].map { order + [(step, $0)] } } }
        }
        orders = longer
    }
    fputs("\(played) orders of up to \(depth) steps, the microphone opened in \(opened), a chime sounded in \(chimed)\n", stderr)
    return opened > 0 ? "every order keeps the rules" : "the microphone never opened"
}

func steps(_ line: some StringProtocol) -> [Step] {
    var order: [Step] = []
    var name = ""
    for character in line.hasSuffix(",") || line.hasSuffix(";") ? String(line) : line + ";" {
        if character == ";" || character == "," {
            order.append((name.trimmingCharacters(in: .whitespaces), character == ";"))
            name = ""
        } else {
            name.append(character)
        }
    }
    return order
}

var isBroken = false
while let line = readLine() {
    guard !isBroken else {
        print("not played: an order before it broke a rule")
        continue
    }
    let ending: String
    if let all = line.firstMatch(of: /^every (\d+) after (.+)$/) {
        ending = every(Int(all.1)!, after: steps(all.2))
    } else {
        ending = replay(steps(line)).ending
    }
    isBroken = ending.contains(" broken")
    print(ending)
}
