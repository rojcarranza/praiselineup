import Foundation

/// The server's three roles. A church admin is also a leader in everything the app shows.
/// A role this version does not know decodes to `unknown` and ranks as a member, as the server reads one.
enum ServerRole: String, Codable, Hashable {
    case churchAdmin = "church_admin"
    case leader, member, unknown

    init(from decoder: Decoder) throws {
        self = ServerRole(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }

    var isLeader: Bool { self == .churchAdmin || self == .leader }
    /// "Leader" or "Member", as Settings and the iPad sidebar show it under the name.
    var label: String { isLeader ? "Leader" : "Member" }
    /// The line under a name on Members.
    var detail: String { self == .churchAdmin ? "Leader · Church admin" : label }
    /// The line under a name in a band: the role and, when they said it, the part they play.
    func detail(in kind: GroupKind, part: String?) -> String {
        guard kind == .band else { return detail }
        return [label, part].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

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

struct AppleSignInBody: Encodable {
    var identityToken: String
    var displayName: String?
    var nonce: String?
    var authorizationCode: String?
    /// false: the server makes no account for a sign-in it does not know ("I already have an account"); left out, it makes one.
    var createAccount: Bool?
}
struct TestSignInBody: Encodable {
    var appleUserID: String
    var displayName: String?
    var createAccount: Bool?
}
/// `POST /auth/google`: Google's ID token and the nonce string whose SHA-256 hex went into Google's request. The server takes the name from the token.
struct GoogleSignInBody: Encodable {
    var identityToken: String
    var nonce: String
    var createAccount: Bool?
}
struct SessionDTO: Decodable {
    var token: String
    var user: UserDTO
}
/// `showStarterSongs` is the Starter songs switch kept with the sign-in; nil from a server that does not send it yet.
/// `signIns` lists the sign-ins that open this account ("apple", "google", or both once linked, PLS-265); nil from a server that does not send it yet.
struct UserDTO: Codable, Hashable {
    var id: UUID
    var displayName: String
    var ageConfirmed16: Bool
    var showStarterSongs: Bool?
    var signIns: [String]?
    /// The version of this person's profile photo (PLS-569); nil when there is none, or from a server that does not send it yet.
    var photoVersion: Int?
}
/// `POST /me/links/test` (test servers only): links a stand-in sign-in of this kind, as the tests' `-plTestSignIn` does for signing in.
struct TestLinkBody: Encodable {
    var provider: String
    var id: String
}
struct UpdateMeBody: Encodable {
    var displayName: String?
    var ageConfirmed16: Bool?
    var showStarterSongs: Bool?
}
struct CreateChurchBody: Encodable {
    var name: String
    var country: String?
    var ccliLicenceNumber: String?
    var firstTeamName: String?
    var kind: GroupKind?
    var part: String?
    var clientID: UUID?
}
struct ChurchDTO: Codable, Hashable {
    var id: UUID
    var name: String
    var country: String
    var ccliLicenceNumber: String?
    var role: ServerRole
    var kind: GroupKind
    /// The parts a date can be filled with. A group saved before parts, or an older server, has the kind's own list.
    var parts: [String]
    /// This person's own icon and colour for the group (PLS-89), by key (`GroupIcon`, `GroupColor`). nil from a server that does not send them yet.
    var icon: String?
    var color: String?
    /// The owner blocked this group: the server still lists it, but every route under it but leave and transfer is refused. false from a server that
    /// does not send it. Moves only through `handle(_:)`, so the compiler refuses a write from anywhere else.
    private(set) var blocked: Bool

    init(
        id: UUID, name: String, country: String, ccliLicenceNumber: String?, role: ServerRole, kind: GroupKind = .church, parts: [String]? = nil,
        icon: String? = nil, color: String? = nil, blocked: Bool = false
    ) {
        self.id = id
        self.name = name
        self.country = country
        self.ccliLicenceNumber = ccliLicenceNumber
        self.role = role
        self.kind = kind
        self.parts = parts ?? kind.defaultParts
        self.icon = icon
        self.color = color
        self.blocked = blocked
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id), name: try c.decode(String.self, forKey: .name), country: try c.decode(String.self, forKey: .country),
            ccliLicenceNumber: try c.decodeIfPresent(String.self, forKey: .ccliLicenceNumber), role: try c.decode(ServerRole.self, forKey: .role),
            kind: try c.decodeIfPresent(GroupKind.self, forKey: .kind) ?? .church, parts: try c.decodeIfPresent([String].self, forKey: .parts),
            icon: try c.decodeIfPresent(String.self, forKey: .icon), color: try c.decodeIfPresent(String.self, forKey: .color),
            blocked: try c.decodeIfPresent(Bool.self, forKey: .blocked) ?? false)
    }

    /// The one place the blocked mark moves (`GroupBlock.after`).
    mutating func handle(_ event: GroupBlock.Event) { blocked = GroupBlock.after(blocked, event) }
}

/// Whether the owner blocked a group, as this phone knows it. A blocked group keeps its rows and its unsent changes here, shows a notice,
/// sends nothing, and may be left (PLS-492, the answer `kept-may-leave`). The server's list is the only thing that lifts the block;
/// a refusal that names the block (`APIError.isGroupBlocked`) sets it before the next list is read.
enum GroupBlock {
    enum Event: Equatable {
        /// The server's list says whether the group is blocked now.
        case listed(blocked: Bool)
        /// A route under the group answered that it is blocked.
        case refused
    }

