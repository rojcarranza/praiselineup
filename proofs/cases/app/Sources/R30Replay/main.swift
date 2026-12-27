import Domain
import Foundation

@testable import PraiseLineup

// Replays, on the app's own code, a person who saves songs, theirs and their groups', and leaves the groups.
//
//   R30Replay <part> <of> <folder>    play one share of the orders, so several run at once, with the phone's files in the folder

enum Move: String, CaseIterable {
    /// A page a new song is made on opens, for Mine or for the church: the song editor, an import up to its review, Combine songs.
    case open, openForChurch, startImport, importForChurch, openCombine, combineForChurch
    case save, share, edit, copy, delete, change, sync, relaunch
    /// The server ends the sign-in and the phone hears of it; the person signs in again; and both, one right after the other.
    case endSignIn, signInAgain, expire
    case leaveChurch, leaveBand, removedFromChurch, removedFromBand, joinChurch, leaveChurchAgain

    var opensPage: Bool { [.open, .openForChurch, .startImport, .importForChurch, .openCombine, .combineForChurch].contains(self) }
    var needsSignIn: Bool { [.leaveChurch, .leaveBand, .joinChurch, .leaveChurchAgain].contains(self) }
}

/// Every order of the moves, each made once.
func orders(_ moves: [Move]) -> [[Move]] {
    guard !moves.isEmpty else { return [[]] }
    return moves.flatMap { move in orders(moves.filter { $0 != move }).map { [move] + $0 } }
}

func comes(_ first: Move, before second: Move, in order: [Move]) -> Bool {
    guard let a = order.firstIndex(of: first), let b = order.firstIndex(of: second) else { return true }
    return a < b
}

/// A song is saved from its open page, which a relaunch closes; a group is joined after it was left; and with nobody signed in no group is
/// on the screen to leave or join.
func possible(_ order: [Move]) -> Bool {
    let page = order.first(where: \.opensPage) ?? .open
    if let open = order.firstIndex(of: page), let relaunch = order.firstIndex(of: .relaunch), let save = order.firstIndex(of: .save),
        open < relaunch, relaunch < save
    {
        return false
    }
    if let end = order.firstIndex(of: .endSignIn), let back = order.firstIndex(of: .signInAgain) {
        guard end < back, !order[end..<back].contains(where: \.needsSignIn) else { return false }
    }
    return comes(page, before: .save, in: order) && comes(.save, before: .delete, in: order) && comes(.leaveChurch, before: .joinChurch, in: order)
        && comes(.joinChurch, before: .leaveChurchAgain, in: order)
}

/// Leaving both groups in every order, by the person or by a leader, with songs saved around it and other things happening.
func cases() -> [[Move]] {
    let away: [Move] = [.endSignIn, .signInAgain]
    var all: [[Move]] = []
    for church in [Move.leaveChurch, .removedFromChurch] {
        for band in [Move.leaveBand, .removedFromBand] {
            for other in [Move.edit, .copy, .change, .sync, .relaunch, .expire] { all += orders([.open, .save, other, church, band]) }
        }
    }
    // A song is saved, in the app or from the share panel, before, while and after nobody is signed in.
    for (church, band) in [(Move.leaveChurch, Move.leaveBand), (.removedFromChurch, .removedFromBand)] {
        for song in [[Move.open, .save], [.openForChurch, .save], [.share]] { all += orders(song + away + [church, band]) }
    }
    for page in [Move.startImport, .importForChurch, .openCombine, .combineForChurch] {
        all += orders([page, .save] + away + [.leaveChurch, .leaveBand])
        for other in [Move.change, .sync, .relaunch] { all += orders([page, .save, other, .leaveChurch, .leaveBand]) }
    }
    for other in [Move.change, .sync, .relaunch, .expire] { all += orders([.openForChurch, .save, other, .leaveChurch, .leaveBand]) }
    // The new song is deleted and the one from the share panel stays.
    all += orders([.open, .save, .delete, .share, .leaveChurch, .leaveBand])
    for song in [[Move.open, .save], [.openForChurch, .save], [.share]] {
        all += orders(song + [.leaveChurch, .joinChurch, .leaveChurchAgain, .leaveBand])
    }
    return all.filter(possible)
}

/// What the rule forbids: a song of the person's own is not among their songs, or reads otherwise than they left it. And what a song picked for a
/// group is held to: it is the group's while they are in it.
@MainActor
func broken(_ phone: Phone) -> String? {
    let state = phone.store.state
    let elsewhere = state.customSongs.filter { $0.own != true } + state.groups.values.flatMap(\.songs) + state.looseRows.songs
    for (id, song) in phone.mine {
        guard let held = state.ownSongs.first(where: { $0.id == id }) else {
            return "\(song.title) is \(elsewhere.contains { $0.title == song.title } ? "not in Mine" : "not on the phone")"
        }
        if held.title != song.title || held.chordPro != song.chordPro || held.archived == true { return "\(song.title) changed" }
        if phone.edited.contains(id), let what = phone.missing(on: id) { return "\(song.title) lost its \(what)" }
    }
    for title in phone.deleted where state.ownSongs.contains(where: { $0.title == title }) { return "\(title) came back after its delete" }
    if let title = phone.churchSong, phone.isIn(.church) {
        let rows = state.groups[GroupServer.id(.church)]?.songs ?? []
        if !rows.contains(where: { $0.title == title }) { return "\(title), picked for the church, is not the church's" }
    }
    return nil
}

@MainActor
func play(_ order: [Move], in folder: URL) async -> (left: Bool, broken: String?) {
    GroupServer.now = GroupServer()
    let phone = await Phone(in: folder)
    guard phone.groupCount == 2 else { fatalError("the phone does not hold both groups: \(phone.groupCount)") }
    for move in order {
        switch move {
        case .open, .openForChurch, .startImport, .importForChurch, .openCombine, .combineForChurch: await phone.open(move)
        case .save: phone.save()
        case .share: phone.share()
        case .edit: phone.edit()
        case .copy: phone.copyToOpenGroup()
        case .delete: phone.delete()
        case .change: await phone.switchGroup()
        case .sync: await phone.sync()
        case .relaunch: await phone.relaunch()
        case .endSignIn: await phone.endSignIn()
        case .signInAgain: await phone.signIn()
        case .expire:
            await phone.endSignIn()
            await phone.signIn()
        case .leaveChurch, .leaveChurchAgain: await phone.leave(.church)
        case .leaveBand: await phone.leave(.band)
        case .joinChurch: await phone.joinChurch()
        case .removedFromChurch:
            GroupServer.now.remove(from: .church)
            await phone.sync()
        case .removedFromBand:
            GroupServer.now.remove(from: .band)
            await phone.sync()
        }
        phone.forgetLeftGroups()
        if let broken = broken(phone) { return (false, "after \(move.rawValue), \(broken)") }
    }
    return (GroupServer.now.memberOf.isEmpty && phone.store.state.groups.isEmpty, nil)
}

let part = Int(CommandLine.arguments[1])!
let of = Int(CommandLine.arguments[2])!
let folder = URL(fileURLWithPath: CommandLine.arguments[3])
var played = 0
var left = 0
var failed = 0
for (number, order) in cases().enumerated() where number % of == part {
    let home = folder.appendingPathComponent("\(number)")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    let result = await play(order, in: home)
    played += 1
    left += result.left ? 1 : 0
    if let what = result.broken {
        failed += 1
        print("broken: \(order.map(\.rawValue).joined(separator: ", ")): \(what)")
    }
    try? FileManager.default.removeItem(at: home)
}
print("\(played) \(left) \(failed)")
