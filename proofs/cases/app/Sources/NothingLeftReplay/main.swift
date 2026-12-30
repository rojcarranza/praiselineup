import Foundation

@testable import PraiseLineup

// Fills every place the app keeps something, then leaves in each way there is, and lists what is left (R9 and R23, widened). One order a line:
//
//   <way> [stage] [full] [restart] [next]
//
// <way> is keep (Sign out with Keep my songs), erase (Sign out, erasing the phone), justme (Start over for a person who never signed in),
// leave (the open group), leave-other (a group that is not open) or ended (the server ends the sign-in). With "full" the phone has no free
// space from just before it until after the app was opened again. With "restart" the app is stopped at every moment of it, and opened again without
// and then with a connection. With "next" another person signs in afterwards, and with "stage" she
// is on stage. Each order first checks the table: that this program fills each place in it.
//
// It prints "kept", or what is left or lost. places.tsv says what each place keeps, and `Census` finds a place the table does not know.

setvbuf(stdout, nil, _IOLBF, 0)
let folder = (FullDisk.folder ?? FileManager.default.temporaryDirectory).appendingPathComponent("left-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

enum Way: String {
    case keep, erase, justme, leave
    case leaveOther = "leave-other"
    case ended
    var erases: Bool { self == .erase || self == .justme }
    var leaving: Set<String> {
        switch self {
        case .leave: ["grace"]
        case .leaveOther: ["hope"]
        default: ["grace", "hope"]
        }
    }
}

var fresh: Census!

/// When a phone is looked at: before it was opened again, after, or once another person has signed in. While it has no free space the store's file
/// can only be deleted, not changed, so what is in it counts once there is room, and until then only what the app shows of it.
enum Moment: Equatable {
    case atOnce(full: Bool)
    case reopened(full: Bool)
    case next
}

/// What is wrong with a phone that has left in this way: what is left that should not be, and what is lost that should have stayed.
/// `cutShort`: the phone was full, or the app was stopped, at some moment of it.
@MainActor func faults(_ way: Way, _ now: Census, since before: Census, _ moment: Moment, cutShort: Bool) -> [String] {
    var faults: [String] = []
    for place in Set(now.places.keys).union(before.places.keys).sorted() {
        if !way.erases, [.atOnce(full: true), .reopened(full: true)].contains(moment), place.hasPrefix("church.json") { continue }
        guard let row = PlaceRow.all.first(where: { $0.place == place }) else {
            faults.append("places.tsv has no row for \(place)")
            continue
        }
        let owners = now.owners(place)
        let had = before.owners(place)
        let same = Census.plain(now.places[place]) == Census.plain(before.places[place])
        // A list a full phone could not write again is not there, which its readers take as a new phone's.
        let new = now.places[place] == nil || Census.plain(now.places[place]) == Census.plain(fresh.places[place])
        var after =
            switch way {
            case .keep: row.keep
            case .erase, .justme: row.erase
            case .ended: row.ended
            case .leave, .leaveOther: row.leave
            }
        if after == .launch { after = moment == .atOnce(full: false) || moment == .atOnce(full: true) ? .waits : .goes }
        // Another person's sign-in may change anything of Anna's but her own songs, and no group of hers waits any longer.
        if moment == .next { after = after == .own && row.place.hasPrefix("church.json ownSongs") ? .own : .changes }
        let left = owners.intersection(way.leaving)
        if after != .waits, !left.isEmpty { faults.append("\(place) holds \(left.sorted().joined(separator: " and "))") }
        // The app works a cache's entries out again. Its file is deleted before what stays is written again, so a full phone or a stopped app loses it.
        let mayGo = cutShort && place.hasPrefix("file caches/") && now.places[place] == nil
        let lost = mayGo ? [] : had.subtracting(owners).subtracting(after == .waits ? [] : way.leaving)
        switch after {
        case .goes where !new: if left.isEmpty { faults.append("\(place) is not as on a new phone") }
        case .stays where !same: faults.append("\(place) changed")
        // Stage mode plans no reminder, so they come when it ends.
        case .own where had.isEmpty && place == "practice reminders": break
        case .own where had.isEmpty && !same && !mayGo: faults.append("\(place) changed")
        case .own where !lost.isEmpty, .waits where !lost.isEmpty: faults.append("\(place) lost \(lost.sorted().joined(separator: " and "))")
        default: break
        }
    }
    return faults
}

/// What the app's own pages show that they should not.
@MainActor func shown(_ way: Way, _ phone: Phone) -> [String] {
    let owners = Census.ownersOnPage(phone.app.pages)
    let left = owners.intersection(way.leaving)
    var faults = left.isEmpty ? [] : ["the app shows \(left.sorted().joined(separator: " and "))"]
    if way.erases, owners.contains(Census.own) { faults.append("the app shows Anna's own") }
    if !way.erases, !owners.contains(Census.own) { faults.append("the app no longer shows Anna's own") }
    return faults
}

/// What shows that a way out had begun when it was cut short: with nothing here Anna is still signed in, or still in the group, with everything in
/// place.
@MainActor func begun(_ way: Way, _ now: Census, _ phone: Phone, since before: Census) -> [String] {
    if way != .justme, !phone.app.account.isSignedIn { return ["she is signed out"] }
    return before.places.keys.sorted().filter { place in
        // What the system shows of an app that was stopped ends with it, and a launch empties some places by itself.
        guard let row = PlaceRow.all.first(where: { $0.place == place }), row.keep != .launch, place != "Lock Screen",
            place != "file shared/shared-songs/*.json"
        else { return false }
        return row.keep == .stays && Census.plain(now.places[place]) != Census.plain(before.places[place])
            || !before.owners(place).isSubset(of: now.owners(place))
    }
}

@MainActor func go(_ way: Way, _ app: App) async {
    switch way {
    case .keep: await app.account.signOut(.keepSongs)
    case .erase: await app.account.signOut(.erase)
    case .justme: app.store.wipe()
    case .leave, .leaveOther: _ = await app.account.leaveChurch(UUID(uuidString: GroupsServer.groups[way == .leave ? 0 : 1].id)!)
    case .ended:
        GroupsServer.now.endSignIn()
        await app.engine.syncNow()
    }
    await app.rest()
}

@MainActor func play(_ order: [String]) async -> String {
    guard let way = Way(rawValue: order[0]) else { return "no way out is named \(order[0])" }
    let full = order.contains("full")
    let restarts = order.contains("restart")
    let next = order.contains("next")
    let stage = order.contains("stage")
    GroupsServer.now = GroupsServer()
    let phone = Phone(in: folder.appendingPathComponent(UUID().uuidString))
    defer { phone.putAway() }
    await phone.open()
    await Fill.every(phone, signedIn: way != .justme, onStage: stage)
    let before = Census(phone)
    if way != .justme, let gap = unfilled(before, onStage: stage) { return gap }

    if full { phone.fill(true) }
    var stopped: [(phone: Phone, server: GroupsServer)] = []
    if restarts { Moments.seen = { stopped.append((Phone(in: folder.appendingPathComponent(UUID().uuidString), like: phone), GroupsServer.now.copy())) } }
    await go(way, phone.app)
    Moments.seen = nil
    defer { for (phone, _) in stopped { phone.putAway() } }

    var wrong = shown(way, phone) + faults(way, Census(phone), since: before, .atOnce(full: full), cutShort: full)
    if !wrong.isEmpty { return list("at once", wrong) }
    for connected in [false, true] {
        GroupsServer.now.isOffline = !connected
        phone.close()
        await phone.open()
        wrong = shown(way, phone) + faults(way, Census(phone), since: before, .reopened(full: full), cutShort: full)
        if !wrong.isEmpty { return list("opened again \(connected ? "with" : "without") a connection", wrong) }
    }
    if full {
        phone.fill(false)
        phone.close()
        await phone.open()
        wrong = shown(way, phone) + faults(way, Census(phone), since: before, .reopened(full: false), cutShort: full)
        if !wrong.isEmpty { return list("opened again with room", wrong) }
    }
    if next {
        GroupsServer.now.letsBenIn = true
        await phone.app.account.signInForTest(id: "ben", name: "Ben")
        await phone.app.engine.syncNow()
        await phone.app.rest()
        let left = Census.ownersOnPage(phone.app.pages).intersection(way.leaving)
        wrong =
            (left.isEmpty ? [] : ["the app shows \(left.sorted().joined(separator: " and "))"])
            + faults(way, Census(phone), since: before, .next, cutShort: full)
        if !wrong.isEmpty { return list("once Ben signed in", wrong) }
    }
    phone.close()
    for (number, (phone, server)) in stopped.enumerated() {
        GroupsServer.now = server
        for connected in [false, true] {
            server.isOffline = !connected
            if full { phone.fill(true) }
            await phone.open()
            let now = Census(phone)
            wrong = shown(way, phone) + faults(way, now, since: before, .reopened(full: full), cutShort: true)
            let begun = begun(way, now, phone, since: before)
            phone.close()
            if !begun.isEmpty, !wrong.isEmpty {
                return list(
                    "stopped at moment \(number + 1) of \(stopped.count) and opened \(connected ? "with" : "without") a connection",
                    wrong + ["it had begun: \(begun.joined(separator: ", "))"])
            }
        }
    }
    if restarts, stopped.isEmpty { return "the app was stopped nowhere" }
    FileHandle.standardError.write(Data("\(order.joined(separator: " ")): \(before.places.count) places, stopped at \(stopped.count) moments\n".utf8))
    return "kept"
}

func list(_ step: String, _ faults: [String]) -> String { "\(step): \(faults.joined(separator: "; "))" }

/// The first thing that keeps the table and what was filled apart: a place nobody listed, or a listed one that stayed empty.
@MainActor func unfilled(_ census: Census, onStage: Bool) -> String? {
    let rows = Dictionary(uniqueKeysWithValues: PlaceRow.all.map { ($0.place, $0) })
    let unknown = census.fields.union(census.places.keys).filter { rows[$0] == nil }.sorted()
    // Stage mode puts the app on the Lock Screen, and no reminder is planned while it runs.
    let elsewhere = onStage ? ["practice reminders"] : ["Lock Screen", "settings stageActivityMayBeShowing"]
    let empty = rows.values.filter {
        $0.empty == nil && !elsewhere.contains($0.place)
            && (census.places[$0.place] == nil || $0.erase != .stays && Census.plain(census.places[$0.place]) == Census.plain(fresh.places[$0.place]))
    }.map(\.place).sorted()
    let faults = unknown.map { "places.tsv has no row for \($0)" } + empty.map { "the check puts nothing in \($0)" }
    return faults.isEmpty ? nil : list("filled", faults)
}

do {
    GroupsServer.now = GroupsServer()
    let phone = Phone(in: folder.appendingPathComponent("fresh"))
    await phone.open()
    fresh = Census(phone)
    phone.close()
    phone.putAway()
}
while let line = readLine() {
    let order = line.split(separator: " ").map(String.init)
    if order == ["census"] {
        // To make the table: every place, with whose things are in it.
        GroupsServer.now = GroupsServer()
        let phone = Phone(in: folder.appendingPathComponent(UUID().uuidString))
        await phone.open()
        await Fill.every(phone, signedIn: true, onStage: false)
        for (place, words) in Census(phone).places.sorted(by: { $0.key < $1.key }) {
            print(
                "\(place)\t\(Census.owners(words).sorted())\t\(fresh.places[place] == nil ? "new" : "also fresh")\t\(words.prefix(70).replacing("\n", with: " "))"
            )
        }
        phone.close()
        phone.putAway()
        continue
    }
    print(await play(order))
}
try? FileManager.default.removeItem(at: folder)
