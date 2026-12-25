import Domain
import Foundation

extension AppSection {
    /// The first and fourth tab follow the group's kind, or Just me (PRD 7.2).
    func title(_ words: GroupWords, justMe: Bool = false) -> String {
        if justMe { return title(justMe: true) }
        return switch self {
        case .lineup: words.homeTab
        case .team: words.groupTab
        default: title
        }
    }
}

extension AppSection {
    /// The tab's name for this person right now: Practice and Groups for Just me, the group's words for one group, Lineup and Groups for two or more.
    @MainActor func title(_ store: Store) -> String {
        if store.hasSeveralGroups {
            return switch self {
            case .lineup: String(localized: "Lineup")
            case .team: String(localized: "Groups")
            default: title
            }
        }
        return title(store.words, justMe: store.isJustMe)
    }
}
