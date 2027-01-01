import Foundation
import PretendServer

@testable import PraiseLineup

/// How an order went: the steps that a screen offered, and the fact one of them broke.
struct Outcome {
    var steps: [String] = []
    var broken: Broken?
    var queued: Set<String> = []
    /// The task that mends a known fault the order met.
    var known: String?
    /// The first step no screen offered.
    var refused: String?
}

/// Plays orders, each on new phones and a new server.
@MainActor
struct Player {
    let folder: URL

    /// Plays steps as they are written, or those `next` gives until it gives none.
    func play(_ steps: [String] = [], then next: (Order) async -> String? = { _ in nil }) async -> Outcome {
        let home = folder.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let order = await Order(in: home)
        var outcome = Outcome()
        outcome.broken = order.facts.broken(on: order.phones)
        for step in steps where outcome.broken == nil {
            guard await order.make(step) else {
                outcome.refused = outcome.refused ?? step
                continue
            }
            outcome.steps.append(step)
            outcome.broken = order.facts.broken(on: order.phones)
        }
        while outcome.broken == nil, let step = await next(order) {
            outcome.steps.append(step)
            outcome.broken = order.facts.broken(on: order.phones)
        }
        if outcome.broken == nil { outcome.broken = await settle(order) }
        (outcome.queued, outcome.known) = (order.queued, order.facts.known)
        Server.now.isOver = true
        for phone in order.phones { await phone.close() }
        return outcome
    }

    /// Lets every phone hear, send and read all it can, and looks at both groups on each.
    private func settle(_ order: Order) async -> Broken? {
        let phones = order.phones
        for g in Server.now.groups.indices { Server.now.setBlocked(false, g) }
        for phone in phones {
            await phone.hear()
            await phone.hearOfLeaving()
            if let broken = order.facts.broken(on: phones) { return broken }
            phone.leads = nil
            Server.now.offline.remove(phone.name)
            Server.now.losesAnswerOf.remove(phone.name)
        }
        for _ in 0..<2 {
            for phone in phones {
                // A sign-in that ended before its phone heard so ends at its first request here.
                if !phone.isSignedIn { _ = await order.make("\(phone.name) signs in \(phone.person)") }
                // As the app comes back to the screen (RootView) it sends a switch turned with no connection. With no group open it also hears only
                // then of one its person joined on another phone, as no round runs without a group.
                if phone.store.starterSongsUnsent || phone.open == nil { await phone.reopen() } else { await phone.sync(full: true) }
                if let broken = order.facts.broken(on: phones) { return broken }
            }
        }
        for phone in phones { if let broken = order.facts.brokenGroups(on: phone) { return broken } }
        for phone in phones where phone.store.groups.count > 1 {
            for _ in 0..<2 {
                await phone.switchGroup()
                if let broken = order.facts.broken(on: phones) { return broken }
            }
        }
        return order.facts.brokenAtTheEnd(on: phones)
    }

    /// The shortest order that still breaks the same fact: it leaves out ever smaller runs of steps while the fact goes on breaking.
    func shortest(_ outcome: Outcome) async -> Outcome {
        guard let fact = outcome.broken?.fact else { return outcome }
        var best = outcome
        var size = max(best.steps.count / 2, 1)
        while true {
            var from = 0
            var isShorter = false
            while from < best.steps.count {
                var steps = best.steps
                steps.removeSubrange(from..<min(from + size, steps.count))
                let tried = await play(steps)
                if tried.broken?.fact == fact, tried.steps.count < best.steps.count {
                    (best, isShorter) = (tried, true)
                } else {
                    from += size
                }
            }
            if size == 1, !isShorter { return best }
            size = max(size / 2, 1)
        }
    }
}
