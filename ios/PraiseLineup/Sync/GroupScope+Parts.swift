import Domain
import Foundation

extension GroupScope {
    /// Sends the group's parts list, joined first with the one the server holds now, so a part another leader added or took off since this
    /// phone last read the list stays so. It says what it is counted from, so one saved between that read and this send stays too.
    func sendParts(by api: APIClient, refusal: (APIError) async throws -> APIError) async throws {
        if on({ $0.state.sync?.unsent.parts }) ?? nil != nil {
            let group: GroupDTO = try await api.value(.get, path)
            try joinParts(with: group.parts)
            if on({ $0.parts }) == group.parts { return }
        }
        guard let (parts, from) = on({ ($0.parts, $0.state.sync?.unsent.parts) }) else { return }
        try await save(.put, "\(path)/parts", body: PartsBody(parts: parts, from: from), by: api, refusal: refusal)
        // A change made while the list was on its way was made on that list.
        on { store in store.mutate { $0.sync?.unsent.handle(.partsCounted(from: parts)) } }
    }

    /// Joins the parts list that waits with the one the server holds now, also in the save whose answer was lost.
    private func joinParts(with theirs: [String]) throws {
        let joined = on { store in store.state.sync?.unsent.parts.map { store.parts.joinedNames(with: theirs, from: $0) } }
        guard let joined = joined ?? nil else { return }
        let body = try APIClient.encode(PartsBody(parts: joined, from: theirs))
        on { store in
            store.mutate {
                $0.sync?.unanswered(.joined(body))
                $0.account?.church?.parts = joined
                $0.sync?.unsent.handle(.partsCounted(from: theirs))
            }
        }
    }
}
