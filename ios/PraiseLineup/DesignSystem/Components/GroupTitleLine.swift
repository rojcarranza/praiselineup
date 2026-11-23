import SwiftUI

/// The mark and name under a group page's title, for a person in two or more groups.
struct PLGroupTitleLine: View {
    @Environment(ChurchStore.self) private var store

    var body: some View {
        if store.showsGroupMark, let church = store.account?.church {
            HStack(spacing: PLSpace.s3) {
                PLGroupMark(look: store.look(of: church.id), size: 22)
                Text(church.name).plText(.subhead, color: PLColor.textSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(church.name)
        }
    }
}
