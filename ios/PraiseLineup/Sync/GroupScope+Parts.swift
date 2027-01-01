import Domain
import Foundation

extension GroupScope {
    /// Sends the group's parts list whole, joined first with the one the server holds now, so a part another leader added or took off since this
    /// phone last read the list stays so.
    func sendParts(by api: APIClient, refusal: (APIError) async throws -> APIError) async throws {
        if on({ $0.state.sync?.partsHeard }) ?? nil != nil {
            let group: GroupDTO = try await api.value(.get, path)
            try joinParts(with: group.parts)
            if on({ $0.parts }) == group.parts { return }
        }
        guard let parts = on({ $0.parts }) else { return }
        try await save(.put, "\(path)/parts", body: PartsBody(parts: parts), by: api, refusal: refusal)
        // A change made while the list was on its way was made on that list.
        on { store in store.mutate { $0.sync?.partsHeard = parts } }
    }

    /// Joins the parts list that waits with the one the server holds now, also in the save whose answer was lost.
    private func joinParts(with theirs: [String]) throws {
        let joined = on { store in store.state.sync?.partsHeard.map { store.parts.joinedNames(with: theirs, from: $0) } }
        guard let joined = joined ?? nil else { return }
        let body = try APIClient.encode(PartsBody(parts: joined))
        on { store in
            store.mutate {
                $0.sync?.unanswered(.joined(body))
                $0.account?.church?.parts = joined
                $0.sync?.partsHeard = theirs
            }
        }
    }
}
