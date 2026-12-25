import Foundation

/// `PUT churches/{id}/look`: this person's own icon and colour for a group.
public struct GroupLookBody: Encodable, Sendable {
    public var icon: String
    public var color: String

    public init(icon: String, color: String) {
        self.icon = icon
        self.color = color
    }
}
