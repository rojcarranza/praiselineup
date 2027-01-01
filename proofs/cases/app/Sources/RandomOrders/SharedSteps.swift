import Domain
import Foundation
import PretendServer

@testable import PraiseLineup

/// The steps on what a group shares beside its songs and dates: the parts list, people without the app, away days, "can't make it", reports,
/// blocks and the end of a live set.
extension Order {
    /// Does one of them on a phone. Nil when the step names something else.
    func shared(_ verb: String, _ rest: [String], on phone: Phone) async -> Bool? {
        guard let noun = rest.first else { return nil }
        let isOne =
            switch noun {
            case "person", "part", "away", "leading": true
            case "post": ["reports", "keeps", "rejects"].contains(verb)
            case "date": ["misses", "makes", "leads"].contains(verb) || verb == "assigns" && rest.contains("person")
            default: ["blocks", "unblocks"].contains(verb)
            }
        guard isOne else { return nil }
        guard let g = phone.open, phone.isSignedIn else { return false }
        switch noun {
        case "person": return await person(verb, rest, on: phone, g)
        case "part": return part(verb, rest, on: phone, g)
        case "away": return away(verb, rest, on: phone, g)
        case "leading": return verb == "stops" && stopsLeading(on: phone, g)
        case "post": return report(verb, rest, on: phone, g)
        case "date" where verb == "leads": return await leads(rest, on: phone, g)
        case "date" where verb == "assigns": return assigns(rest, on: phone, g)
        case "date": return cantMake(verb == "misses", rest, on: phone, g)
        default: return block(verb == "blocks", noun, on: phone, g)
        }
    }

    /// Each phone of a person who is out of a group lets go of it, and reads all of it again once they are in it again.
    func forgetReads(of person: String, in g: Int) {
        for phone in phones where phone.person == person { Server.now.forgetReads(on: phone.name, in: g) }
    }

    /// What a page of the app's owner, another phone of the same person, or Dana's phone does. Nil when the step names something else.
    func sharedByOthers(_ person: String, _ verb: String, _ rest: [String]) -> Bool? {
        let server = Server.now
        if person == "server", verb == "knows" {
            server.knowsRuns = true
            return true
        }
        if ["marks", "unmarks"].contains(verb), rest.first == "away" {
            guard Server.people[person] != nil, let day = pick(Server.awayDays, rest) else { return false }
            return server.setAway(day, verb == "marks", of: person)
        }
        guard let g = server.groups.firstIndex(where: { $0.name.lowercased() == rest.last }) else { return nil }
        // The server lets nobody do more in a blocked group than leave it.
        guard !server.groups[g].isBlocked || person == "owner" || verb == "leaves" else { return false }
        switch (person, verb) {
        case ("owner", "blocks"), ("owner", "unblocks"):
            guard server.groups[g].isBlocked != (verb == "blocks") else { return false }
            server.setBlocked(verb == "blocks", g)
        case ("dana", "removes"):
            guard rest[0] != "dana", server.groups[g].member(rest[0]) != nil else { return false }
            server.remove(rest[0], from: g)
            facts.outOfGroup(rest[0], in: g)
            forgetReads(of: rest[0], in: g)
        case ("dana", "keeps"):
            var posts: [String] = []
            for (post, _) in server.groups[g].openReports where !posts.contains(post.id) { posts.append(post.id) }
            guard let post = pick(posts, rest) else { return false }
            server.resolveAll(on: post, in: g)
        default: return nil
        }
        return true
    }

    /// People without the app, on Members. Each save waits for its answer on the screen, so none is ever queued.
    private func person(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) async -> Bool {
        let (store, account) = (phone.store, phone.account)
        guard store.isLeader, phone.isOnline, phone.leaving == nil else { return false }
        if verb == "adds" {  // AddPersonSheet; the sheet stays open on the name after an add that failed
            let old = phone.unanswered.flatMap { $0.group == g ? $0.name : nil }
            guard let name = rest.last == "again" ? old : nextWord(by: phone, in: g), store.canAddPerson(name) else { return false }
            phone.unanswered = await account.addPerson(named: name) ? nil : (name, g)
            return true
        }
        guard let person = pick(store.peopleWithoutApp, rest) else { return false }
        switch verb {  // EditPersonSheet
        case "renames":
            let name = nextWord(by: phone, in: g)
            guard store.canAddPerson(name, excluding: person.displayName) else { return false }
            await account.rename(person, to: name)
        case "removes": await account.remove(person)
        case "links":
            guard let id = rest.last.flatMap({ Server.people[$0] }).flatMap(UUID.init(uuidString:)), !store.linkedPersonAccounts.contains(id),
                let member = store.account?.members.first(where: { $0.userID == id })
            else { return false }
            await account.link(person, to: member)
        default: return false
        }
        return true
    }

    /// AssignSheet, for somebody without the app.
    private func assigns(_ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        guard store.isLeader, let date = pick(shownDates(on: phone), rest), let person = pick(store.peopleWithoutApp, rest, after: "person"),
            store.parts.contains("Keys"), date.assignments["Keys"] != .name(person.displayName)
        else { return false }
        facts.changed(.date, date.id, ["roles"], to: ["roles": ["Keys \(person.id.uuidString)"]], by: phone.person, in: g)
        store.assign(date.assignments.merging(["Keys": .name(person.displayName)]) { $1 }, to: date.id)
        return true
    }

