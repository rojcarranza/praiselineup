import Foundation

/// What a group is (PRD K, 7.7). Every group saved or served before bands is a church.
/// A kind this version does not know decodes to `church`.
enum GroupKind: String, Codable, Hashable {
    case church, band

    init(from decoder: Decoder) throws {
        self = GroupKind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .church
    }

    /// A church starts with the six parts of a Sunday band, a band with five (PRD M). A leader can change the list.
    var defaultParts: [String] {
        self == .band ? ["Vocals", "Guitar", "Bass", "Drums", "Keys"] : ServiceRole.allCases.map(\.rawValue)
    }
}
