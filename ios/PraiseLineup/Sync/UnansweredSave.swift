import Foundation

/// The last save a group's queue sent whose answer has not come. The server may have taken it, so it goes again as the same save, under
/// the key it had: a server that knows the key changes nothing a second time (PRD 6.6 rule 21). It goes in the words it had too, but for the parts
/// list, which is joined with the server's first (`joined`). Built anew from what the phone holds, it would count as a newer save and undo what
/// another leader saved since. A save the leader makes again is a new one.
///
/// One value holds it and `after(_:from:)` makes every move (docs/state-machines/build-plan.md, rules 1 and 2). A queue sends one change at a time
/// and stops where an answer is lost, with that change first again, so it never has a second one.
struct UnansweredSave: Codable, Equatable {
    enum Event {
        /// A save is about to go: the unanswered one again when it is that request, or else a new one in its place.
        case sending(UnansweredSave)
        /// The server took it or refused it. A 404 to somebody out of the group is no answer (`GroupScope.heard`).
        case answered
        /// The queue made this move and is now as given.
        case queueMoved(Outbox.Event, to: Outbox)
        /// What it says was joined with what the server holds now. It is still the change it was, so it keeps its key.
        case joined(Data)
        /// These words of a date were edited here.
        case dateEdited(Set<DateWord>, of: String)
    }

    /// The change of the queue that sent it.
    private(set) var op: OutboxOp
    let method: APIClient.Method
    let path: String
    private(set) var body: Data?
    /// On a date's own change: the words it carries that were not edited here since. The queue names the date alone, so only these say what is new.
    private(set) var dateWords: Set<DateWord>?
    let key: String

    init(op: OutboxOp, method: APIClient.Method, path: String, body: Data?, dateWords: Set<DateWord>? = nil) {
        self.op = op
        self.method = method
        self.path = path
        self.body = body
        self.dateWords = dateWords
        key = UUID().uuidString
    }

    /// The value after `event`, or nil when no save waits for its answer.
    static func after(_ event: Event, from current: UnansweredSave?) -> UnansweredSave? {
        if case .sending(let save) = event {
            guard let current, current.method == save.method, current.path == save.path else { return save }
            return current
        }
        guard var current else { return nil }
        switch event {
        case .sending, .answered, .queueMoved(.finish, _), .queueMoved(.refuse, _): return nil
        case .queueMoved(.enqueue(let op), _) where op == current.op && current.dateWords == nil: return nil
        case .queueMoved(let move, let queue):
            if case .rename(let transform) = move { current.op = transform(current.op) }
            return queue.contains(current.op) ? current : nil
        case .joined(let body):
            current.body = body
            return current
        case .dateEdited(let words, let id):
            guard current.isOwnChange(of: id), let left = current.dateWords?.subtracting(words) else { return current }
            current.dateWords = left
            return left.isEmpty ? nil : current
        }
    }

    private func isOwnChange(of date: String) -> Bool { dateWords != nil && path.hasSuffix("/sundays/\(date)") }

    /// The words this save carries of the date, to be sent again before any edited since.
    func dateChange(of date: String) -> DateChange? {
        guard isOwnChange(of: date), let dateWords, let sent = body.flatMap({ APIClient.decode(DateBody.self, from: $0) }) else { return nil }
        return DateChange(words: dateWords, date: sent)
    }

    func isSetlist(of date: String) -> Bool { path.hasSuffix("/sundays/\(date)/songs") }

    /// What a setlist said of its songs.
    var setlistSongs: [LineupSongBody] { body.flatMap { APIClient.decode(LineupBody.self, from: $0) }?.songs ?? [] }
    /// The key that a save of one key named.
    var savedKey: String? { body.flatMap { APIClient.decode(KeyBody.self, from: $0) }?.key }
}

extension GroupScope {
    /// Sends a save that another leader can make too, under a key that stays with it until it is answered. `again` is the save when it went
    /// before: the answer may then hold what another leader saved since. `refusal` is `SyncEngine.refusal`, which throws when the person is out
    /// of the group.
    func save<R: Decodable>(
        _ method: APIClient.Method, _ path: String, body: (any Encodable)? = nil, dateWords: Set<DateWord>? = nil, by api: APIClient,
        refusal: (APIError) async throws -> APIError
    ) async throws -> (answer: R, again: UnansweredSave?) {
        let (save, isAgain) = try start(method, path, body, dateWords)
        let answer: R = try await heard(isAgain, refusal) { try await api.value(save.method, save.path, sending: save.body, saveKey: save.key) }
        return (answer, isAgain ? save : nil)
    }

    /// The same, for a save whose answer has nothing to read.
    func save(
        _ method: APIClient.Method, _ path: String, body: any Encodable, by api: APIClient, refusal: (APIError) async throws -> APIError
    ) async throws {
        let (save, isAgain) = try start(method, path, body, nil)
        try await heard(isAgain, refusal) { try await api.run(save.method, save.path, sending: save.body, saveKey: save.key) }
    }

    private func start(
        _ method: APIClient.Method, _ path: String, _ body: (any Encodable)?, _ dateWords: Set<DateWord>?
    ) throws -> (save: UnansweredSave, isAgain: Bool) {
        let data = try body.map { try APIClient.encode($0) }
        let started = on { store -> (UnansweredSave, Bool)? in
            guard let op = store.outbox.sending else { return nil }
            let new = UnansweredSave(op: op, method: method, path: path, body: data, dateWords: dateWords)
            // Kept before it goes, so closing the app before the answer loses nothing.
            store.mutate { $0.sync?.unanswered(.sending(new)) }
            return store.state.sync?.unanswered.map { ($0, $0.key != new.key) }
        }
        guard let started = started ?? nil else { throw SignInChanged() }
        return started
    }

    /// An answer this version cannot read is none: the save goes again, and the server knows it. So is a 404 that only says the person is out of
    /// the group: the server may have taken the save before, so it keeps its key until they are back. Of one that never went before, a 404 says
    /// the server did not take it.
    private func heard<T>(_ isAgain: Bool, _ refusal: (APIError) async throws -> APIError, _ send: () async throws -> T) async throws -> T {
        func answered() { on { store in store.mutate { $0.sync?.unanswered(.answered) } } }
        do {
            let answer = try await send()
            answered()
            return answer
        } catch let error as APIError where error.refusesChange {
            let known = isAgain ? try await refusal(error) : error
            answered()
            throw known
        }
    }
}