    static func after(_ blocked: Bool, _ event: Event) -> Bool {
        switch event {
        case .listed(let now): now
        case .refused: true
        }
    }
}
struct PartsBody: Encodable { var parts: [String] }
struct TeamDTO: Codable, Hashable {
    var id: UUID
    var name: String
    var archived: Bool
    var memberIDs: [UUID]
}
struct MemberDTO: Codable, Hashable {
    var userID: UUID
    var displayName: String
    var role: ServerRole
    var teamIDs: [UUID]
    var part: String?
    /// The version of this member's profile photo; nil when they have none, when this person blocked them, or from a server that does not send it yet.
    var photoVersion: Int?
}
struct TransferBody: Encodable { var toUserID: UUID }
/// A group's new name: the server trims it and cuts it to 80 characters, as when the group was made.
struct ChurchNameBody: Encodable { var name: String }
struct CreateInviteBody: Encodable { var teamID: UUID }
struct InviteDTO: Codable, Hashable {
    var code: String
    var teamID: UUID
    var role: ServerRole
    var expiresAt: Date
    var usedCount: Int
}

/// Which invite a leader shares: the live member invite of their team that expires last, and a new one when that has under a day left
/// (or when there is none), so a link sent today does not stop working before the person opens it.
enum InvitePick: Equatable {
    case use(InviteDTO)
    /// Ask the server for a new one; `keeping` is the nearly expired one to share if that fails.
    case make(keeping: InviteDTO?)

    static let renewBelow: TimeInterval = 86_400

    static func of(_ invites: [InviteDTO], team: UUID, now: Date) -> InvitePick {
        let live = invites.filter { $0.teamID == team && $0.role == .member && $0.expiresAt > now }
        guard let last = live.max(by: { $0.expiresAt < $1.expiresAt }) else { return .make(keeping: nil) }
        return last.expiresAt.timeIntervalSince(now) < renewBelow ? .make(keeping: last) : .use(last)
    }
}
struct InvitePreviewDTO: Codable, Hashable {
    var churchName: String
    var teamName: String
    var role: ServerRole
    var kind: GroupKind

    init(churchName: String, teamName: String, role: ServerRole, kind: GroupKind = .church) {
        self.churchName = churchName
        self.teamName = teamName
        self.role = role
        self.kind = kind
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            churchName: try c.decode(String.self, forKey: .churchName), teamName: try c.decode(String.self, forKey: .teamName),
            role: try c.decode(ServerRole.self, forKey: .role), kind: try c.decodeIfPresent(GroupKind.self, forKey: .kind) ?? .church)
    }
}

/// What the app keeps of the signed-in person between launches, so it opens signed in and shows the church offline.
struct AccountSnapshot: Codable, Hashable {
    var user: UserDTO
    var church: ChurchDTO?
    var teamID: UUID?
    var teamName: String?
    var members: [MemberDTO] = []
    /// A live invite code for this person's team, for leaders.
    var inviteCode: String?
    /// Which sign-in this device used (PLS-172), for Settings. nil on a device signed in before Google sign-in, when only Apple's existed.
    var signedInWith: SignInProvider?

    /// Whether this provider's sign-in opens the account: the server's list, else the one this device signed in with.
    func isLinked(_ provider: SignInProvider) -> Bool {
        if let list = user.signIns { return list.contains(provider.rawValue) }
        return (signedInWith ?? .apple) == provider
    }
}

/// An Apple sign-in and a Google sign-in are separate accounts unless linked in Settings (PLS-265), where both can open the same account.
enum SignInProvider: String, Codable, Hashable {
    case apple, google

    var name: String { self == .apple ? "Apple" : "Google" }
}
