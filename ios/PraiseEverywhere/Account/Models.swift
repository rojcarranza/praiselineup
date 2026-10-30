import Foundation

/// The server's three roles. A church admin is also a leader in everything the app shows.
enum ServerRole: String, Codable, Hashable {
    case churchAdmin = "church_admin", leader, member

    var isLeader: Bool { self != .member }
    /// "Leader" or "Member", as Settings and the iPad sidebar show it under the name.
    var label: String { isLeader ? "Leader" : "Member" }
    /// The line under a name on Members.
    var detail: String { self == .churchAdmin ? "Leader · Church admin" : label }
}

struct AppleSignInBody: Encodable { var identityToken: String; var displayName: String? }
struct TestSignInBody: Encodable { var appleUserID: String; var displayName: String? }
struct SessionDTO: Decodable { var token: String; var user: UserDTO }
struct UserDTO: Codable, Hashable { var id: UUID; var displayName: String; var ageConfirmed16: Bool }
struct UpdateMeBody: Encodable { var displayName: String?; var ageConfirmed16: Bool? }
struct CreateChurchBody: Encodable { var name: String; var country: String; var ccliLicenceNumber: String?; var firstTeamName: String }
struct ChurchDTO: Codable, Hashable { var id: UUID; var name: String; var country: String; var ccliLicenceNumber: String?; var role: ServerRole }
struct TeamDTO: Codable, Hashable { var id: UUID; var name: String; var archived: Bool; var memberIDs: [UUID] }
struct MemberDTO: Codable, Hashable { var userID: UUID; var displayName: String; var role: ServerRole; var teamIDs: [UUID] }
struct TransferBody: Encodable { var toUserID: UUID }
struct CreateInviteBody: Encodable { var teamID: UUID }
struct InviteDTO: Codable, Hashable { var code: String; var teamID: UUID; var role: ServerRole; var expiresAt: Date; var usedCount: Int }
struct InvitePreviewDTO: Codable, Hashable { var churchName: String; var teamName: String; var role: ServerRole }

/// What the app keeps of the signed-in person between launches, so it opens signed in and shows the church offline.
struct AccountSnapshot: Codable, Hashable {
    var user: UserDTO
    var church: ChurchDTO?
    var teamID: UUID?
    var teamName: String?
    var members: [MemberDTO] = []
    /// A live invite code for this person's team, for leaders.
    var inviteCode: String?
}
