import Foundation

/// `PUT churches/{id}/look` and `PUT me/library-looks/{library}`: this person's own icon and colour for a group or a library.
public struct GroupLookBody: Encodable, Sendable {
    public var icon: String
    public var color: String

    public init(icon: String, color: String) {
        self.icon = icon
        self.color = color
    }
}
