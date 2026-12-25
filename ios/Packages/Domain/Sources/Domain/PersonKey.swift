import Foundation

/// Who a person is on this phone (PLS-587). A member of a group on the server is their account, since names are not unique: the server
/// names everyone who signs in without a name "Member", and two people may choose the same name. Anyone else is their name, which stays
/// unique: a person without the app (a leader may not give one a name a member or another person has) and the sample band.
/// A date's parts, blocked teammates, a waiting block and a post's author hold one; the name a person reads comes from the member list.
public enum PersonKey: Hashable, Codable, ExpressibleByStringLiteral, Sendable {
    /// A member of a group on the server, by their account id.
    case account(UUID)
    /// A person without the app, the sample band or a Just me player, by name.
    case name(String)

    public init(stringLiteral name: String) { self = .name(name) }

    /// A name is saved as the plain string every version before this one saved, so a saved file reads either way; an account is saved as
    /// `{"account": id}`, which no name can be.
    private enum CodingKeys: String, CodingKey { case account }

    public init(from decoder: Decoder) throws {
        if let name = try? decoder.singleValueContainer().decode(String.self) {
            self = .name(name)
        } else {
            self = .account(try decoder.container(keyedBy: CodingKeys.self).decode(UUID.self, forKey: .account))
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .name(let name):
            var c = encoder.singleValueContainer()
            try c.encode(name)
        case .account(let id):
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .account)
        }
    }

    public var account: UUID? { if case .account(let id) = self { id } else { nil } }
}
