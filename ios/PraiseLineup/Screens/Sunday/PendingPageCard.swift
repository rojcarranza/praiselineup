import SwiftUI

/// The card a page shows for a date or an event it holds the id of but the phone has not pulled yet (`DateLookup.arriving`,
/// `EventLookup.arriving`): what it waits for, why it may take long, and Try again. The page fills itself when the pull lands.
struct PendingPageCard: View {
    /// "Loading this date…" or "Loading this event…".
    let words: LocalizedStringKey
    /// The accessibility identifier of the card.
    let id: String
    @Environment(SyncEngine.self) private var sync

    /// Why the pull has not brought it, in words; nil while a round runs or nothing went wrong.
    static func reason(for status: SyncEngine.Status) -> String? {
        switch status {
        case .offline: String(localized: "You're offline, so it can't load yet. It loads once you're back online.")
        case .failed(let message): String(localized: "Could not sync: \(message)")
        case .updateRequired: String(localized: "This version is too old to sync. Update PraiseLineup.")
        case .idle, .syncing: nil
        }
    }

    var body: some View {
        PLCard {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text(words).plText(.subhead, color: PLColor.textSecondary)
                if let reason = Self.reason(for: sync.status) {
                    Text(reason).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("\(id)-reason")
                }
                PLButton(title: "Try again", variant: .secondary, full: true) { Task { await sync.syncNow() } }
                    .disabled(sync.status == .syncing)
                    .accessibilityIdentifier("\(id)-retry")
            }
        }
        .padding(.horizontal, PLLayout.screenMargin).accessibilityIdentifier(id)
    }
}
