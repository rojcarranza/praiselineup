import Foundation

@testable import PraiseLineup

// Replays, on the app's own code, orders of sign-ins and sign-outs on one phone, and holds R10 of proofs/tla/PushRegistration.tla after every
// step with no request on its way. One order a line, its steps parted by ";":
//
//   token                        Apple gives this launch of the app the phone's push token
//   in <anna|ben>, out, erase    a person signs in, signs out keeping their songs, or signs out and erases the phone
//   mute <kind>                  the person mutes a kind of push
//   active, reopen               the app comes back to the front, or was closed and is opened again, before Apple gives this launch the token
//   offline, online              the phone's connection
//   lose, unheard, fail or hold, then register or unregister
//                                the next one never reaches the server, is done but its answer is lost, is answered with a 503, or waits
//   go                           the waiting request reaches the server
//
// It prints whom the server pushes to on the phone in the end and whose old sign-ins it still accepts, or the step after which the rule was
// broken.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("push-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }
var number = 0

@MainActor func replay(_ order: String, in home: URL) async -> String {
    PushServer.now = PushServer()
    let server = PushServer.now
    let phone = PushPhone(in: home)
    /// The people the app was closed on while it still owed them an unregister, which the rule lets go.
    var closedFirst: Set<String> = []
    func owed() -> Set<String> { Set(phone.push.device.removals.compactMap { server.alive[$0.session] }) }

    for (n, text) in order.split(separator: ";").enumerated() {
        let step = text.split(separator: " ").map(String.init)
        switch step[0] {
        case "offline", "online": server.offline = step[0] == "offline"
        case "go":
            server.letGo()
            await phone.rest()
        case "lose", "unheard", "fail", "hold": server.troubles[step[1]] = PushServer.Trouble(rawValue: step[0])!
        default:
            if step[0] == "reopen" { closedFirst.formUnion(owed()) }
            await phone.make(step[0], step.count > 1 ? step[1] : "")
        }
        guard server.held == nil, let person = server.row?.person, person != phone.person else { continue }
        if !owed().contains(person), !closedFirst.contains(person) {
            return "R10 broken after step \(n + 1): \(person) signed out, and the phone owes no unregister the server would take"
        }
    }
    precondition(server.troubles.isEmpty && server.held == nil, "a step waits for a request that never came")
    let left = Set(server.alive.filter { $0.key != phone.session }.values).sorted()
    return (server.row.map { "pushes to \(([$0.person] + $0.muted).joined(separator: " without "))" } ?? "pushes to nobody")
        + (left.isEmpty ? "" : ", still accepts an old sign-in of \(left.joined(separator: " and "))")
}

while let line = readLine() {
    number += 1
    print(await replay(line, in: folder.appendingPathComponent("\(number)")))
}
