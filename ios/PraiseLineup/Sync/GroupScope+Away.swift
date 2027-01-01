import Domain
import Foundation

extension GroupScope {
    /// For a leader: reads the away dates of the group's members, for the rota (PLS-327). A server without them leaves them as they were.
    func pullAway(by api: APIClient) async {
        guard on({ $0.account?.church?.role.isLeader }) == true else {
            on { $0.clearGroupAway() }
            return
        }
        guard let list: [MemberAwayDTO] = try? await api.value(.get, "\(path)/away") else { return }
        on { $0.applyGroupAway(list) }
    }
}