    /// PartsListSheet.
    private func part(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        guard store.isLeader, let row = Server.now.groups[g].rows.first(where: { $0.kind == .parts })?.id else { return false }
        switch verb {
        case "adds":
            let name = rest.count > 1 ? rest[1] : nextWord(by: phone, in: g)
            guard store.addRole(name) else { return false }
            let word = "part:\(name.lowercased())"
            facts.changed(.parts, row, [word], to: [word: true], by: phone.person, in: g)
        case "removes":
            guard store.parts.count > 1, let name = pick(store.parts, rest) else { return false }
            let word = "part:\(name.lowercased())"
            facts.changed(.parts, row, [word], to: [word: false], by: phone.person, in: g)
            store.setParts(store.parts.filter { $0 != name })
        default: return false
        }
        return true
    }

    /// AwayDatesSheet.
    private func away(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        guard ["marks", "unmarks"].contains(verb), let day = pick(Server.awayDays, rest) else { return false }
        let range = AwayRange(startsOn: day, endsOn: day)
        guard phone.store.myAway.contains(range) != (verb == "marks") else { return false }
        facts.changed(.mine, phone.person, ["away:\(day)"], to: ["away:\(day)": AnyHashable(verb == "marks")], isLeaders: false, by: phone.person, in: g)
        if verb == "marks" { phone.store.addAway(range) } else { phone.store.removeAway(range) }
        return true
    }

    /// The button on a date's card in the Schedule: a member who has a part on a published date.
    private func cantMake(_ isAway: Bool, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        guard let date = pick(shownDates(on: phone), rest), !store.isLeader, !store.myRoles(in: date).isEmpty, date.lineup.teamSees,
            store.cantMake(date) != isAway
        else { return false }
        let word = "cantMake:\(phone.person)"
        facts.changed(.date, date.id, [word], to: [word: AnyHashable(isAway)], isLeaders: false, by: phone.person, in: g)
        store.setCantMake(isAway, for: date)
        return true
    }

    /// Stage mode on a published date, led by a leader (RootView.leaderFollow, LeaderFollow).
    private func leads(_ rest: [String], on phone: Phone, _ g: Int) async -> Bool {
        let store = phone.store
        guard let date = pick(shownDates(on: phone), rest), store.isLeader, phone.isOnline, SavedState.isServerID(date.id), store.teamSees(date: date.id),
            let song = store.lineup(for: date.id).entries.first?.songID
        else { return false }
        let run = store.takeBackLiveEnd(on: date.id) ?? .new()
        facts.goesOnLeading(run.name ?? "")
        phone.leads = (date.id, run)
        let link = ServerLiveLink(api: phone.account.api, path: "churches/\(Server.now.groups[g].id)/sundays/\(date.id)/live")
        try? await link.send(LivePosition(songID: song, index: 0, page: 0), lead: .tap(age: 0), run: run)
        return true
    }

    private func stopsLeading(on phone: Phone, _ g: Int) -> Bool {
        guard let (date, run) = phone.leads else { return false }
        phone.leads = nil
        phone.store.enqueue(.liveEnd(date, run: run.name))
        facts.endsLeading(run.name ?? "", by: phone.person, in: g)
        return true
    }

    /// The menu of a post, and the leader's review list on Members.
    private func report(_ verb: String, _ rest: [String], on phone: Phone, _ g: Int) -> Bool {
        let (store, person) = (phone.store, phone.person)
        if verb == "reports" {
            guard let post = pick(store.feed(), rest), !store.isMine(post) else { return false }
            facts.changed(.post, post.id, ["reported:\(person)", "open:\(person)"], to: ["reported:\(person)": true], isLeaders: false, by: person, in: g)
            store.report(post.id)
            return true
        }
        guard store.isLeader, let post = pick(store.reportedPosts, rest) else { return false }
        if store.outbox.waiting.contains(.report(post.id)) { facts.takesBack("reported:\(person)", of: post.id, by: person) }
        if verb == "rejects" {
            facts.removed(.post, post.id, by: person, in: g)
            store.remove(post.id)
            return true
        }
        let listed = phone.rows(of: g)?.sync?.reports.map(\.id.uuidString) ?? []
        let reports = Server.now.groups[g].rows.first { $0.id == post.id }?.reports.filter { listed.contains($0.id) } ?? []
        if !reports.isEmpty {
            let words = reports.map { "open:\($0.by)" }
            facts.changed(
                .post, post.id, Set(words), to: Dictionary(uniqueKeysWithValues: words.map { ($0, AnyHashable(false)) }), by: person, in: g)
        }
        store.dismissReport(post.id)
        return true
    }

    /// The menu of a post by them, and Unblock on Members.
    private func block(_ isBlocked: Bool, _ name: String, on phone: Phone, _ g: Int) -> Bool {
        let store = phone.store
        guard name != phone.person, let who = Server.people[name].flatMap(UUID.init(uuidString:)).map(PersonKey.account),
            isBlocked ? store.feed().contains(where: { $0.by == who }) : store.isBlocked(who) && store.people.contains(where: { $0.key == who })
        else { return false }
        facts.changed(.mine, phone.person, ["block:\(name)"], to: ["block:\(name)": AnyHashable(isBlocked)], isLeaders: false, by: phone.person, in: g)
        store.setBlocked(isBlocked, who)
        return true
    }

    private func shownDates(on phone: Phone) -> [GroupDate] {
        (phone.store.state.services ?? []).filter { phone.store.refusal(ofDate: $0.id) == nil }
    }
}
