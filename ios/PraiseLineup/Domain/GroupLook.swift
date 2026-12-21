import SwiftUI

/// `PUT churches/{id}/look`: this person's own icon and colour for a group.
struct GroupLookBody: Encodable {
    var icon: String
    var color: String
}
