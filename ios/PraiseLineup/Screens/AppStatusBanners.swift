import SwiftUI

/// The banners at the top of the home screens (This Sunday, Practice, Lineup; PRD 6.1 H, screen 6): the owner's maintenance message and every
/// announcement running now.
/// An announcement closes for good on this phone; the maintenance message stays while the owner keeps it.
struct AppStatusBanners: View {
    @Environment(AppStatusModel.self) private var status
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let announcements = status.visibleAnnouncements
        if status.maintenanceMessage != nil || !announcements.isEmpty || store.openGroupBlocked {
            VStack(spacing: PLSpace.s3) {
                if store.openGroupBlocked {
                    PLBanner(
                        tone: .danger, title: "This group is blocked",
                        message: String(
                            localized:
                                "\(store.churchName) cannot sync. Its songs and any changes you have not sent stay on this \(plDeviceName), and nothing sends until the block ends. You can leave the group from Team."
                        )
                    )
                    .accessibilityIdentifier("group-blocked-banner")
                }
                if let message = status.maintenanceMessage {
                    PLBanner(tone: .info, title: "Maintenance", message: message)
                        .accessibilityIdentifier("maintenance-banner")
                }
                ForEach(announcements) { item in
                    PLBanner(tone: .announcement, title: item.title, message: item.body, onClose: { status.dismiss(item) })
                        .accessibilityIdentifier("app-announcement")
                }
            }
        }
    }
}
