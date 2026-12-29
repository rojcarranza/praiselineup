import Foundation

/// The changes this device has made and the server has not heard yet, with the one that is on its way held apart from the rest.
///
/// One value holds the state and `after(_:)` makes every move (docs/state-machines/build-plan.md, rules 1 and 2): the properties are
/// `private(set)`, so nothing else can write them. Finishing or refusing acts on the change on its way, never on whichever row is first.
///
/// States: `idle`, `waiting`, `sending`, `sendingWithFollowUp` (the change on its way was queued again, so it goes once more after).
/// The change on its way is not saved on its own: the saved value is one list with it first, so a store saved by an earlier version
/// still reads, and a change that was on its way when the app closed is sent again.
struct Outbox: Equatable {
    /// The change being sent now, if one is. It stays out of `waiting`, so an edit made during the send queues a second copy.
    private(set) var sending: OutboxOp?
    /// The changes not sent yet, in the order they go.
    private(set) var waiting: [OutboxOp]

    init(waiting: [OutboxOp] = []) { self.waiting = waiting }

    enum Phase: Equatable { case idle, waiting, sending, sendingWithFollowUp }

    enum Event {
        /// A change was made: queued unless the same change already waits (one on its way does not count, its request is built).
        case enqueue(OutboxOp)
        /// The next waiting change starts to be sent.
        case begin
        /// The server has the change on its way.
        case finish
        /// The server refused the change on its way for good.
        case refuse
        /// The send stopped (offline, a server fault, update required): the change on its way goes back to the front.
        case offline
        /// Waiting changes the test picks are dropped. The change on its way is never dropped.
        case discard((OutboxOp) -> Bool)
        /// Every change, the one on its way included, takes the name the transform gives (an id the server replaced).
        case rename((OutboxOp) -> OutboxOp)
    }

    var phase: Phase {
        switch (sending, waiting.isEmpty) {
        case (nil, true): .idle
        case (nil, false): .waiting
        case (let op?, _): waiting.contains(op) ? .sendingWithFollowUp : .sending
        }
    }

    func after(_ event: Event) -> Outbox {
        var next = self
        switch event {
        case .enqueue(let op):
            if !waiting.contains(op) { next.waiting.append(op) }
        case .begin:
            if sending == nil, !waiting.isEmpty { next.sending = next.waiting.removeFirst() }
        case .finish, .refuse:
            next.sending = nil
        case .offline:
            if let op = sending {
                next.sending = nil
                // A publish asked for again waits behind the edit it shows the team, so that one stands for both.
                if case .publish = op, waiting.contains(op) { break }
                next.waiting.removeAll { $0 == op }
                next.waiting.insert(op, at: 0)
            }
        case .discard(let drop):
            next.waiting.removeAll(where: drop)
        case .rename(let transform):
            next.sending = sending.map(transform)
            next.waiting = waiting.map(transform)
        }
        return next
    }
}

extension Outbox {
    /// Whether a change of this date waits or is on its way.
    func holdsDate(_ id: String) -> Bool {
        contains { op in
            switch op {
            case .sunday(id), .lineup(id), .roles(id), .publish(id), .tempo(id, _), .key(id, _), .ready(id, _), .removeService(id), .cantMake(id): true
            default: false
            }
        }
    }
}

/// Every change, the one on its way first: what counts, lists and checks read.
extension Outbox: RandomAccessCollection, ExpressibleByArrayLiteral {
    init(arrayLiteral elements: OutboxOp...) { self.init(waiting: elements) }
    var startIndex: Int { 0 }
    var endIndex: Int { waiting.count + (sending == nil ? 0 : 1) }
    subscript(position: Int) -> OutboxOp { sending == nil ? waiting[position] : (position == 0 ? sending! : waiting[position - 1]) }
}

extension Outbox: Codable {
    init(from decoder: Decoder) throws { self.init(waiting: try decoder.singleValueContainer().decode([OutboxOp].self)) }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Array(self))
    }
}
