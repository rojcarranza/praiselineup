import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (#1536): while the app stays open, a full round takes the open group's own record from the server's list, as it does for the
/// groups that are not open: this person's role, the name, the parts, the look and the licence number, and whether they are still in it. A
/// change of the parts made here and not sent yet stays.
@MainActor
final class OpenGroupRecordTests: SyncTestCase {
    private let band = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"
    private let bandTeam = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"

    /// One group as `GET churches` lists it, in the shape of `Contract/churches.json`.
    private struct Listed {
        var id: String
        var team: String
        var name = "Probe Church"
        var role: ServerRole = .churchAdmin
        var kind = "church"
        var parts = ["Vocals", "Keys"]
        var look = (icon: "church", color: "green")
        var licence = "111222"

        var json: String {
            let parts = parts.map { "\"\($0)\"" }.joined(separator: ",")
            return
                #"{"blocked":false,"ccliLicenceNumber":"\#(licence)","color":"\#(look.color)","country":"NL","icon":"\#(look.icon)","id":"\#(id)","kind":"\#(kind)","name":"\#(name)","parts":[\#(parts)],"role":"\#(role.rawValue)"}"#
        }
    }

    private var probe: Listed { Listed(id: church, team: team) }
    private var wanderers: Listed {
        Listed(id: band, team: bandTeam, name: "The Wanderers", role: .member, kind: "band", parts: ["Guitar"], look: ("wave", "gold"), licence: "")
    }

    /// From now on the server has Anna in `groups`: a group she is not in answers 404, and a member may not read the invites.
    private func serve(_ groups: [Listed]) {
        SyncStub.routes["GET churches"] = { _ in (200, "[\(groups.map(\.json).joined(separator: ","))]") }
        for id in [church, band] {
            for key in SyncStub.routes.keys where key.contains("churches/\(id)") { SyncStub.routes[key] = nil }
        }
        for group in groups {
            let path = "churches/\(group.id)"
            let mayInvite = group.role != .member
            SyncStub.routes["GET \(path)"] = { _ in (200, group.json) }
            SyncStub.routes["GET \(path)/members"] = { [me] _ in
                (200, #"[{"teamIDs":["\#(group.team)"],"role":"\#(group.role.rawValue)","displayName":"Anna Probe","userID":"\#(me)"}]"#)
            }
            SyncStub.routes["GET \(path)/teams"] = { [me] _ in
                (200, #"[{"name":"\#(group.kind == "band" ? group.name : "Band")","archived":false,"memberIDs":["\#(me)"],"id":"\#(group.team)"}]"#)
            }
            SyncStub.routes["GET \(path)/invites"] = { _ in mayInvite ? (200, "[]") : (403, #"{"error":true,"reason":"Your role cannot do this"}"#) }
            SyncStub.routes["POST \(path)/invites"] = { _ in
                (200, #"{"expiresAt":"2036-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(group.team)"}"#)
            }
            SyncStub.routes["GET \(path)/changes"] = { _ in (200, self.changesJSON()) }
            SyncStub.routes["GET \(path)/teams/\(group.team)/posts"] = { _ in (200, "[]") }
        }
    }

    /// Anna's phone, signed in and synced, with the first of `groups` open.
    private func phone(_ groups: Listed...) async -> (Store, AccountModel, SyncEngine) {
        stubChurch()
        serve(groups)
        let (store, account, engine) = await device(at: dir)
        await engine.syncNow()
        XCTAssertEqual(store.account?.church?.name, groups[0].name)
        return (store, account, engine)
    }

    // MARK: The role

    /// Every change of role, with one group and with two. The invite link is a leader's: it goes with the role and comes with it.
    func testAFullRoundTakesThePersonsNewRoleInTheOpenGroup() async throws {
        let roles: [ServerRole] = [.churchAdmin, .leader, .member]
        for others in [[], [wanderers]] {
            for old in roles {
                for new in roles where new != old {
                    let change = "\(old.rawValue) to \(new.rawValue), \(others.count + 1) groups"
                    dir = dir.appendingPathComponent(change, isDirectory: true)
                    var group = probe
                    group.role = old
                    stubChurch()
                    serve([group] + others)
                    let (store, account, engine) = await device(at: dir)
                    await engine.syncNow()
                    XCTAssertEqual(store.account?.church?.role, old, change)
                    XCTAssertEqual(account.inviteLink != nil, old.isLeader, change)

                    group.role = new
                    serve([group] + others)
                    await engine.syncNow()
                    XCTAssertEqual(store.account?.church?.role, new, change)
                    XCTAssertEqual(store.isLeader, new.isLeader, change)
                    XCTAssertEqual(account.inviteLink != nil, new.isLeader, "the invite link, \(change)")
                    XCTAssertEqual(engine.status.outcome, .idle, change)
                }
            }
        }
    }

    // MARK: The rest of the record

    func testAFullRoundTakesTheOpenGroupsNamePartsLookAndLicenceNumber() async throws {
        let (store, _, engine) = await phone(probe)
        var changed = probe
        changed.name = "Grace Church"
        changed.parts = ["Vocals", "Drums"]
        changed.look = ("wave", "sky")
        changed.licence = "333444"
        serve([changed])
        await engine.syncNow()
        XCTAssertEqual(store.churchName, "Grace Church")
        XCTAssertEqual(store.parts, ["Vocals", "Drums"])
        XCTAssertEqual(store.openLook, GroupLook(icon: .wave, color: .sky))
        XCTAssertEqual(store.account?.church?.ccliLicenceNumber, "333444")
    }

    /// The server renames a band's one team with the band.
    func testAFullRoundTakesABandsNewNameForItsTeamToo() async throws {
        let (store, _, engine) = await phone(wanderers)
        XCTAssertEqual(store.teamName, "The Wanderers")
        var renamed = wanderers
        renamed.name = "The Travelers"
        serve([renamed])
        await engine.syncNow()
        XCTAssertEqual(store.churchName, "The Travelers")
        XCTAssertEqual(store.teamName, "The Travelers")
    }

    // MARK: In the group or not

    func testAPersonTakenOutOfTheirOnlyGroupLosesItAtTheNextFullRound() async {
        let (store, account, engine) = await phone(probe)
        serve([])
        await engine.syncNow()
        XCTAssertFalse(account.hasChurch)
        XCTAssertEqual(store.groups.count, 0)
        XCTAssertTrue(account.isSignedIn)
        XCTAssertEqual(engine.status.outcome, .idle, "nothing went wrong: the group is gone, not the sync")
    }

    /// The group that opens in its place was only listed so far, so its team is read at once and its feed in the loop's next round.
    func testTheGroupThatOpensInPlaceOfOneAPersonWasTakenOutOfIsRead() async {
        let (store, _, engine) = await phone(probe, wanderers)
        serve([wanderers])
        let rounds = await loop(engine, rounds: 2)
        XCTAssertEqual(store.account?.church?.name, "The Wanderers")
        XCTAssertEqual(store.account?.teamID?.uuidString, bandTeam)
        XCTAssertEqual(rounds.fulls, 1, "the first round has nothing left to read of the group she lost; the second reads the open one in full")
        XCTAssertTrue(SyncStub.log.contains { $0.key == "GET churches/\(band)/teams/\(bandTeam)/posts" })
        XCTAssertEqual(engine.status.outcome, .idle)
    }

    func testAGroupJoinedOnAnotherDeviceShowsBesideAnOnlyGroup() async {
        let (store, _, engine) = await phone(probe)
        serve([probe, wanderers])
        await engine.syncNow()
        XCTAssertEqual(store.groups.map(\.church.name), ["Probe Church", "The Wanderers"])
        XCTAssertEqual(store.account?.church?.name, "Probe Church", "the group that is open stays open")
    }

    // MARK: A change of the parts that waits

    /// A leader adds a part while the round's list is on its way: the list is older than that.
    func testAPartAddedDuringAFullRoundStaysAndIsSent() async throws {
        let (store, _, engine) = await phone(probe)
        let listed = probe.json
        SyncStub.routes["GET churches"] = { _ in
            store.setParts(["Vocals", "Keys", "Drums"])
            return (200, "[\(listed)]")
        }
        await engine.syncNow()
        XCTAssertEqual(store.parts, ["Vocals", "Keys", "Drums"])

        try await sendsParts(["Vocals", "Keys", "Drums"], engine)
        XCTAssertEqual(store.parts, ["Vocals", "Keys", "Drums"])
    }

    /// A part added with no connection, then the app comes back to the front: it asks for the group before the part is sent.
    func testAPartAddedOfflineStaysWhenTheAppComesBackAndIsSent() async throws {
        let (store, account, engine) = await phone(probe)
        store.setParts(["Vocals", "Keys", "Drums"])
        await account.restore()
        XCTAssertEqual(store.parts, ["Vocals", "Keys", "Drums"])
        try await sendsParts(["Vocals", "Keys", "Drums"], engine)
    }

    /// Intent: the parts list is saved whole, as the away days are, so a leader's change must keep what another leader changed since this
    /// phone last read it. The change is made offline and goes after a restart of the app.
    func testAChangeOfThePartsKeepsWhatAnotherLeaderChanged() async throws {
        let theirs = [
            ("added Bass", ["Vocals", "Keys", "Bass"]), ("took off Vocals", ["Keys"]), ("added Drums too", ["Vocals", "Keys", "Drums"]),
        ]
        let mine: [(name: String, lists: [[String]], result: ([String]) -> [String])] = [
            ("add", [["Vocals", "Keys", "Drums"]], { $0.contains("Drums") ? $0 : $0 + ["Drums"] }),
            ("edit", [["Vocals", "Piano"]], { $0.filter { $0 != "Keys" } + ["Piano"] }),
            ("remove", [["Vocals"]], { $0.filter { $0 != "Keys" } }),
            ("add Bass and take it off", [["Vocals", "Keys", "Bass"], ["Vocals", "Keys"]], { $0.filter { $0 != "Bass" } }),
            ("take Vocals off and add it again", [["Keys"], ["Keys", "Vocals"]], { $0.filter { $0 != "Vocals" } + ["Vocals"] }),
        ]
        for there in theirs {
            for here in mine {
                let order = "\(here.name) here, another leader \(there.0)"
                stubChurch()
                serve([probe])
                let folder = dir.appendingPathComponent(order, isDirectory: true)
                let (before, _, first) = await device(at: folder)
                await first.syncNow()
                SyncStub.offline = true
                for parts in here.lists { before.setParts(parts) }
                await first.syncNow()
                XCTAssertEqual(before.outbox, [.parts], order)
                SyncStub.offline = false

                var changed = probe
                changed.parts = there.1
                serve([changed])
                let (store, _, engine) = await device(at: folder)
                let sent = try takesParts()
                await engine.syncNow()
                XCTAssertEqual(sent() ?? there.1, here.result(there.1), order)
                XCTAssertEqual(store.parts, here.result(there.1), order)
                XCTAssertEqual(store.outbox, [], order)
            }
        }
    }

    /// The answer to a save of the parts was lost, and another leader changed the list. When the server took the save, sending it again under its
    /// own key changes nothing; when it did not, their change stays beside this one.
    func testPartsWhoseSaveWasNotAnsweredKeepWhatAnotherLeaderChanged() async throws {
        let (store, _, engine) = await phone(probe)
        store.setParts(["Vocals", "Keys", "Drums"])
        SyncStub.routes["PUT churches/\(church)/parts"] = { _ in (503, #"{"error":true,"reason":"No answer"}"#) }
        await engine.syncLight()
        XCTAssertEqual(store.outbox, [.parts])
        var changed = probe
        changed.parts = ["Vocals", "Keys", "Bass"]
        serve([changed])
        let sent = try takesParts()
        await engine.syncNow()
        XCTAssertEqual(sent(), ["Vocals", "Keys", "Bass", "Drums"])
        XCTAssertEqual(store.parts, ["Vocals", "Keys", "Bass", "Drums"])
    }

    /// The answer to a save of the parts was lost, and the leader was taken out of the group just after their phone read its record, before the save
    /// went again. Back in the group, it is still that save, so a server that took it changes nothing (PRD 6.6 rule 21).
    func testPartsWhoseSaveWasNotAnsweredStayTheSameSaveWhileTheirPersonIsOutOfTheGroup() async throws {
        let (store, _, engine) = await phone(probe)
        let save = "PUT churches/\(church)/parts"
        let changes = "GET churches/\(church)/changes"
        let read = SyncStub.routes[changes]
        SyncStub.routes[save] = { _ in (503, #"{"error":true,"reason":"No answer"}"#) }
        store.setParts(["Vocals", "Keys", "Drums"])
        await engine.syncLight()
        for route in [save, changes] { SyncStub.routes[route] = { _ in (404, #"{"error":true,"reason":"Not Found"}"#) } }
        await engine.syncLight()
        XCTAssertEqual(store.outbox, [.parts])
        XCTAssertNil(store.lastRefusal)

        SyncStub.routes[changes] = read
        _ = try takesParts()
        await engine.syncLight()
        XCTAssertEqual(store.outbox, [])
        let keys = SyncStub.log.filter { $0.key == save }.map(\.saveKey)
        XCTAssertEqual(keys.count, 3)
        XCTAssertEqual(Set(keys).count, 1)
        XCTAssertNotNil(keys[0])
    }

    /// Intent: the server refuses two parts that differ in capitals alone, so when two leaders add the same part each in their own spelling, the
    /// second phone's other changes still arrive and the part stays once, as the server has it.
    func testAPartTwoLeadersSpelledInTheirOwnWayStaysOnce() async throws {
        let (store, _, engine) = await phone(probe)
        XCTAssertTrue(store.addRole("Cello"))
        XCTAssertTrue(store.addRole("Drums"))
        var changed = probe
        changed.parts = ["Vocals", "Keys", "cello"]
        serve([changed])
        let sent = try takesParts()
        await engine.syncNow()
        XCTAssertEqual(sent(), ["Vocals", "Keys", "cello", "Drums"])
        XCTAssertEqual(store.parts, ["Vocals", "Keys", "cello", "Drums"])
        XCTAssertNil(store.lastRefusal)
    }

    /// From now on the server keeps the parts it is sent; the answer is the last list it took.
    private func takesParts() throws -> () -> [String]? {
        nonisolated(unsafe) var taken: [String]?
        SyncStub.routes["PUT churches/\(church)/parts"] = { [self] body in
            var changed = probe
            changed.parts = (try! JSONSerialization.jsonObject(with: body) as! [String: [String]])["parts"]!
            taken = changed.parts
            SyncStub.routes["GET churches"] = { _ in (200, "[\(changed.json)]") }
            SyncStub.routes["GET churches/\(church)"] = { _ in (200, changed.json) }
            return (204, "")
        }
        return { taken }
    }

    private func sendsParts(_ parts: [String], _ engine: SyncEngine) async throws {
        var changed = probe
        changed.parts = parts
        SyncStub.routes["PUT churches/\(church)/parts"] = { [self] _ in
            serve([changed])
            return (204, "")
        }
        SyncStub.log.removeAll()
        await engine.syncNow()
        let sent = try XCTUnwrap(SyncStub.log.first { $0.key == "PUT churches/\(church)/parts" }, "the parts are still sent")
        let body = try JSONSerialization.jsonObject(with: sent.body) as? [String: [String]]
        XCTAssertEqual(body, ["parts": parts, "from": ["Vocals", "Keys"]], "with the list the change started from")
    }

    // MARK: Every order

    private enum Step: CaseIterable {
        case newRole, newRoleInOther, lightRound, fullRound, fullRoundOffline, openOther
    }

    /// The rule behind the first test, for every order of three steps, each order going on from where the last one ended: the phone's role in
    /// each group is the one the server had when it was last read. A full round reads both groups, and opening one reads that one; the
    /// server's own change, a light round and a round with no connection read neither.
    func testThePhonesRoleIsTheOneLastReadInEveryOrderOfThreeSteps() async throws {
        let (store, account, engine) = await phone(probe, wanderers)
        var held = [church: probe.role, band: wanderers.role]
        var read = held
        var open = church
        let next: [ServerRole?: ServerRole] = [.churchAdmin: .member, .member: .leader, .leader: .churchAdmin]
        let steps = Step.allCases
        for order in steps.flatMap({ a in steps.flatMap { b in steps.map { [a, b, $0] } } }) {
            for step in order {
                let other = open == church ? band : church
                switch step {
                case .newRole: held[open] = next[held[open]]
                case .newRoleInOther: held[other] = next[held[other]]
                case .lightRound: await engine.syncLight()
                case .fullRound:
                    await engine.syncNow()
                    read = held
                case .fullRoundOffline:
                    SyncStub.offline = true
                    await engine.syncNow()
                    SyncStub.offline = false
                case .openOther:
                    open = other
                    await account.open(group: try XCTUnwrap(UUID(uuidString: open)))
                    read[open] = held[open]
                }
                var groups = [probe, wanderers]
                for i in groups.indices { groups[i].role = try XCTUnwrap(held[groups[i].id]) }
                serve(groups)
                let shown = Dictionary(uniqueKeysWithValues: store.groups.map { ($0.id.uuidString, $0.church.role) })
                guard shown == read, store.account?.church?.id.uuidString == open else {
                    return XCTFail("\(step) in \(order): the phone shows \(shown), it last read \(read)")
                }
                XCTAssertEqual(account.inviteLink != nil, try XCTUnwrap(read[open]).isLeader, "\(step) in \(order): the invite link")
            }
        }
    }
}
