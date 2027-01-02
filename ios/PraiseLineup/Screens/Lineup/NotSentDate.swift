import SwiftUI

/// Says that the server turned a new date down, so the team does not have it (issue #1510). A leader sends it again with the date's own Edit.
/// Somebody whose role changed since has neither Edit nor Remove there, so they get Delete here.
struct NotSentDate: View {
    let dateID: String
    var onDelete: () -> Void = {}
    @Environment(Store.self) private var store

    var body: some View {
        if let why = store.refusal(ofDate: dateID) {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                VStack(alignment: .leading, spacing: PLSpace.s2) {
                    Text(store.words.isBand ? "Not sent. The band has not seen this date." : "Not sent. The team has not seen this date.").plText(
                        .footnote, color: PLColor.danger)
                    if !why.isEmpty { Text(why).plText(.footnote, color: PLColor.textSecondary) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("date-refused")
                if !store.isLeader {
                    PLButton(title: "Delete", variant: .destructive, size: .sm) {
                        store.removeService(dateID)
                        onDelete()
                    }
                    .accessibilityIdentifier("date-refused-delete")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
