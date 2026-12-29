import Domain
import Foundation

@testable import PraiseLineup

// Replays, on the app's own code, orders in which Anna's phone learns she is outside a group, and holds R16 of proofs/tla/GroupContent.tla after
// every step with nothing on its way: no page, stage mode, Lock Screen, widget, share panel, calendar entry to come, practice reminder or
// day-before reminder holds a word of a group the phone knows she is outside of. She starts signed in, in Grace (open) and Hope, with Calendar on.
// One order a line, its steps parted by ";":
//
//   remind <on|off>            the daily practice reminder is switched, which plans a week of them again
//   stage, exit                stage mode opens on the open group's next date, or closes
//   remove <grace|hope>        another leader takes Anna out of the group
//   sync, reopen, refresh, open  the phone syncs, comes back to the front, reads the open group again, or opens the other group
//   leave <grace|hope>, out <keep|erase>, end
//                              she leaves, signs out, or the server ends her sign-in, which the phone hears at its next request
//   late, stall                a request of the next step is held, answered before it is let go or only then: each one in turn, on a new phone
//   go                         the held request goes on
//   full                       the phone has no room left: the folder it shares with its widget and extensions refuses every new file
//   slow <n>, added            the n-th practice reminder handed to the system from now on waits there, until "added"
//
// It prints "kept", or the step and place where the rule broke.

setvbuf(stdout, nil, _IOLBF, 0)
PLClock.pinToTestDay()
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("groups-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }

struct Broken: Error { var what: String }

/// Plays the order with the request `number` of a held step held; false when that step sends fewer.
@MainActor func play(_ order: String, holding number: Int, in home: URL) async throws -> Bool {
    GroupsServer.now = GroupsServer()
    let server = GroupsServer.now
    let phone = await GroupsPhone(in: home)
    for group in ["in-grace", "in-hope"] {
        let places = Set(phone.shown.filter { $0.words.contains(group) }.map(\.place))
        let wanted: Set =
            group == "in-grace"
            ? ["Library", "Home", "the feed", "the widget", "the share panel", "the calendar", "a day-before reminder"] : ["the calendar"]
        precondition(places.isSuperset(of: wanted), "at the start \(group) shows only in \(places.sorted())")
    }

    var holds = false
    var signedOut = false
    for (n, text) in order.split(separator: ";").enumerated() {
        let step = text.split(separator: " ").map(String.init)
        let value = step.count > 1 ? step[1] : ""
        switch step[0] {
        case "late", "stall":
            server.hold(number, GroupsServer.Hold(rawValue: step[0])!)
            holds = true
            continue
        case "remove": server.remove(from: value)
        case "end": server.endSignIn()
        case "go":
            server.letGo()
            await phone.rest()
        default: await phone.make(step[0], value)
        }
        if holds {
            holds = false
            if !server.stopHolding() { return false }
        }
        if step == ["remind", "on"], !phone.isHoldingAdd {
            precondition(phone.shown.contains { $0.place == "a practice reminder" && $0.words.contains("in-") }, "no practice reminder names a group's song")
        }
        if step[0] == "stage" { precondition(phone.shown.contains { $0.place == "the Lock Screen" }, "nothing shows on the Lock Screen") }
        signedOut = signedOut || !phone.account.isSignedIn
        let outside = signedOut ? ["grace", "hope"] : server.toldOutside
        guard !phone.isHoldingAdd else { continue }
        for (place, words) in phone.shown {
            for group in outside where words.contains("in-\(group)") {
                throw Broken(what: "after step \(n + 1), \(place) shows \(group)")
            }
        }
    }
    precondition(!server.isHolding && !phone.isHoldingAdd, "something is still held")
    precondition(signedOut || !server.toldOutside.isEmpty, "the phone never learned that Anna is outside a group")
    return true
}

while let line = readLine() {
    var number = 0
    do {
        let holds = line.contains("late") || line.contains("stall")
        while true {
            let home = folder.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: home) }
            guard try await play(line, holding: number + 1, in: home) else { break }
            number += 1
            if !holds { break }
        }
        precondition(number > 0, "the held step sent no request")
        FileHandle.standardError.write(Data("\(line): \(number) played\n".utf8))
        print("kept")
    } catch let error as Broken { print("\(error.what)") }
}
