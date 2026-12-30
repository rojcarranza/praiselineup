import Foundation

@testable import PraiseLineup

// Replays, on the app's own code, the orders that break R9 and R11 in the spec (proofs/tla/SessionGroups.tla) and their neighbours: Anna's
// phone waits for an answer when her sign-in ends, and Ben, or Anna again, may sign in before it comes. One order a line:
//
//   <rule> <work> <answered|unanswered> <keep|erase|ended> <nobody|ben|anna> [first] [justme]
//
// <work> is what waits: every request it sends is held in turn, each on a new phone. The server answers it before the sign-in ends and the
// phone hears it late (answered), or only when it is let go (unanswered). Then Anna signs out keeping her own songs (keep) or erasing the
// phone (erase), or the server refuses that very request (ended). With "first" the answer comes before the next person signs in, otherwise
// after. With "justme" the phone was in use before Anna signed in, so whoever signs in next does so from Just me too. It prints "kept", or
// the first request and step where the rule broke. It also says so when more left than the rule asks: what Anna made of her own and the
// starter songs when she signed out keeping her songs, or her saved versions of a group's song when the server ended her sign-in and she
// came back. The Songbook switch Anna turned on before her account could hear of it goes to her account alone, and is there once she is
// back.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("sessions-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: folder) }

struct Broken: Error { var what: String }
/// How often the server's refusal ended Anna's sign-in in this order.
var refusals = 0

@MainActor func check(_ rule: String, _ phone: SharedPhone, signedOut: Bool, _ step: String) throws {
    if rule == "R9", signedOut, phone.person == nil {
        if let kept = phone.kept(["read-by-"] + SharedServer.groups.map { SharedServer.ids(of: $0.name) }) { throw Broken(what: "\(step), \(kept)") }
    }
    if rule == "R11", let person = phone.person {
        for other in SharedServer.people.keys where other != person {
            let theirs = SharedServer.groups.map(\.name).filter { !SharedServer.now.members[person]!.contains($0) }
            if let kept = phone.kept(["read-by-\(other)"] + theirs.map(SharedServer.ids)) { throw Broken(what: "\(step), \(kept)") }
        }
        for (place, words) in phone.shown {
            for other in SharedServer.people.keys where other != person && words.contains("read-by-\(other)") {
                throw Broken(what: "\(step), \(person) is shown \(other)'s read in \(place): \(words.prefix(80))".replacingOccurrences(of: "\n", with: " "))
            }
        }
        if person == "ben", SharedServer.now.songbook["ben"]! { throw Broken(what: "\(step), Ben's account has Anna's Songbook switch") }
        if person == "ben", phone.store.showStarterSongs { throw Broken(what: "\(step), Ben is shown Anna's Songbook switch") }
    }
}

/// Plays the order with the request `number` held; nil when the work sends fewer.
@MainActor func play(_ order: [String], holding number: Int, in home: URL) async throws -> String? {
    let (rule, work, end, next) = (order[0], order[1], order[3], order[4])
    SharedServer.now = SharedServer()
    SharedServerLink.answersEarly = order[2] == "answered"
    let server = SharedServer.now
    let phone = SharedPhone(in: home)
    if order.contains("justme") { phone.store.startJustMe() }
    await phone.signIn("anna")
    await phone.engine.syncNow()
    await phone.use()
    let versions = phone.groupVersions
    precondition(versions > 0 && phone.kept([SharedServer.ids(of: "Grace")]) != nil && phone.hasOwnThings, "Anna's phone holds nothing to leave")
    precondition(phone.shown.contains { $0.place == "a drawing on a song" }, "Anna's phone holds no drawing")

    var done = false
    server.hold(number, refused: end == "ended")
    let waiting = Task {
        await phone.start(work)
        done = true
    }
    while server.held == nil, !done { try? await Task.sleep(for: .microseconds(200)) }
    server.stopHolding()
    guard let request = server.held?.request else { return nil }

    if end == "ended" {
        server.letGo()
        await waiting.value
        // A request the app can do without: its refusal ends nothing.
        guard phone.person == nil else { return request }
        refusals += 1
    } else {
        await phone.account.signOut(end == "keep" ? .keepSongs : .erase)
        precondition((phone.store.song("mine-1") != nil) == (end == "keep"), "Anna's own song is not where \(end) leaves it")
    }
    let signedOut = end != "ended"
    try check(rule, phone, signedOut: signedOut, "with \(request) on its way, once Anna's sign-in ended")
    if end == "keep", !phone.hasOwnThings { throw Broken(what: "what Anna made of her own and the starter songs left as she signed out") }
    if server.held != nil, order.contains("first") || next == "nobody" {
        server.letGo()
        await waiting.value
        try check(rule, phone, signedOut: signedOut, "once the answer to \(request) came")
    }
    guard next != "nobody" else { return request }
    await phone.signIn(next)
    try check(rule, phone, signedOut: signedOut, "with \(request) of Anna's on its way, once \(next) signed in")
    if end == "ended", next == "anna", phone.groupVersions < versions {
        throw Broken(what: "Anna's saved versions did not wait for her")
    }
    if server.held != nil {
        server.letGo()
        await waiting.value
        try check(rule, phone, signedOut: signedOut, "once the answer to \(request) of Anna's came")
    }
    await phone.engine.syncNow()
    try check(rule, phone, signedOut: signedOut, "after the next sync of \(next)")
    if next == "anna", !phone.hasOwnThings { throw Broken(what: "what Anna made of her own and the starter songs is not there for her") }
    if next == "anna", !server.songbook["anna"]! || !phone.store.showStarterSongs {
        throw Broken(what: "with \(request) on its way as she left, the Songbook switch Anna turned on is not on her account once she is back")
    }
    guard phone.person == next, phone.shown.filter({ $0.place == "a group" && $0.words.contains("read-by-\(next)") }).count == server.members[next]!.count
    else { throw Broken(what: "\(next) is not shown their groups") }
    return request
}

while let line = readLine() {
    let order = line.split(separator: " ").map(String.init)
    var number = 0
    refusals = 0
    do {
        while true {
            let home = folder.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: home) }
            guard try await play(order, holding: number + 1, in: home) != nil else { break }
            number += 1
        }
        precondition(number > 0, "\(order[1]) sent no request")
        precondition(order[3] != "ended" || refusals > 0, "no refusal ended Anna's sign-in")
        FileHandle.standardError.write(Data("\(line): \(number) requests held, \(refusals) refusals\n".utf8))
        print("kept")
    } catch let error as Broken { print(error.what) }
}
