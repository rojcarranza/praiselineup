import Foundation

/// Which read of the server the phone's copy of each thing came from. Two reads of one thing can be on their way at once and answers come back
/// in any order, so a read takes a number as it leaves, and its answer is kept only when no read that left later was kept before it.
/// A read that failed is never kept, so an older answer still counts then.
struct ReadOrder {
    /// What an answer brings. One answer can bring several: the list of groups brings the record of each group on it.
    enum Topic: Hashable {
        case me, groups, status
        /// A group's own line in the list: its name, look, licence number and this person's role in it.
        case record(UUID)
        /// That the person is in a group this phone did not hold: they joined it, or the list of groups brought it.
        case joined(UUID)
        case members(UUID)
        case team(UUID)
        case invite(UUID)
        case songs(UUID)
        case events(UUID)
        case dates(UUID)
        /// The people without the app.
        case people(UUID)

        /// A group's whole date list names the people without the app who have a part, so a new name for one of them overtakes it too.
        static func dateList(_ id: UUID) -> [Topic] { [.dates(id), .people(id)] }
    }

    private var last = 0
    private var kept: [Topic: Int] = [:]

    /// The number of a read that leaves now.
    mutating func ask() -> Int {
        last += 1
        return last
    }

    /// Whether an answer to the read numbered `asked` is the newest of its topic so far. Asked right before the answer is written, never as it
    /// arrives: an answer that waits for more requests can be overtaken meanwhile.
    @discardableResult
    mutating func keep(_ topic: Topic, asked: Int) -> Bool {
        keep([topic], asked: asked)
    }

    /// The same for an answer that is written whole or not at all: refused for one topic, it counts for none.
    mutating func keep(_ topics: [Topic], asked: Int) -> Bool {
        guard topics.allSatisfy({ asked >= kept[$0, default: 0] }) else { return false }
        for topic in topics { kept[topic] = asked }
        return true
    }

    /// The person changed something here and the server has it: an answer to a read that left before now can be from before the change.
    mutating func changed(_ topics: Topic...) {
        let now = ask()
        for topic in topics { keep(topic, asked: now) }
    }

    /// The read the phone's copy came from; two equal answers mean nothing newer was kept in between.
    func source(of topic: Topic) -> Int? { kept[topic] }
}
