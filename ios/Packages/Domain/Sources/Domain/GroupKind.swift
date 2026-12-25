import Foundation

/// What a group is (PRD K, 7.7). Every group saved or served before bands is a church.
/// A kind this version does not know decodes to `church`.
public enum GroupKind: String, Codable, Hashable, Sendable {
    case church, band

    public init(from decoder: Decoder) throws {
        self = GroupKind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .church
    }

    /// A church starts with the six parts of a Sunday band, a band with five (PRD M). A leader can change the list.
    public var defaultParts: [String] {
        self == .band ? ["Vocals", "Guitar", "Bass", "Drums", "Keys"] : DateRole.allCases.map(\.rawValue)
    }
}
